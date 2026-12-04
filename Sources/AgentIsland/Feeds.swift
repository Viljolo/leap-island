import Darwin
import Foundation

enum IslandPaths {
    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".agent-island", isDirectory: true)
    }

    static var stateFile: URL {
        directory.appendingPathComponent("state.json")
    }

    static var decisionsLog: URL {
        directory.appendingPathComponent("decisions.log")
    }

    static var briefingFile: URL {
        directory.appendingPathComponent("briefing.json")
    }

    /// Optional local overrides (for example a machine-specific feed URL). Not committed.
    static var configFile: URL {
        directory.appendingPathComponent("config.json")
    }

    static func ensure() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
}

enum DecisionLog {
    static func append(_ line: String) throws {
        try IslandPaths.ensure()
        let url = IslandPaths.decisionsLog
        if !FileManager.default.fileExists(atPath: url.path) {
            guard FileManager.default.createFile(atPath: url.path, contents: Data()) else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        guard let data = line.data(using: .utf8) else { return }
        try handle.write(contentsOf: data)
    }
}

/// Watches `~/.agent-island/state.json`. Atomic replaces wake the directory source.
/// In-place writes wake the file source. Both paths reread the file.
final class FileWatchFeed {
    var onData: ((Data) -> Void)?
    var onBriefing: ((Data) -> Void)?
    var onNote: ((String) -> Void)?
    var onFailure: ((String) -> Void)?

    private let queue = DispatchQueue(label: "fi.leap.island.watch")
    private var directorySource: DispatchSourceFileSystemObject?
    private var fileSource: DispatchSourceFileSystemObject?
    private var debounce: DispatchWorkItem?
    private var started = false
    private var fileGeneration = 0

    func start() {
        queue.async { [weak self] in self?.startOnQueue() }
    }

    func stop() {
        queue.async { [weak self] in self?.stopOnQueue() }
    }

    func reload() {
        queue.async { [weak self] in self?.readNow() }
    }

    private func startOnQueue() {
        if started { return }
        started = true
        do {
            try FileManager.default.createDirectory(at: IslandPaths.directory, withIntermediateDirectories: true)
        } catch {
            started = false
            emitFailure("Kansiota ei voitu luoda.")
            return
        }
        armDirectory()
        armFile()
        readNow()
    }

    private func stopOnQueue() {
        started = false
        debounce?.cancel()
        directorySource?.cancel()
        directorySource = nil
        disarmFile()
    }

    private func armDirectory() {
        directorySource?.cancel()
        directorySource = nil
        let fd = IslandPaths.directory.withUnsafeFileSystemRepresentation { pointer -> Int32 in
            guard let pointer else { return -1 }
            return open(pointer, O_EVTONLY)
        }
        guard fd >= 0 else {
            emitFailure("Tilakansiota ei voitu seurata.")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete],
            queue: queue
        )
        source.setEventHandler { [weak self] in
            self?.armFile()
            self?.scheduleRead()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        directorySource = source
    }

    private func armFile() {
        disarmFile()
        let url = IslandPaths.stateFile
        let fd = url.withUnsafeFileSystemRepresentation { pointer -> Int32 in
            guard let pointer else { return -1 }
            return open(pointer, O_EVTONLY)
        }
        guard fd >= 0 else { return }
        fileGeneration += 1
        let generation = fileGeneration
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete],
            queue: queue
        )
        source.setEventHandler { [weak self] in
            guard let self, generation == self.fileGeneration else { return }
            let flags = source.data
            if flags.contains(.delete) || flags.contains(.rename) {
                self.disarmFile()
            }
            self.scheduleRead()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        fileSource = source
    }

    private func disarmFile() {
        fileGeneration += 1
        fileSource?.cancel()
        fileSource = nil
    }

    private func scheduleRead() {
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.readNow() }
        debounce = work
        queue.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func readNow() {
        readFile(IslandPaths.briefingFile, callback: onBriefing, missing: nil, failure: "Briiffitiedostoa ei voitu lukea.")
        let state = IslandPaths.stateFile
        if FileManager.default.fileExists(atPath: state.path) {
            readFile(state, callback: onData, missing: nil, failure: "Tilatiedostoa ei voitu lukea.")
        } else if onBriefing == nil || !FileManager.default.fileExists(atPath: IslandPaths.briefingFile.path) {
            emitNote("Odotetaan tiedostoa ~/.agent-island/briefing.json tai state.json")
        }
    }

    private func readFile(_ url: URL, callback: ((Data) -> Void)?, missing: String?, failure: String) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            if let missing { emitNote(missing) }
            return
        }
        do {
            let data = try Data(contentsOf: url)
            DispatchQueue.main.async { callback?(data) }
        } catch {
            emitFailure(failure)
        }
    }

    private func emitNote(_ text: String) {
        let callback = onNote
        DispatchQueue.main.async { callback?(text) }
    }

    private func emitFailure(_ text: String) {
        let callback = onFailure
        DispatchQueue.main.async { callback?(text) }
    }
}

@MainActor
final class HTTPPoller {
    var onData: ((Data) -> Void)?
    var onError: ((String) -> Void)?

    private var task: Task<Void, Never>?
    private var generation = 0
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    func start(url: URL, token: String, interval: TimeInterval) {
        stop()
        generation += 1
        let generation = generation
        let token = token
        task = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, generation == self.generation {
                await self.poll(url: url, token: token, generation: generation)
                let seconds = max(3, interval)
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
        }
    }

    func pollNow(url: URL, token: String) {
        let generation = generation
        Task { [weak self] in
            await self?.poll(url: url, token: token, generation: generation)
        }
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
    }

    func post(url: URL, body: Data) async -> String? {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LeapIsland/1.0", forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        do {
            let (_, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                return "Ilmoitus palautti koodin \(code). Päätös on silti tallennettu."
            }
            return nil
        } catch {
            return "Päätös tallennettiin, mutta ilmoitus ei lähtenyt."
        }
    }

    private func poll(url: URL, token: String, generation: Int) async {
        if generation != self.generation || Task.isCancelled { return }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("LeapIsland/1.0", forHTTPHeaderField: "User-Agent")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await session.data(for: request)
            if generation != self.generation || Task.isCancelled { return }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                onError?("Syöte palautti koodin \(code).")
                return
            }
            onData?(data)
        } catch {
            if generation != self.generation || Task.isCancelled { return }
            onError?("Syötteeseen ei saatu yhteyttä.")
        }
    }
}

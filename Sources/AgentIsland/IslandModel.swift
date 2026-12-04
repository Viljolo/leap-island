import AppKit
import Combine
import Foundation
import IslandCore

enum IslandTab: String, CaseIterable, Identifiable {
    case briefing
    case working
    case approval
    case done
    case summary

    var id: String { rawValue }

    var title: String {
        switch self {
        case .briefing: return "Briiffi"
        case .working: return "Työn alla"
        case .approval: return "Hyväksyntä"
        case .done: return "Valmiit"
        case .summary: return "Yhteenveto"
        }
    }
}

struct IslandToast: Equatable, Identifiable {
    enum Kind {
        case success
        case approval
        case info
        case failure
    }

    let id = UUID()
    var text: String
    var kind: Kind
}

enum FeedSource {
    case file
    case http

    var label: String {
        switch self {
        case .file: return "Tiedosto"
        case .http: return "HTTP"
        }
    }
}

@MainActor
final class IslandModel: ObservableObject {
    static let shared = IslandModel()

    @Published var settings: StoredSettings = .initial
    @Published var snapshot: IslandSnapshot = .empty
    @Published var expanded = false
    @Published var hovering = false
    @Published var selectedTab: IslandTab = .briefing
    @Published var toast: IslandToast?
    @Published var lastError: String?
    @Published var fileNote: String?
    @Published var loginMessage: String?
    @Published var sourceLabel: String?
    @Published var lastUpdated: Date?
    @Published var briefing: DailyBriefing?
    @Published var briefingLabel: String?
    @Published var now = Date()
    @Published var windowMode = false
    @Published var isDragging = false

    private let fileFeed = FileWatchFeed()
    private let http = HTTPPoller()
    private var didStart = false
    private var baselineReady = false
    private var approvalOverrides: [String: ApprovalStatus] = [:]
    private var lastLive: IslandSnapshot?
    private var demoTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var restartTask: Task<Void, Never>?
    private var heartbeat: Timer?
    private var lastBriefingData: Data?
    private var lastStateData: Data?

    var counts: IslandCounts {
        IslandSummary.counts(in: snapshot, now: Date(), calendar: .current)
    }

    var currentTask: IslandTask? {
        IslandSummary.currentRunningTask(in: snapshot)
    }

    var runningTasks: [IslandTask] {
        IslandSummary.running(in: snapshot)
    }

    var history: [IslandTask] {
        IslandSummary.history(in: snapshot)
    }

    var pendingApprovals: [ApprovalRequest] {
        IslandSummary.pendingApprovals(in: snapshot)
    }

    var modeLabel: String {
        if settings.demoMode { return "Demo" }
        if lastError != nil { return "Katko" }
        return "Live"
    }

    var statusLine: String {
        if let lastError { return lastError }
        if settings.demoMode { return "Demotila näyttää esimerkkitehtävät tällä koneella." }
        if let briefing, !briefing.generatedAtLabel.isEmpty {
            let source = briefingLabel.map { ", \($0)" } ?? ""
            return "Briiffi \(briefing.generatedAtLabel)\(source)"
        }
        if let lastUpdated {
            let clock = Self.clock.string(from: lastUpdated)
            if let sourceLabel { return "Päivitetty \(clock), \(sourceLabel)" }
            return "Päivitetty \(clock)"
        }
        if let fileNote { return fileNote }
        return "Live-syöte ei ole vielä vastannut. Briiffi luetaan tiedostosta ~/.agent-island/briefing.json."
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        settings = SettingsStore.load()
        if LoginItemController.isBundled {
            settings.launchAtLogin = LoginItemController.isEnabled
            SettingsStore.save(settings)
        }
        applyLocalConfig()
        wireFeeds()
        startHeartbeat()
        if settings.demoMode {
            loadDemo(replayToast: true)
        } else {
            baselineReady = false
            applyFileWatch()
            restartHTTP()
            fileFeed.reload()
        }
    }

    func toggleExpanded() {
        if !settings.islandVisible {
            settings.islandVisible = true
            SettingsStore.save(settings)
        }
        expanded.toggle()
        if expanded { hovering = false }
    }

    func collapse() {
        if expanded { expanded = false }
    }

    func openIsland() {
        revealIsland()
        hovering = false
        expanded = true
    }

    func open(tab: IslandTab) {
        selectedTab = tab
        openIsland()
    }

    func toggleVisible() {
        settings.islandVisible.toggle()
        SettingsStore.save(settings)
        if !settings.islandVisible {
            expanded = false
            hovering = false
        }
    }

    func setWindowMode(_ enabled: Bool) {
        guard windowMode != enabled else { return }
        windowMode = enabled
        if enabled {
            expanded = true
            hovering = false
        }
    }

    func toggleWindowMode() {
        setWindowMode(!windowMode)
    }

    func pin(centerX: Double, topY: Double, persist: Bool = true) {
        settings.pinEnabled = true
        settings.pinnedCenterX = centerX
        settings.pinnedTopY = topY
        if persist { SettingsStore.save(settings) }
    }

    func resetPosition() {
        settings.pinEnabled = false
        settings.pinnedCenterX = nil
        settings.pinnedTopY = nil
        isDragging = false
        SettingsStore.save(settings)
    }

    func rememberWindowFrame(_ frame: NSRect) {
        settings.windowX = Double(frame.origin.x)
        settings.windowY = Double(frame.origin.y)
        settings.windowWidth = Double(frame.size.width)
        settings.windowHeight = Double(frame.size.height)
        SettingsStore.save(settings)
    }

    var savedWindowFrame: NSRect? {
        guard let x = settings.windowX, let y = settings.windowY,
              let w = settings.windowWidth, let h = settings.windowHeight,
              w >= 400, h >= 360 else { return nil }
        return NSRect(x: x, y: y, width: w, height: h)
    }

    func setDemoMode(_ enabled: Bool) {
        guard settings.demoMode != enabled else { return }
        settings.demoMode = enabled
        SettingsStore.save(settings)
        demoTask?.cancel()
        if enabled {
            http.stop()
            fileFeed.stop()
            baselineReady = false
            loadDemo(replayToast: true)
        } else {
            toast = nil
            baselineReady = false
            snapshot = lastLive ?? .empty
            lastError = nil
            applyFileWatch()
            restartHTTP()
            fileFeed.reload()
        }
    }

    func setFeedURL(_ value: String) {
        settings.feedURL = value
        SettingsStore.save(settings)
        scheduleHTTPRestart()
    }

    func setToken(_ value: String) {
        settings.bearerToken = value
        SettingsStore.save(settings)
        scheduleHTTPRestart()
    }

    func setPollInterval(_ value: Double) {
        settings.pollInterval = min(300, max(3, value))
        SettingsStore.save(settings)
        restartHTTP()
    }

    func setWatchFile(_ enabled: Bool) {
        settings.watchFile = enabled
        SettingsStore.save(settings)
        applyFileWatch()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        SettingsStore.save(settings)
        loginMessage = LoginItemController.apply(enabled: enabled)
    }

    func refreshNow() {
        if settings.demoMode {
            baselineReady = false
            loadDemo(replayToast: true)
            return
        }
        lastError = nil
        fileNote = "Päivitetään..."
        fileFeed.reload()
        pollImmediately()
        now = Date()
    }

    func decide(id: String, decision: ApprovalStatus) {
        do {
            let outcome = try ApprovalHandler.decide(id: id, decision: decision, in: snapshot, at: Date())
            approvalOverrides[id] = decision
            replace(outcome.snapshot, shouldAnnounce: false)
            try? DecisionLog.append(outcome.logLine)
            persist(outcome.snapshot)
            if let action = outcome.record.actionUrl {
                postAction(action, body: outcome.webhookBody)
            }
            showToast(decision == .approved ? "Hyväksytty" : "Hylätty", kind: .info)
        } catch {
            lastError = String(describing: error)
        }
    }

    func markRead(id: String) {
        guard let next = SnapshotEditor.markRead(id: id, in: snapshot, at: Date()) else { return }
        replace(next, shouldAnnounce: false)
        persist(next)
    }

    func open(urlString: String?) {
        guard let url = Self.webURL(urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    func revealStateFile() {
        do {
            try IslandPaths.ensure()
        } catch {
            lastError = "Kansiota ei voitu luoda."
            return
        }
        let url = IslandPaths.stateFile
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(IslandPaths.directory)
        }
    }

    func quit() {
        NSApp.terminate(nil)
    }

    private func revealIsland() {
        if !settings.islandVisible {
            settings.islandVisible = true
            SettingsStore.save(settings)
        }
    }

    private func wireFeeds() {
        fileFeed.onData = { [weak self] data in
            Task { @MainActor [weak self] in
                self?.ingest(data, source: .file)
            }
        }
        fileFeed.onBriefing = { [weak self] data in
            Task { @MainActor [weak self] in
                self?.ingest(data, source: .file)
            }
        }
        fileFeed.onNote = { [weak self] note in
            Task { @MainActor [weak self] in
                guard let self, !self.settings.demoMode else { return }
                self.fileNote = note
            }
        }
        fileFeed.onFailure = { [weak self] message in
            Task { @MainActor [weak self] in
                guard let self, !self.settings.demoMode else { return }
                self.lastError = message
            }
        }
        http.onData = { [weak self] data in
            Task { @MainActor [weak self] in
                self?.ingest(data, source: .http)
            }
        }
        http.onError = { [weak self] message in
            Task { @MainActor [weak self] in
                self?.lastError = message
            }
        }
    }

    private func loadDemo(replayToast: Bool) {
        demoTask?.cancel()
        toastTask?.cancel()
        toast = nil
        let base = DemoData.make(now: Date())
        sourceLabel = "Demo"
        lastError = nil
        replace(base, shouldAnnounce: false)
        guard replayToast else { return }
        demoTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled, self.settings.demoMode else { return }
            let next = DemoData.completing(self.snapshot, now: Date())
            self.replace(next, shouldAnnounce: true)
        }
    }

    private func ingest(_ data: Data, source: FeedSource) {
        guard !settings.demoMode else { return }
        if BriefingJSON.looksLikeBriefing(data) {
            ingestBriefing(data, source: source)
            return
        }
        if data == lastStateData, baselineReady {
            lastUpdated = Date()
            sourceLabel = source.label
            lastError = nil
            fileNote = nil
            return
        }
        do {
            let decoded = try IslandJSON.decode(data)
            lastStateData = data
            let merged = applyingOverrides(decoded)
            if merged == snapshot, baselineReady {
                lastUpdated = Date()
                lastError = nil
                fileNote = nil
                sourceLabel = source.label
                return
            }
            lastLive = merged
            sourceLabel = source.label
            lastUpdated = Date()
            lastError = nil
            fileNote = nil
            replace(merged, shouldAnnounce: true)
        } catch {
            lastError = "Syötteen luku epäonnistui (\(source.label)). \(error)"
        }
    }

    private func ingestBriefing(_ data: Data, source: FeedSource) {
        if data == lastBriefingData, briefing != nil {
            lastUpdated = Date()
            briefingLabel = source.label
            lastError = nil
            fileNote = nil
            return
        }
        do {
            let decoded = try BriefingJSON.decode(data)
            let first = briefing == nil
            lastBriefingData = data
            briefing = decoded
            briefingLabel = source.label
            lastUpdated = Date()
            lastError = nil
            fileNote = nil
            sourceLabel = source.label
            if first {
                selectedTab = .briefing
                showToast(decoded.headline, kind: .info)
            }
        } catch {
            lastError = "Briiffin luku epäonnistui (\(source.label))."
        }
    }

    private func applyLocalConfig() {
        guard let data = try? Data(contentsOf: IslandPaths.configFile) else { return }
        struct LocalConfig: Decodable {
            var feedURL: String?
        }
        guard let config = try? JSONDecoder().decode(LocalConfig.self, from: data) else { return }
        if settings.feedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let url = config.feedURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           !url.isEmpty {
            settings.feedURL = url
            SettingsStore.save(settings)
        }
    }

    private func startHeartbeat() {
        heartbeat?.invalidate()
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.now = Date()
                guard let self, !self.settings.demoMode else { return }
                self.fileFeed.reload()
                self.pollImmediately()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
    }

    private func replace(_ next: IslandSnapshot, shouldAnnounce: Bool) {
        let diff = shouldAnnounce && baselineReady ? DiffDetector.diff(from: snapshot, to: next) : .empty
        snapshot = next
        baselineReady = true
        if shouldAnnounce { announce(diff) }
    }

    private func announce(_ diff: IslandDiff) {
        if diff.newlyCompleted.count > 1 {
            showToast("\(diff.newlyCompleted.count) tehtävää valmistui", kind: .success)
        } else if let task = diff.newlyCompleted.first {
            showToast("Valmis: \(task.title)", kind: .success)
        } else if let task = diff.newlyFailed.first {
            showToast("Epäonnistui: \(task.title)", kind: .failure)
        } else if let approval = diff.newApprovals.first {
            showToast("Hyväksyntä: \(approval.title)", kind: .approval)
        } else if let notice = diff.newNotices.first {
            let kind: IslandToast.Kind = notice.level == .success ? .success : (notice.level == .warning ? .failure : .info)
            showToast(notice.text, kind: kind)
        }
    }

    private func applyingOverrides(_ snapshot: IslandSnapshot) -> IslandSnapshot {
        var copy = snapshot
        var kept: [String: ApprovalStatus] = [:]
        for (id, status) in approvalOverrides {
            guard let index = copy.approvals.firstIndex(where: { $0.id == id }) else { continue }
            if copy.approvals[index].status == .pending {
                copy.approvals[index].status = status
                kept[id] = status
            }
        }
        approvalOverrides = kept
        return copy
    }

    private func persist(_ snapshot: IslandSnapshot) {
        guard !settings.demoMode else { return }
        do {
            try IslandPaths.ensure()
            try IslandJSON.write(snapshot, to: IslandPaths.stateFile)
            lastLive = snapshot
        } catch {
            lastError = "Tilan tallennus epäonnistui."
        }
    }

    private func postAction(_ raw: String, body: Data) {
        guard let url = Self.webURL(raw) else {
            lastError = "Toimintoon ei ole kelvollista osoitetta."
            return
        }
        Task { @MainActor in
            if let message = await self.http.post(url: url, body: body) {
                self.lastError = message
            }
        }
    }

    private func showToast(_ text: String, kind: IslandToast.Kind) {
        let toast = IslandToast(text: text, kind: kind)
        self.toast = toast
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_200_000_000)
            guard !Task.isCancelled else { return }
            if self.toast?.id == toast.id {
                self.toast = nil
            }
        }
    }

    private func applyFileWatch() {
        guard !settings.demoMode, settings.watchFile else {
            fileFeed.stop()
            return
        }
        fileFeed.start()
    }

    private func scheduleHTTPRestart() {
        restartTask?.cancel()
        restartTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            self.restartHTTP()
        }
    }

    private func restartHTTP() {
        restartTask?.cancel()
        guard !settings.demoMode else {
            http.stop()
            return
        }
        let raw = settings.feedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            http.stop()
            return
        }
        guard let url = Self.webURL(raw) else {
            http.stop()
            lastError = "Syötteen osoite ei ole kelvollinen."
            return
        }
        let token = settings.bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        http.start(url: url, token: token, interval: settings.pollInterval)
    }

    private func pollImmediately() {
        let raw = settings.feedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !settings.demoMode, let url = Self.webURL(raw) else { return }
        let token = settings.bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        http.pollNow(url: url, token: token)
    }

    private static func webURL(_ raw: String?) -> URL? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fi_FI")
        formatter.timeStyle = .medium
        formatter.dateStyle = .none
        return formatter
    }()
}

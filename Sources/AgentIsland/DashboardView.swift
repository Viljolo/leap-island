import SwiftUI
import IslandCore


struct BriefingPage: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        if let briefing = model.briefing {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Päiväbriiffi")
                        .font(.headline)
                    Text(briefing.summary)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !briefing.waitingOnYou.isEmpty {
                    section(title: "Odottavat sinua", projects: briefing.waitingOnYou, tint: Theme.amber)
                }
                if !briefing.running.isEmpty {
                    section(title: "Käynnissä", projects: briefing.running, tint: Theme.green)
                }
                let rest = briefing.projects.filter {
                    $0.status != BriefingStatus.waitingOnYou && $0.status != BriefingStatus.running
                }
                if !rest.isEmpty {
                    section(title: "Muut projektit", projects: rest, tint: Theme.secondary)
                }

                if !briefing.bots.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Botit")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.secondary)
                        ForEach(briefing.bots) { bot in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(bot.name)
                                    .font(.subheadline.weight(.semibold))
                                if !bot.currently.isEmpty {
                                    Text(bot.currently)
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if !bot.lastActivityLabel.isEmpty {
                                    Text(bot.lastActivityLabel)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.tertiary)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                                    .fill(Theme.card)
                            )
                        }
                    }
                }

                if !briefing.limitations.isEmpty {
                    Text(briefing.limitations.joined(separator: " "))
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            EmptyState(
                title: "Briiffiä ei ole vielä ladattu.",
                message: "Aamurutiini kirjoittaa päiväbriiffin tiedostoon ~/.agent-island/briefing.json, tai voit asettaa HTTP-syötteen yhteenvedosta."
            )
        }
    }

    @ViewBuilder
    private func section(title: String, projects: [BriefingProject], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Text("\(projects.count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
            }
            ForEach(projects) { project in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(project.name)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(project.statusLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(tint)
                    }
                    if !project.nextStep.isEmpty {
                        Text(project.nextStep)
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        if !project.ownerBot.isEmpty {
                            Text(project.ownerBot)
                                .font(.caption2)
                                .foregroundStyle(Theme.tertiary)
                        }
                        if !project.updatedAtLabel.isEmpty {
                            Text(project.updatedAtLabel)
                                .font(.caption2)
                                .foregroundStyle(Theme.tertiary)
                        }
                    }
                    ForEach(project.links) { link in
                        Button(link.title) { model.open(urlString: link.href) }
                            .buttonStyle(.plain)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.green)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                        .fill(Theme.card)
                )
            }
        }
    }
}


struct WorkingPage: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        if model.runningTasks.isEmpty {
            EmptyState(
                title: "Ei käynnissä olevia tehtäviä.",
                message: "Kun agentti aloittaa työn, se näkyy tässä."
            )
        } else {
            VStack(spacing: 8) {
                ForEach(model.runningTasks) { task in
                    TaskCard(model: model, task: task)
                }
            }
        }
    }
}

struct ApprovalPage: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        if model.pendingApprovals.isEmpty {
            EmptyState(
                title: "Ei odottavia hyväksyntöjä.",
                message: "Kun jokin odottaa päätöstä, se nousee tähän."
            )
        } else {
            VStack(spacing: 8) {
                ForEach(model.pendingApprovals) { item in
                    ApprovalCard(model: model, item: item)
                }
            }
        }
    }
}

struct DonePage: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        let items = Array(model.history.prefix(30))
        if items.isEmpty {
            EmptyState(
                title: "Ei valmiita tehtäviä.",
                message: "Valmistuneet ja epäonnistuneet työt kertyvät tähän."
            )
        } else {
            VStack(spacing: 8) {
                ForEach(items) { task in
                    TaskCard(model: model, task: task)
                }
            }
        }
    }
}

struct TaskCard: View {
    @ObservedObject var model: IslandModel
    var task: IslandTask

    var body: some View {
        IslandCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(task.agent)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondary)
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(timeLabel(now: context.date))
                            .font(.caption)
                            .foregroundStyle(Theme.tertiary)
                    }
                }
                if task.status == .failed {
                    Text("Epäonnistui")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.red)
                }
                Text(task.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                if let summary = task.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if task.status == .running, let progress = task.progress {
                    HStack(spacing: 8) {
                        progressBar(progress)
                        Text("\(Int((progress * 100).rounded())) %")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.secondary)
                    }
                }
                HStack(spacing: 8) {
                    if task.url != nil {
                        Button("Avaa") { model.open(urlString: task.url) }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                    }
                    if task.status != .running {
                        if task.read {
                            Text("Luettu")
                                .font(.caption)
                                .foregroundStyle(Theme.tertiary)
                        } else {
                            Button("Kuittaa luetuksi") { model.markRead(id: task.id) }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                    Spacer()
                }
            }
        }
    }

    private func progressBar(_ progress: Double) -> some View {
        Capsule()
            .fill(Color.white.opacity(0.08))
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(Theme.green)
                        .frame(width: max(0, geo.size.width * progress), height: 4)
                }
            }
    }

    private func timeLabel(now: Date) -> String {
        switch task.status {
        case .running:
            if let started = task.startedAt {
                return RelativeClock.elapsed(from: started, to: now)
            }
            return "Käynnissä"
        case .completed, .failed:
            if let finished = task.finishedAt {
                return RelativeClock.ago(from: finished, to: now)
            }
            return task.status == .failed ? "Epäonnistui" : "Valmis"
        }
    }
}

struct ApprovalCard: View {
    @ObservedObject var model: IslandModel
    var item: ApprovalRequest

    var body: some View {
        IslandCard {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Theme.amber)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.agent)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.amber)
                        Spacer()
                        if let requested = item.requestedAt {
                            TimelineView(.periodic(from: .now, by: 30)) { context in
                                Text(RelativeClock.ago(from: requested, to: context.date))
                                    .font(.caption)
                                    .foregroundStyle(Theme.tertiary)
                            }
                        }
                    }
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = item.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        Button("Hyväksy") { model.decide(id: item.id, decision: .approved) }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.greenDeep)
                            .controlSize(.small)
                        Button("Hylkää") { model.decide(id: item.id, decision: .rejected) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        if item.openUrl != nil {
                            Button("Avaa") { model.open(urlString: item.openUrl) }
                                .buttonStyle(.borderless)
                                .controlSize(.small)
                        }
                    }
                }
            }
        }
    }
}

struct SummaryPage: View {
    @ObservedObject var model: IslandModel
    var showsHeading: Bool
    @State private var revealToken = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsHeading {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Leap Island")
                        .font(.title2.weight(.semibold))
                    Text("Syöte, demotila ja kirjautuminen.")
                        .foregroundStyle(Theme.secondary)
                }
            }

            HStack(spacing: 8) {
                MetricTile(value: model.counts.active, label: "Työn alla")
                MetricTile(
                    value: model.counts.awaitingApproval,
                    label: "Hyväksyntä",
                    emphasize: model.counts.awaitingApproval > 0
                )
                MetricTile(value: model.counts.completedToday, label: "Valmiit tänään")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Tila")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                Picker("Tila", selection: Binding(
                    get: { model.settings.demoMode },
                    set: { model.setDemoMode($0) }
                )) {
                    Text("Demo").tag(true)
                    Text("Live-syöte").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("Live-syöte käyttää alla olevia tietoja, kun demo on pois päältä.")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Syötteen osoite")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                TextField(
                    "Syötteen osoite",
                    text: Binding(get: { model.settings.feedURL }, set: { model.setFeedURL($0) }),
                    prompt: Text("https://")
                )
                .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Tunnus")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                HStack {
                    if revealToken {
                        TextField(
                            "Tunnus",
                            text: Binding(get: { model.settings.bearerToken }, set: { model.setToken($0) })
                        )
                        .textFieldStyle(.roundedBorder)
                    } else {
                        SecureField(
                            "Tunnus",
                            text: Binding(get: { model.settings.bearerToken }, set: { model.setToken($0) })
                        )
                        .textFieldStyle(.roundedBorder)
                    }
                    Button(revealToken ? "Piilota tunnus" : "Näytä tunnus") {
                        revealToken.toggle()
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }
                Text("Bearer-tunnus pysyy vain tällä koneella. Valinnainen.")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiary)
            }

            Stepper(value: Binding(
                get: { model.settings.pollInterval },
                set: { model.setPollInterval($0) }
            ), in: 3...300, step: 1) {
                Text("Kyselyväli \(Int(model.settings.pollInterval.rounded())) s")
            }

            Toggle("Seuraa paikallista tiedostoa", isOn: Binding(
                get: { model.settings.watchFile },
                set: { model.setWatchFile($0) }
            ))
            Text("~/.agent-island/briefing.json ja state.json")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.secondary)
                .textSelection(.enabled)
            Text("Päiväbriiffi luetaan automaattisesti briefing.json-tiedostosta. HTTP-osoitteeksi voi asettaa saman JSON-syötteen.")
                .font(.caption)
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Palauta saaren sijainti") { model.resetPosition() }
                .buttonStyle(.bordered)
            Button(model.windowMode ? "Palaa saareen" : "Avaa isona ikkunana") { model.toggleWindowMode() }
                .buttonStyle(.bordered)

            Toggle("Avaa kirjautuessa", isOn: Binding(
                get: { model.settings.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            ))
            if let loginMessage = model.loginMessage {
                Text(loginMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(model.statusLine)
                .font(.caption)
                .foregroundStyle(model.lastError == nil ? Theme.secondary : Theme.amber)
                .fixedSize(horizontal: false, vertical: true)

            Text("Päätökset kirjautuvat tiedostoon ~/.agent-island/decisions.log")
                .font(.caption)
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 8) {
                Button("Päivitä nyt") { model.refreshNow() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.greenDeep)
                    .frame(maxWidth: .infinity)
                HStack {
                    Button("Näytä tilatiedosto") { model.revealStateFile() }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Lopeta") { model.quit() }
                        .buttonStyle(.bordered)
                }
            }

            Text("Versio \(version)")
                .font(.caption2)
                .foregroundStyle(Theme.tertiary)
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}

struct SettingsRoot: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        ScrollView {
            SummaryPage(model: model, showsHeading: true)
                .padding(24)
                .frame(maxWidth: 480, alignment: .leading)
        }
        .frame(width: 520, height: 680)
        .preferredColorScheme(.dark)
        .background(Theme.ink)
    }
}

import AppKit
import Combine

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let model: IslandModel
    private let item: NSStatusItem
    private var cancellable: AnyCancellable?

    init(model: IslandModel) {
        self.model = model
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        if let button = item.button {
            let image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Leap Island")
            image?.isTemplate = true
            image?.size = NSSize(width: 16, height: 10)
            button.image = image
            button.toolTip = "Leap Island"
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        }
        refreshBadge()
        cancellable = model.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.refreshBadge() }
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, model.expanded ? "Sulje paneeli" : "Avaa saari", #selector(openOrClose))
        add(menu, model.windowMode ? "Palaa saareen" : "Avaa isona ikkunana", #selector(toggleWindow))
        add(menu, model.settings.islandVisible ? "Piilota saari" : "Näytä saari", #selector(toggleVisible))
        menu.addItem(.separator())
        add(menu, "Briiffi", #selector(openBriefing))
        add(menu, "Yhteenveto ja asetukset", #selector(openSummary))
        add(menu, "Päivitä nyt", #selector(refresh))
        add(menu, "Näytä tilatiedosto", #selector(reveal))
        add(menu, "Palauta saaren sijainti", #selector(resetPosition))
        let demo = add(menu, "Demotila", #selector(toggleDemo))
        demo.state = model.settings.demoMode ? .on : .off
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Lopeta Leap Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
    }

    private func refreshBadge() {
        let count = model.counts.awaitingApproval
        item.button?.title = count > 0 ? " \(count)" : ""
        item.button?.appearsDisabled = !model.settings.islandVisible
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func openOrClose() {
        if model.expanded {
            model.collapse()
        } else {
            model.openIsland()
        }
    }

    @objc private func toggleVisible() {
        model.toggleVisible()
    }

    @objc private func openSummary() {
        model.open(tab: .summary)
    }

    @objc private func openBriefing() {
        model.open(tab: .briefing)
    }

    @objc private func toggleWindow() {
        model.toggleWindowMode()
    }

    @objc private func resetPosition() {
        model.resetPosition()
    }

    @objc private func refresh() {
        model.refreshNow()
    }

    @objc private func reveal() {
        model.revealStateFile()
    }

    @objc private func toggleDemo() {
        model.setDemoMode(!model.settings.demoMode)
    }
}

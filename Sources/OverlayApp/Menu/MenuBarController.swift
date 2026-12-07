import AppKit
import Combine
import CaptionCore

/// The menu-bar icon and its short menu: what you need while a meeting is running. Everything else lives in Settings.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let item: NSStatusItem
    private let openSettings: () -> Void
    private let openSetup: () -> Void
    private let checkForUpdates: () -> Void
    private var cancellables: Set<AnyCancellable> = []

    init(model: AppModel, openSettings: @escaping () -> Void, openSetup: @escaping () -> Void, checkForUpdates: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
        self.openSetup = openSetup
        self.checkForUpdates = checkForUpdates
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A name of its own: unnamed items are saved as "Item-0", "Item-1"… and share their visibility (and a hidden
        // state set for another app's item) with every other app's unnamed item.
        item.autosaveName = "today.calmwork.ieum.status"
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        updateIcon(for: model.status)
        // `@Published` emits before the property changes, so use the emitted value, never `model.status`.
        model.$status
            .sink { [weak self] status in self?.updateIcon(for: status) }
            .store(in: &cancellables)
    }

    private func updateIcon(for status: SessionStatus) {
        let symbol = status.isRunning ? "captions.bubble.fill" : "captions.bubble"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: tr("Live captions", "실시간 자막"))
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = statusLine(for: status)
    }

    private func statusLine(for status: SessionStatus) -> String {
        switch status {
        case .idle: tr("Captions off", "자막 꺼짐")
        case .starting: tr("Starting…", "시작하는 중…")
        case .listening: model.transcriptWarning.map { "⚠︎ " + $0 } ?? tr("Listening · \(model.activeSetup.title)", "듣는 중 · \(model.activeSetup.title)")
        case .error(let message): message
        }
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: statusLine(for: model.status), action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if case .error = model.status {
            menu.addItem(action(tr("Fix this…", "해결하기…"), #selector(showSetup)))
        }
        menu.addItem(.separator())

        let toggle = action(model.isRunning ? tr("Stop captions", "자막 중지") : tr("Start captions", "자막 시작"), #selector(toggleRunning), key: "s")
        toggle.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(toggle)

        let situations = NSMenu()
        situations.autoenablesItems = false
        for scenario in Scenario.allCases {
            let entry = action(scenario.title, #selector(chooseScenario(_:)))
            entry.representedObject = scenario.rawValue
            entry.state = scenario == model.scenario ? .on : .off
            situations.addItem(entry)
        }
        let situationItem = NSMenuItem(title: tr("Situation: ", "상황: ") + model.scenario.title, action: nil, keyEquivalent: "")
        situationItem.submenu = situations
        menu.addItem(situationItem)

        let heard = NSMenu()
        heard.autoenablesItems = false
        for language in SpokenLanguage.allCases {
            let entry = action(language.nativeName, #selector(chooseHeard(_:)))
            entry.representedObject = language.rawValue
            entry.state = language == model.setup.heard ? .on : .off
            heard.addItem(entry)
        }
        let heardItem = NSMenuItem(title: tr("Language you hear", "듣는 언어"), action: nil, keyEquivalent: "")
        heardItem.submenu = heard
        menu.addItem(heardItem)

        let shown = NSMenu()
        shown.autoenablesItems = false
        for language in SpokenLanguage.allCases {
            let entry = action(language.nativeName, #selector(chooseShown(_:)))
            entry.representedObject = language.rawValue
            entry.state = language == model.setup.shown ? .on : .off
            shown.addItem(entry)
        }
        shown.addItem(.separator())
        let none = action(tr("No translation (captions only)", "번역 없음 (자막만)"), #selector(chooseShown(_:)))
        none.state = model.setup.shown == nil ? .on : .off
        shown.addItem(none)
        let shownItem = NSMenuItem(title: tr("Language you read", "보는 언어"), action: nil, keyEquivalent: "")
        shownItem.submenu = shown
        menu.addItem(shownItem)

        let both = action(tr("Both sides speak (detect the language)", "서로 번갈아 말함 (언어 자동 인식)"), #selector(toggleBothWays))
        both.state = model.setup.bothWays ? .on : .off
        both.isEnabled = model.setup.translates && MeetingSetup.bothWaysIsAvailableOnThisMac
        both.toolTip = MeetingSetup.bothWaysIsAvailableOnThisMac ? model.setup.explanation : tr("Needs macOS 26 or later.", "macOS 26 이상이 필요합니다.")
        if model.scenario.allowsBothWays { menu.addItem(both) }
        let swap = action(tr("Swap languages", "언어 바꾸기"), #selector(swapDirection), key: "l")
        swap.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(swap)
        menu.addItem(SourceMenu.submenuItem(for: model))
        menu.addItem(.separator())

        let visibility = action(model.overlayVisible ? tr("Hide overlay", "오버레이 숨기기") : tr("Show overlay", "오버레이 보이기"), #selector(toggleOverlay), key: "h")
        visibility.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(visibility)
        let onTop = action(tr("Keep on top of other windows", "다른 창 위에 항상 표시"), #selector(toggleKeepOnTop))
        onTop.state = model.keepsOnTop ? .on : .off
        menu.addItem(onTop)
        if !model.keepsOnTop {
            menu.addItem(action(tr("Bring captions to the front", "자막을 앞으로 가져오기"), #selector(bringToFront)))
        }
        let display = action(model.displayMode == .bar ? tr("Switch to transcript panel", "기록 패널로 전환") : tr("Switch to subtitle bar", "자막 바로 전환"), #selector(cycleDisplay), key: "d")
        display.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(display)
        menu.addItem(.separator())

        let replyItem = action(tr("Reply helper…", "답장 도우미…"), #selector(showReply), key: "r")
        replyItem.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(replyItem)
        menu.addItem(action(tr("Copy transcript", "기록 복사"), #selector(copyTranscript)))
        let pause = action(model.isPaused ? tr("Resume captions", "자막 다시 시작") : tr("Pause captions", "자막 일시정지"), #selector(togglePause), key: "p")
        pause.keyEquivalentModifierMask = [.control, .option]
        pause.isEnabled = model.canPause || model.isPaused
        menu.addItem(pause)
        let mark = action(tr("Mark this moment", "이 순간 표시"), #selector(markMoment), key: "m")
        mark.keyEquivalentModifierMask = [.control, .option]
        mark.isEnabled = model.canMark
        menu.addItem(mark)
        let newConversation = action(tr("New conversation", "새 대화"), #selector(startNewConversation))
        newConversation.isEnabled = model.canStartNewConversation
        menu.addItem(newConversation)
        let nameMeeting = action(tr("Name this meeting…", "이 회의에 이름 붙이기…"), #selector(nameMeeting))
        nameMeeting.isEnabled = model.canNameLastTranscript
        menu.addItem(nameMeeting)
        if model.offersMinutes {
            let minutes = action(model.scenario.notesTitle + tr(" draft…", " 초안…"), #selector(showMinutes))
            minutes.isEnabled = model.canMakeMinutes
            menu.addItem(minutes)
        }
        menu.addItem(action(tr("Open transcript folder", "기록 폴더 열기"), #selector(openFolder)))
        menu.addItem(.separator())

        menu.addItem(action("☕ " + tr("Buy me a coffee…", "커피 한 잔 사주기…"), #selector(buyCoffee)))
        menu.addItem(action(tr("Check for updates…", "업데이트 확인…"), #selector(updateCheck)))
        menu.addItem(action(tr("Permissions and setup…", "권한 및 설정 점검…"), #selector(showSetup)))
        menu.addItem(action(tr("Settings…", "설정…"), #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(action(tr("Quit Ieum", "Ieum 종료"), #selector(quit), key: "q"))
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        entry.target = self
        return entry
    }

    // MARK: Actions

    @objc private func toggleRunning() { model.toggleRunning() }
    @objc private func toggleOverlay() { model.toggleOverlayVisible() }
    @objc private func bringToFront() { model.bringOverlayToFront() }
    @objc private func toggleKeepOnTop() { model.setKeepsOnTop(!model.keepsOnTop) }
    @objc private func swapDirection() { model.swapDirection() }
    @objc private func cycleDisplay() { model.cycleDisplayMode() }
    @objc private func showSettings() { openSettings() }
    @objc private func updateCheck() { checkForUpdates() }
    @objc private func showSetup() { openSetup() }
    @objc private func togglePause() { model.togglePause() }
    @objc private func markMoment() { model.markMoment() }
    @objc private func startNewConversation() { model.startNewConversation() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func chooseHeard(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String, let language = SpokenLanguage(rawValue: id) { model.setHeard(language) }
    }

    /// The "captions only" entry carries no language, which stands for no translation.
    @objc private func chooseShown(_ sender: NSMenuItem) {
        model.setShown((sender.representedObject as? String).flatMap(SpokenLanguage.init(rawValue:)))
    }

    @objc private func chooseScenario(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let scenario = Scenario(rawValue: raw) { model.setScenario(scenario) }
    }

    @objc private func toggleBothWays() { model.setBothWays(!model.setup.bothWays) }

    @objc private func nameMeeting() { model.renameLastTranscript() }

    @objc private func showReply() { model.openReply() }

    @objc private func buyCoffee() { model.openCoffeePageFromMenu() }

    @objc private func showMinutes() { model.showMinutes(start: true) }

    @objc private func copyTranscript() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.transcriptText(), forType: .string)
    }

    @objc private func openFolder() {
        let directory = Preferences.scriptDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(directory)
    }
}

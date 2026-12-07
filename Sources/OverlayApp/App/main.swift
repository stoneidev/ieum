import AppKit
import SwiftUI
import CaptionCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private let permissions = PermissionCenter()
    private var overlay: OverlayWindowController?
    private var menu: MenuBarController?
    private var hotKeys: HotKeyCenter?
    private var reply: ReplyPanelController?
    private var settingsWindow: AuxiliaryWindow?
    private var setupWindow: AuxiliaryWindow?
    private let whatsNewWindow = WhatsNewWindow()
    private let updater = Updater()
    private var updateWindow: UpdateWindow?
    private var observers: [Any] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        L10n.choice = Preferences.uiLanguage
        installEditMenu()

        setupWindow = AuxiliaryWindow(title: { tr("Permissions and setup", "권한 점검") }) { [weak self, model, permissions] in
            NSHostingView(rootView: SetupView(model: model, permissions: permissions) {
                Preferences.didShowSetup = true
                self?.setupWindow?.close()
            })
        }
        settingsWindow = AuxiliaryWindow(title: { tr("Ieum Settings", "Ieum 설정") }) { [weak self, model, updater] in
            NSHostingView(rootView: SettingsView(model: model, updater: updater, openSetup: { self?.setupWindow?.show() }, openWhatsNew: { self?.showWhatsNew() }))
        }

        updateWindow = UpdateWindow(updater: updater)
        updater.present = { [weak self] in self?.updateWindow?.show() }
        updater.isBusy = { [model] in model.isRunning }
        model.checkForUpdates = { [weak self] in self?.updater.checkNow() }
        model.openSettings = { [weak self] in self?.settingsWindow?.show() }
        model.openSetup = { [weak self] in self?.setupWindow?.show() }
        overlay = OverlayWindowController(model: model)
        reply = ReplyPanelController(app: model)
        model.overlayFrame = { [weak self] in self?.overlay?.frame }
        model.openReply = { [weak self] in self?.reply?.toggle(near: self?.overlay?.frame) }
        model.bringOverlayToFront = { [weak self] in self?.overlay?.bringToFront() }
        model.overlayIsCovered = { [weak self] in self?.overlay?.isCoveredByAnotherWindow() ?? false }
        menu = MenuBarController(
            model: model,
            openSettings: { [weak self] in self?.settingsWindow?.show() },
            openSetup: { [weak self] in self?.setupWindow?.show() },
            checkForUpdates: { [weak self] in self?.updater.checkNow() }
        )
        overlay?.show()
        updater.start()

        hotKeys = HotKeyCenter(shortcuts: [
            .init(keyCode: 1) { [model] in model.toggleRunning() },          // S
            .init(keyCode: 4) { [model] in model.toggleOverlayVisible() },   // H
            .init(keyCode: 2) { [model] in model.cycleDisplayMode() },       // D
            .init(keyCode: 37) { [model] in model.swapDirection() },         // L
            .init(keyCode: 15) { [model] in model.openReply() },             // R
            .init(keyCode: 35) { [model] in model.togglePause() },           // P
            .init(keyCode: 46) { [model] in model.markMoment() },            // M
        ])
        hotKeys?.setEnabled(model.globalShortcuts)
        model.startWatchingMeetingApps()
        observers.append(model.$showsInDock.dropFirst().receive(on: DispatchQueue.main).sink { shows in
            NSApp.setActivationPolicy(shows ? .regular : .accessory)
        })
        observers.append(model.$globalShortcuts.receive(on: DispatchQueue.main).sink { [weak self] enabled in
            self?.hotKeys?.setEnabled(enabled)
        })

        if !Preferences.didShowSetup { setupWindow?.show() }
        showWhatsNewIfUpdated(firstInstall: !Preferences.didShowSetup)
        if Preferences.autoStart { model.start() }
    }

    /// An app without a Dock icon has no menu bar of its own, and AppKit routes ⌘C, ⌘V, ⌘A and ⌘Z through the main menu: without
    /// this, a text field in the reply helper could not paste. The menu is not shown; its shortcuts are what matter.
    private func installEditMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        // What a Mac app has in its own menu, for when it shows in the Dock and ⌘Tab.
        let appMenu = NSMenu()
        let settings = appMenu.addItem(withTitle: tr("Settings…", "설정…"), action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: tr("Quit Ieum", "Ieum 종료"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: tr("Edit", "편집"))
        edit.addItem(withTitle: tr("Undo", "실행 취소"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: tr("Redo", "다시 실행"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: tr("Cut", "잘라내기"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: tr("Copy", "복사"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: tr("Paste", "붙여넣기"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: tr("Select All", "모두 선택"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = main
    }

    /// After an update, a short tour of what changed. A first install gets the setup window instead.
    private func showWhatsNewIfUpdated(firstInstall: Bool) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let pages = WhatsNewCatalog.pending(lastSeen: Preferences.lastSeenVersion, current: version, isFirstInstall: firstInstall)
        Preferences.lastSeenVersion = version
        guard !pages.isEmpty else { return }
        // Let the overlay appear first, so the tour opens over a finished launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [whatsNewWindow] in whatsNewWindow.show(pages: pages, version: version) }
    }

    /// Opens the tour again with everything from the last few releases (Settings → About).
    func showWhatsNew() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        whatsNewWindow.show(pages: WhatsNewCatalog.pending(lastSeen: WhatsNew.baseline, current: version, isFirstInstall: false), version: version)
    }

    /// Let the recognizer deliver its last sentences and the transcript file close before quitting.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.isRunning else { return .terminateNow }
        // Race a clean stop against a 4 s limit with separate tasks: a task group would wait for the stop
        // even after the timeout fires (stop is not cancellable while a model download or prompt is pending).
        Task {
            await model.stop()
            finishTermination()
        }
        Task {
            try? await Task.sleep(for: .seconds(4))
            finishTermination()
        }
        return .terminateLater
    }

    private var terminationReplied = false

    private func finishTermination() {
        guard !terminationReplied else { return }
        terminationReplied = true
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    @objc private func openSettingsFromMenu() { settingsWindow?.show() }

    /// Chosen with ⌘Tab or from the Dock: the captions come forward. If nothing of Ieum is on screen at all (the captions were
    /// hidden), they are shown, so the app never answers with nothing.
    func applicationDidBecomeActive(_ notification: Notification) {
        guard overlay != nil else { return }
        let hasWindow = NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) }
        if !model.overlayVisible, !hasWindow, model.showsInDock { model.setOverlayVisible(true) }
        overlay?.focus()
    }

    /// Opening the app again: with a Dock icon, the captions come forward; without one (a menu-bar app) the settings open,
    /// because there is nothing else to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if model.showsInDock {
            if !model.overlayVisible { model.setOverlayVisible(true) }
            overlay?.focus()
        } else {
            settingsWindow?.show()
        }
        return true
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(Preferences.showsInDock ? .regular : .accessory)
app.run()

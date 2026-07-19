import AppKit
import ServiceManagement
import WidgetKit

private let launchAtLoginDefaultsKey = "KimiQuotaLite.launchAtLogin"
private let kimiConsoleURL = URL(string: "https://www.kimi.com/code/console")!

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let usageService = KimiUsageService()
    private let defaults = UserDefaults.standard
    private var statusItem: NSStatusItem!
    private var statusMenu = NSMenu()
    private var displayTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        registerDefaults()
        configureStatusItem()
        configureUsageService()
        syncLaunchAtLogin()
        startDisplayTimer()
    }

    func applicationWillTerminate(_ notification: Notification) {
        usageService.stop()
        displayTimer?.invalidate()
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func registerDefaults() {
        defaults.register(defaults: [launchAtLoginDefaultsKey: true])
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "moon.stars.fill",
                accessibilityDescription: "Kimi Quota Lite"
            )
            button.imagePosition = .imageLeading
        }
        statusMenu.delegate = self
        statusItem.menu = statusMenu
        refreshInterface()
    }

    private func configureUsageService() {
        usageService.onChange = { [weak self] in
            guard let self else { return }
            syncWidgetSnapshot()
            refreshInterface()
        }
        usageService.start()
    }

    private func startDisplayTimer() {
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            self?.refreshInterface()
        }
        RunLoop.main.add(timer, forMode: .common)
        displayTimer = timer
    }

    private func refreshInterface() {
        updateStatusItem()
        rebuildMenu()
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        if let window = primaryWindow {
            var title = formatQuotaPercent(window.remainingPercent)
            if let reset = window.resetsAt {
                title += " · " + formatCompactResetDistance(
                    until: reset,
                    isChinese: isChinese
                )
            }
            button.title = "  \(title)"
            button.toolTip = text(
                "Kimi quota: \(formatQuotaPercent(window.remainingPercent)) remaining",
                "Kimi 额度：剩余 \(formatQuotaPercent(window.remainingPercent))"
            )
        } else {
            button.title = ""
            button.toolTip = text("Kimi quota unavailable", "Kimi 额度暂不可用")
        }
    }

    private func rebuildMenu() {
        statusMenu.removeAllItems()

        let header = NSMenuItem(title: text("Kimi Quota Lite", "Kimi 额度小组件"), action: nil, keyEquivalent: "")
        header.isEnabled = false
        statusMenu.addItem(header)

        addUsageItems()
        statusMenu.addItem(.separator())

        let refresh = NSMenuItem(
            title: text("Refresh Now", "立即刷新"),
            action: #selector(refreshUsage(_:)),
            keyEquivalent: "r"
        )
        refresh.target = self
        refresh.isEnabled = !usageIsLoading
        statusMenu.addItem(refresh)

        let console = NSMenuItem(
            title: text("Open Kimi Console", "打开 Kimi 控制台"),
            action: #selector(openConsole(_:)),
            keyEquivalent: ""
        )
        console.target = self
        statusMenu.addItem(console)

        if KimiAPIKeyStore.load() != nil {
            let clearKey = NSMenuItem(
                title: text("Clear API Key", "清除 API Key"),
                action: #selector(clearAPIKey(_:)),
                keyEquivalent: ""
            )
            clearKey.target = self
            statusMenu.addItem(clearKey)
        } else {
            let setKey = NSMenuItem(
                title: text("Set Kimi API Key…", "设置 Kimi API Key…"),
                action: #selector(setAPIKey(_:)),
                keyEquivalent: ""
            )
            setKey.target = self
            statusMenu.addItem(setKey)
        }

        let widgetHelp = NSMenuItem(
            title: text("Add macOS Widget…", "添加 macOS 小组件…"),
            action: #selector(showWidgetHelp(_:)),
            keyEquivalent: ""
        )
        widgetHelp.target = self
        statusMenu.addItem(widgetHelp)

        let login = NSMenuItem(
            title: text("Launch at Login", "登录时启动"),
            action: #selector(toggleLaunchAtLogin(_:)),
            keyEquivalent: ""
        )
        login.target = self
        login.state = launchAtLoginEnabled ? .on : .off
        statusMenu.addItem(login)

        let openKimi = NSMenuItem(
            title: text("Open Kimi", "打开 Kimi"),
            action: #selector(openKimiApp(_:)),
            keyEquivalent: ""
        )
        openKimi.target = self
        statusMenu.addItem(openKimi)

        statusMenu.addItem(.separator())
        let privacy = NSMenuItem(
            title: text(
                "Read-only quota; no conversation or file access",
                "只读额度，不读取对话或文件"
            ),
            action: nil,
            keyEquivalent: ""
        )
        privacy.isEnabled = false
        statusMenu.addItem(privacy)

        let quit = NSMenuItem(
            title: text("Quit Kimi Quota Lite", "退出 Kimi 额度小组件"),
            action: #selector(quitApp(_:)),
            keyEquivalent: "q"
        )
        quit.target = self
        statusMenu.addItem(quit)
    }

    private func addUsageItems() {
        guard let snapshot = usageService.snapshot else {
            switch usageService.status {
            case .loading:
                addDisabled(text("Reading Kimi quota…", "正在读取 Kimi 额度…"))
            case let .unavailable(message):
                if message == KimiUsageError.notLoggedIn.message || message == KimiUsageError.unauthorized.message {
                    let item = NSMenuItem(
                        title: text("Not logged in · how to sign in", "未登录 Kimi · 查看登录方法"),
                        action: #selector(showLoginHelp(_:)),
                        keyEquivalent: ""
                    )
                    item.target = self
                    statusMenu.addItem(item)
                } else {
                    addDisabled(localizedUsageError(message))
                }
            default:
                addDisabled(text("Waiting for Kimi quota…", "正在等待 Kimi 额度…"))
            }
            return
        }

        for limit in snapshot.limits {
            for window in [limit.primary, limit.secondary].compactMap({ $0 }) {
                let duration = window.windowDurationMins.map(durationLabel)
                    ?? text("Current window", "当前周期")
                var title = "\(limit.name) · \(duration): \(formatQuotaPercent(window.remainingPercent))"
                if let reset = window.resetsAt {
                    title += text(
                        " · resets in \(formatResetDistance(reset))",
                        " · \(formatResetDistance(reset))后重置"
                    )
                }
                addDisabled(title)
            }
        }

        let plan = snapshot.limits.first?.planType
        let footerTitle: String
        if let plan, !plan.isEmpty {
            footerTitle = text(
                "\(plan) · Updated \(formatDate(snapshot.fetchedAt))",
                "\(plan) · 更新于 \(formatDate(snapshot.fetchedAt))"
            )
        } else {
            footerTitle = text(
                "Updated \(formatDate(snapshot.fetchedAt))",
                "更新于 \(formatDate(snapshot.fetchedAt))"
            )
        }
        addDisabled(footerTitle)
    }

    private func addDisabled(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        statusMenu.addItem(item)
    }

    private func syncWidgetSnapshot() {
        guard let snapshot = usageService.snapshot else { return }
        let windows = snapshot.limits.flatMap { limit in
            [limit.primary, limit.secondary].enumerated().compactMap { pair -> WidgetQuotaWindow? in
                guard let window = pair.element else { return nil }
                return WidgetQuotaWindow(
                    id: "\(limit.id)-\(pair.offset)",
                    name: limit.name,
                    planType: limit.planType,
                    remainingPercent: window.remainingPercent,
                    windowDurationMins: window.windowDurationMins,
                    resetsAt: window.resetsAt
                )
            }
        }
        let widgetSnapshot = WidgetQuotaSnapshot(
            windows: windows,
            resetCredits: snapshot.resetCredits,
            fetchedAt: snapshot.fetchedAt
        )
        if WidgetSnapshotStore.save(widgetSnapshot) {
            WidgetCenter.shared.reloadTimelines(ofKind: kimiHelperWidgetKind)
        }
    }

    private var primaryWindow: KimiUsageWindow? {
        guard let snapshot = usageService.snapshot else { return nil }
        return snapshot.limits.first(where: { $0.id == "kimi" })?.primary
            ?? snapshot.limits.first?.primary
    }

    private var usageIsLoading: Bool {
        if case .loading = usageService.status { return true }
        return false
    }

    private var launchAtLoginEnabled: Bool {
        defaults.bool(forKey: launchAtLoginDefaultsKey)
    }

    private func syncLaunchAtLogin() {
        guard launchAtLoginEnabled, SMAppService.mainApp.status == .notRegistered else { return }
        try? SMAppService.mainApp.register()
    }

    @objc private func refreshUsage(_ sender: Any?) {
        usageService.refresh()
    }

    @objc private func openConsole(_ sender: Any?) {
        NSWorkspace.shared.open(kimiConsoleURL)
    }

    @objc private func setAPIKey(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = text("Set Kimi API Key", "设置 Kimi API Key")
        alert.informativeText = text(
            "Paste a Coding Plan API key (starts with sk-kimi-) from the Kimi Code console. It is stored only in your macOS Keychain and used instead of the CLI login.",
            "粘贴 Kimi Code 控制台生成的 Coding Plan API Key（sk-kimi- 开头）。只保存在 macOS 钥匙串中，设置后将代替 CLI 登录凭据。"
        )
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "sk-kimi-…"
        alert.accessoryView = field
        alert.addButton(withTitle: text("Save", "保存"))
        alert.addButton(withTitle: text("Cancel", "取消"))
        if alert.runModal() == .alertFirstButtonReturn {
            let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                KimiAPIKeyStore.save(key)
                usageService.refresh()
            }
        }
        refreshInterface()
    }

    @objc private func clearAPIKey(_ sender: Any?) {
        KimiAPIKeyStore.delete()
        usageService.refresh()
        refreshInterface()
    }

    @objc private func showLoginHelp(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = text("Sign in to Kimi", "登录 Kimi")
        alert.informativeText = text(
            "Run this once in Terminal, then come back and choose Refresh Now:\n\n~/.kimi-code/bin/kimi login\n\nOr use Set Kimi API Key… to paste a sk-kimi- key from the Kimi Code console.",
            "先在终端执行一次以下命令，再回来点「立即刷新」：\n\n~/.kimi-code/bin/kimi login\n\n或者点「设置 Kimi API Key…」粘贴 Kimi Code 控制台生成的 sk-kimi- 密钥。"
        )
        alert.addButton(withTitle: text("Got It", "知道了"))
        alert.runModal()
    }

    @objc private func toggleLaunchAtLogin(_ sender: Any?) {
        let enable = !launchAtLoginEnabled
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            defaults.set(enable, forKey: launchAtLoginDefaultsKey)
        } catch {
            showError(error.localizedDescription)
        }
        refreshInterface()
    }

    @objc private func showWidgetHelp(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = text("Add Kimi Quota Lite", "添加 Kimi 额度小组件")
        if #available(macOS 14.0, *) {
            alert.informativeText = text(
                "Control-click an empty area of the desktop, choose Edit Widgets, search for Kimi Quota Lite, and drag the widget to the desktop or Notification Center. Keep this menu bar app running so quota data stays fresh.",
                "在桌面空白处右键，选择“编辑小组件”，搜索“Kimi 额度小组件”，再拖到桌面或通知中心。请保持菜单栏程序运行，以便额度持续刷新。"
            )
        } else {
            alert.informativeText = text(
                "Open Notification Center, choose Edit Widgets, and search for Kimi Quota Lite. Keep this menu bar app running so quota data stays fresh.",
                "打开通知中心，选择“编辑小组件”，再搜索“Kimi 额度小组件”。请保持菜单栏程序运行，以便额度持续刷新。"
            )
        }
        alert.addButton(withTitle: text("Got It", "知道了"))
        alert.runModal()
    }

    @objc private func openKimiApp(_ sender: Any?) {
        let appURL = URL(fileURLWithPath: "/Applications/Kimi.app")
        guard FileManager.default.fileExists(atPath: appURL.path) else {
            showError(text("Kimi app was not found in /Applications.", "未在 /Applications 找到 Kimi 应用。"))
            return
        }
        NSWorkspace.shared.open(appURL)
    }

    @objc private func quitApp(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    private var isChinese: Bool {
        Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true
    }

    private func text(_ english: String, _ chinese: String) -> String {
        isChinese ? chinese : english
    }

    private func localizedUsageError(_ message: String) -> String {
        guard isChinese else { return message }
        if message == KimiUsageError.malformed.message { return "Kimi 额度暂不可用。" }
        if message.hasPrefix("HTTP ") { return "Kimi 额度服务返回异常（\(message)）。" }
        return "Kimi 额度暂不可用，请检查网络后重试。"
    }

    private func durationLabel(_ minutes: Int) -> String {
        if minutes % 10080 == 0 { return text("\(minutes / 10080)w quota", "\(minutes / 10080)周额度") }
        if minutes % 1440 == 0 { return text("\(minutes / 1440)d window", "\(minutes / 1440)天周期") }
        if minutes % 60 == 0 { return text("\(minutes / 60)h window", "\(minutes / 60)小时周期") }
        return text("\(minutes)m window", "\(minutes)分钟周期")
    }

    private func formatResetDistance(_ date: Date) -> String {
        formatCompactResetDistance(until: date, isChinese: isChinese)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US")
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = text("Kimi Quota Lite", "Kimi 额度小组件")
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}

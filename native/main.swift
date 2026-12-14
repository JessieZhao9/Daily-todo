import Cocoa
import WebKit

let storeDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Daily", isDirectory: true)
let storeFile = storeDir.appendingPathComponent("data.json")
let legacyFile = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/DeskTodo/data.json")

/// 从旧版本（待办清单）目录迁移数据，只在首次启动时执行
func migrateLegacyDataIfNeeded() {
    let fm = FileManager.default
    guard !fm.fileExists(atPath: storeFile.path), fm.fileExists(atPath: legacyFile.path) else { return }
    try? fm.createDirectory(at: storeDir, withIntermediateDirectories: true)
    try? fm.copyItem(at: legacyFile, to: storeFile)
}

func loadInitialJSON() -> String {
    if let s = try? String(contentsOf: storeFile, encoding: .utf8),
       !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return s
    }
    return "null"
}

func saveJSON(_ s: String) {
    do {
        try FileManager.default.createDirectory(at: storeDir, withIntermediateDirectories: true)
        try s.write(to: storeFile, atomically: true, encoding: .utf8)
    } catch {
        NSLog("Daily 保存失败: \(error)")
    }
}

/// 让页面背景透出底层的毛玻璃。
/// 公开接口只有 underPageBackgroundColor；WebKit 仍保留了关闭底色的私有开关，运行时确认存在后再调用。
func enableWebViewTransparency(_ webView: WKWebView) {
    webView.underPageBackgroundColor = .clear

    if let method = class_getInstanceMethod(WKWebView.self, NSSelectorFromString("_setDrawsBackground:")) {
        typealias BoolSetter = @convention(c) (AnyObject, Selector, Bool) -> Void
        let selector = NSSelectorFromString("_setDrawsBackground:")
        unsafeBitCast(method_getImplementation(method), to: BoolSetter.self)(webView, selector, false)
    }

    if let method = class_getInstanceMethod(WKWebView.self, NSSelectorFromString("_setBackgroundColor:")) {
        typealias ColorSetter = @convention(c) (AnyObject, Selector, NSColor) -> Void
        let selector = NSSelectorFromString("_setBackgroundColor:")
        unsafeBitCast(method_getImplementation(method), to: ColorSetter.self)(webView, selector, .clear)
    }
}

final class WidgetWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// 顶部标题区无交互元素，在此区域按下即拖动窗口；其余区域交给网页处理点击。
final class DragWebView: WKWebView {
    var dragZoneHeight: CGFloat = 46

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let inDragZone = (isFlipped ? point.y < dragZoneHeight : point.y > bounds.height - dragZoneHeight)
            && point.x < bounds.width - 96
        if inDragZone {
            window?.performDrag(with: event)
            return
        }
        super.mouseDown(with: event)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    var window: WidgetWindow!
    var webView: DragWebView!

    let widgetSize = NSSize(width: 382, height: 726)
    let frameName = "DailyWidgetFrame"

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        migrateLegacyDataIfNeeded()

        // 小屏（如 1280×720）上按可用高度收缩，避免窗口超出屏幕
        var size = widgetSize
        if let visible = NSScreen.main?.visibleFrame {
            size.height = min(size.height, max(520, visible.height - 36))
            size.width = min(size.width, visible.width - 24)
        }

        let rect = NSRect(origin: .zero, size: size)
        window = WidgetWindow(contentRect: rect, styleMask: [.borderless, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 340, height: 520)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .normal
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        // 桌面小组件：失活不隐藏、不随「点击桌面显示桌面」被收走
        window.hidesOnDeactivate = false
        window.isFloatingPanel = false
        window.becomesKeyOnlyIfNeeded = false
        window.isReleasedWhenClosed = false
        window.title = "Daily"

        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(self, name: "store")
        controller.add(self, name: "win")
        controller.addUserScript(WKUserScript(
            source: "window.__INITIAL_DATA__ = \(loadInitialJSON());",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        config.userContentController = controller

        let backdrop = NSVisualEffectView(frame: rect)
        backdrop.material = .hudWindow
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 18
        backdrop.layer?.masksToBounds = true
        backdrop.autoresizingMask = [.width, .height]
        window.contentView = backdrop

        webView = DragWebView(frame: rect, configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.wantsLayer = true
        webView.layer?.cornerRadius = 18
        webView.layer?.masksToBounds = true
        enableWebViewTransparency(webView)
        backdrop.addSubview(webView)

        if let html = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(html, allowingReadAccessTo: html.deletingLastPathComponent())
        }

        if !window.setFrameUsingName(frameName) {
            window.center()
        }
        window.setFrameAutosaveName(frameName)

        // 兼容屏幕变化：恢复的尺寸/位置若跑出可视区域，拉回屏幕内
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            if !window.frame.intersects(visible) { window.center() }
            let f = window.frame
            let w = min(max(f.width, window.minSize.width), visible.width - 16)
            let h = min(max(f.height, window.minSize.height), visible.height - 16)
            if w != f.width || h != f.height || f.maxY > visible.maxY || f.minY < visible.minY {
                let top = min(f.maxY, visible.maxY - 8)
                window.setFrame(NSRect(x: f.minX, y: top - h, width: w, height: h), display: false)
            }
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func buildMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 Daily",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "隐藏 Daily",
                        action: #selector(NSApplication.hide(_:)),
                        keyEquivalent: "h")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出 Daily",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        appItem.submenu = appMenu

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化",
                           action: #selector(NSWindow.performMiniaturize(_:)),
                           keyEquivalent: "m")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = mainMenu
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        switch message.name {
        case "store":
            if let json = message.body as? String { saveJSON(json) }
        case "win":
            NSLog("Daily 收到窗口指令: \(String(describing: message.body))")
            if let cmd = message.body as? String {
                if cmd == "minimize" {
                    window.miniaturize(nil)
                } else if cmd == "close" {
                    // 只收起面板，不退出应用：误触后点 Dock 图标可立即恢复，数据不受影响
                    window.orderOut(nil)
                }
            } else if let dict = message.body as? [String: Any] {
                if let w = dict["w"] as? NSNumber, let h = dict["h"] as? NSNumber {
                    resize(to: NSSize(width: w.doubleValue, height: h.doubleValue))
                } else if let pin = dict["pin"] as? Bool {
                    // 固定 = 普通层级（可正常点击/输入，不浮顶遮挡工作窗口），靠 NSPanel + stationary 抗「点击桌面显示桌面」
                    window.level = .normal
                    window.collectionBehavior = pin ? [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary] : [.canJoinAllSpaces, .fullScreenAuxiliary]
                }
            }
        default:
            break
        }
    }

    /// 只允许首次加载本地页面；拦截表单提交/链接造成的页面跳转，避免窗口变空白
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.navigationType == .other {
            decisionHandler(.allow)
        } else {
            NSLog("Daily 拦截页面跳转: \(navigationAction.request.url?.absoluteString ?? "?")")
            decisionHandler(.cancel)
        }
    }

    /// 以左上角为锚点调整窗口尺寸，并限制在屏幕可用区域内
    private func resize(to size: NSSize) {
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        let w = min(max(size.width, window.minSize.width), visible.width - 16)
        let h = min(max(size.height, window.minSize.height), visible.height - 16)
        let origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - h)
        window.setFrame(NSRect(origin: origin, size: NSSize(width: w, height: h)), display: true)
    }

    /// 关闭窗口不退出应用（默认已是 false，显式写明避免误改）
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// JS 的 confirm 弹窗：没有这个代理时 WKWebView 会静默返回 false
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        let result = alert.runModal()
        completionHandler(result == .alertFirstButtonReturn)
    }

    /// JS 的 alert 弹窗
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        completionHandler()
    }

    /// 点 Dock 图标重新显示面板
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

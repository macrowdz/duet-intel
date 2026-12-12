// Duet for Intel Macs: a native window around claude.ai/duet.
// The official Claude Duet Mac app is Apple-silicon only; this runs anywhere macOS 11+ does.
import AppKit
import WebKit

let duetURL = URL(string: "https://claude.ai/duet")!
let safariUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    var window: NSWindow!
    var web: WKWebView!

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMenu()
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()          // keeps you signed in between launches
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        if #available(macOS 11.0, *) { config.defaultWebpagePreferences.allowsContentJavaScript = true }

        web = WKWebView(frame: .zero, configuration: config)
        web.customUserAgent = safariUA
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.allowsMagnification = true

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Claude Duet"
        window.minSize = NSSize(width: 420, height: 500)
        window.contentView = web
        window.delegate = self
        window.setFrameAutosaveName("DuetMainWindow")
        if window.frame.origin == .zero { window.center() }
        window.makeKeyAndOrderFront(nil)
        web.load(URLRequest(url: duetURL))
        NSApp.activate(ignoringOtherApps: true)
    }

    // Closing the window hides it; clicking the Dock icon brings it back, like Messages.
    func windowShouldClose(_ sender: NSWindow) -> Bool { sender.orderOut(nil); return false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil); return true
    }

    // Stay on claude.ai / anthropic sign-in pages; send everything else to the default browser.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, let host = url.host?.lowercased() else { decisionHandler(.allow); return }
        let inApp = ["claude.ai", "claude.com", "anthropic.com", "accounts.google.com", "appleid.apple.com", "challenges.cloudflare.com"]
            .contains { host == $0 || host.hasSuffix("." + $0) }
        if inApp || action.targetFrame?.isMainFrame == false || url.scheme == "about" || url.scheme == "blob" || url.scheme == "data" {
            decisionHandler(.allow)
        } else {
            NSWorkspace.shared.open(url); decisionHandler(.cancel)
        }
    }

    // target=_blank links: open in this window if claude, otherwise in the browser.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if let host = url.host, host.hasSuffix("claude.ai") { webView.load(URLRequest(url: url)) }
            else { NSWorkspace.shared.open(url) }
        }
        return nil
    }

    // File uploads.
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.beginSheetModal(for: window) { completionHandler($0 == .OK ? panel.urls : nil) }
    }

    // Microphone for voice (macOS 12+).
    @available(macOS 12.0, *)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(origin.host.hasSuffix("claude.ai") ? .grant : .prompt)
    }

    // JS alert/confirm.
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert(); a.messageText = message; a.runModal(); completionHandler()
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert(); a.messageText = message; a.addButton(withTitle: "OK"); a.addButton(withTitle: "Cancel")
        completionHandler(a.runModal() == .alertFirstButtonReturn)
    }

    @objc func goHome() { web.load(URLRequest(url: duetURL)) }
    @objc func reload() { web.reload() }
    @objc func back() { web.goBack() }
    @objc func forward() { web.goForward() }
    @objc func zoomIn() { web.magnification += 0.1 }
    @objc func zoomOut() { web.magnification = max(0.5, web.magnification - 0.1) }
    @objc func zoomReset() { web.magnification = 1 }

    func buildMenu() {
        let main = NSMenu()
        func top(_ title: String, _ items: [NSMenuItem]) {
            let item = NSMenuItem(); let m = NSMenu(title: title); items.forEach(m.addItem); item.submenu = m; main.addItem(item)
        }
        func mi(_ t: String, _ a: Selector?, _ k: String, _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.keyEquivalentModifierMask = mods; i.target = target; return i
        }
        top("Claude Duet", [
            mi("About Claude Duet", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            mi("Hide Claude Duet", #selector(NSApplication.hide(_:)), "h"),
            mi("Quit Claude Duet", #selector(NSApplication.terminate(_:)), "q")])
        top("Edit", [
            mi("Undo", Selector(("undo:")), "z"), mi("Redo", Selector(("redo:")), "z", [.command, .shift]), .separator(),
            mi("Cut", #selector(NSText.cut(_:)), "x"), mi("Copy", #selector(NSText.copy(_:)), "c"),
            mi("Paste", #selector(NSText.paste(_:)), "v"), mi("Select All", #selector(NSText.selectAll(_:)), "a")])
        top("View", [
            mi("Home", #selector(goHome), "1", target: self), mi("Reload", #selector(reload), "r", target: self),
            mi("Back", #selector(back), "[", target: self), mi("Forward", #selector(forward), "]", target: self), .separator(),
            mi("Zoom In", #selector(zoomIn), "=", target: self), mi("Zoom Out", #selector(zoomOut), "-", target: self),
            mi("Actual Size", #selector(zoomReset), "0", target: self), .separator(),
            mi("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])])
        top("Window", [
            mi("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            mi("Close", #selector(NSWindow.performClose(_:)), "w")])
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

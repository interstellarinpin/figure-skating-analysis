// Jump Compare — native macOS app.
// A window with a WebKit view that runs web/compare.html from inside the app bundle.
// No browser, no server, works offline. Build with mac/build.sh.
import Cocoa
import UniformTypeIdentifiers
import WebKit

final class AppDelegate: NSObject, NSApplicationDelegate, WKUIDelegate, WKNavigationDelegate {
    var window: NSWindow!
    var webView: WKWebView!

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()

        let config = WKWebViewConfiguration()
        // Let the page start/stop videos itself (linked play, first-frame priming).
        config.mediaTypesRequiringUserActionForPlayback = []
        // Mark the page as running inside the app so web-only bits (install tips,
        // links to the rest of the website) are hidden.
        let marker = """
        document.documentElement.classList.add('in-app');
        """
        config.userContentController.addUserScript(
            WKUserScript(source: marker, injectionTime: .atDocumentStart, forMainFrameOnly: true))

        webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = self
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground") // no white flash while loading

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "Jump Compare"
        window.minSize = NSSize(width: 420, height: 560)
        window.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0.04, green: 0.067, blue: 0.125, alpha: 1)
                : NSColor(srgbRed: 0.918, green: 0.945, blue: 0.973, alpha: 1)
        }
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentView = webView
        window.center()
        window.setFrameAutosaveName("JumpCompareMainWindow")
        window.makeKeyAndOrderFront(nil)

        let web = Bundle.main.resourceURL!.appendingPathComponent("web", isDirectory: true)
        webView.loadFileURL(web.appendingPathComponent("compare.html"), allowingReadAccessTo: web)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // <input type="file"> in the page: show the standard Open panel (Photos is in its sidebar).
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.movie]
        panel.message = "Choose a video to compare"
        panel.beginSheetModal(for: window) { result in
            completionHandler(result == .OK ? panel.urls : nil)
        }
    }

    // Any web link opens in the default browser instead of replacing the app's page.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url, action.navigationType == .linkActivated,
           url.scheme == "http" || url.scheme == "https" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // Self-test (developer use only): JC_SELFTEST_DIR=/some/dir ./JumpCompare
    // loads the bundled sample clips, checks linked scrubbing, writes a snapshot of the
    // page to that folder, prints the results and quits. Normal launches skip this.
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let dir = ProcessInfo.processInfo.environment["JC_SELFTEST_DIR"] else { return }
        let js = """
        const sleep = ms => new Promise(r => setTimeout(r, ms));
        document.querySelectorAll('.panel.A [data-quick] button')[1].click();
        document.querySelectorAll('.panel.B [data-quick] button')[0].click();
        await sleep(2500);
        const v = [...document.querySelectorAll('video')];
        v[0].currentTime = 0.5; v[1].currentTime = 1.0; await sleep(500);
        const before = v.map(x => +x.currentTime.toFixed(2));
        const bt = document.getElementById('bothTrack'); await sleep(60);
        bt.value = String(parseInt(bt.value, 10) + 1000);
        bt.dispatchEvent(new Event('input', {bubbles: true}));
        await sleep(700);
        return JSON.stringify({
          inApp: document.documentElement.classList.contains('in-app'),
          footer: getComputedStyle(document.querySelector('footer')).display,
          layout: document.getElementById('grid').className,
          dims: v.map(x => x.videoWidth + 'x' + x.videoHeight),
          readyState: v.map(x => x.readyState),
          before, afterBothPlus1s: v.map(x => +x.currentTime.toFixed(2))
        });
        """
        webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
            switch result {
            case .success(let value): print("SELFTEST", value as? String ?? "\(value)")
            case .failure(let error): print("SELFTEST-ERROR", error)
            }
            webView.takeSnapshot(with: nil) { image, _ in
                if let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("selftest.png"))
                    print("SELFTEST snapshot saved")
                }
                fflush(stdout)
                NSApp.terminate(nil)
            }
        }
    }

    // If the web content process ever dies, reload instead of showing a blank window.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    @objc func reloadPage(_ sender: Any?) { webView.reload() }

    private func buildMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Jump Compare",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Jump Compare", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others",
                                         action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Jump Compare", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let viewItem = NSMenuItem(); main.addItem(viewItem)
        let view = NSMenu(title: "View")
        view.addItem(withTitle: "Reload", action: #selector(reloadPage(_:)), keyEquivalent: "r")
        let fs = view.addItem(withTitle: "Enter Full Screen",
                              action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = view

        let windowItem = NSMenuItem(); main.addItem(windowItem)
        let win = NSMenu(title: "Window")
        win.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = win
        NSApp.windowsMenu = win

        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

// Checkbit for macOS – Bit floats above every app; the board opens in its own window.
// Bit knows which app is in front and how long you have been away (nothing else),
// and that information stays inside Checkbit on this Mac.
import Cocoa
import WebKit
import UniformTypeIdentifiers
import Carbon
import Security

final class BitPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// Slack / Notion tokens live in the macOS Keychain, not in the page's storage.
enum Keychain {
    static let service = "vn.checkbit.app"
    static func base(_ k: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: k]
    }
    static func get(_ k: String) -> String {
        var q = base(k)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }
    static func set(_ k: String, _ v: String) {
        if get(k) == v { return }
        SecItemDelete(base(k) as CFDictionary)
        if v.isEmpty { return }
        var add = base(k)
        add[kSecValueData as String] = Data(v.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecAttrLabel as String] = "Checkbit – \(k) token"
        SecItemAdd(add as CFDictionary, nil)
    }
}

// ⌥Space anywhere → quick-add a task (Carbon hot key: no Accessibility permission needed)
var hotKeyRef: EventHotKeyRef?
func registerQuickAddHotKey() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
        DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.quickAdd() }
        return noErr
    }, 1, &spec, nil, nil)
    let id = EventHotKeyID(signature: OSType(0x43424954), id: 1)   // 'CBIT'
    RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &hotKeyRef)
}

// MARK: dữ liệu trên ổ: ~/Library/Application Support/Checkbit/data.json + images/ (không giới hạn 5 MB như bộ nhớ trang)
enum Store {
    static var dir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Checkbit", isDirectory: true)
    }
    static var dataFile: URL { dir.appendingPathComponent("data.json") }
    static var imgDir: URL { dir.appendingPathComponent("images", isDirectory: true) }
    // chỉ tên do trang tạo: chữ thường/số + đuôi ảnh, không có "/" hay ".."
    static func imgURL(_ name: String) -> URL? {
        guard name.range(of: "^[a-z0-9]{6,40}\\.(jpg|png|gif|webp)$", options: .regularExpression) != nil else { return nil }
        return imgDir.appendingPathComponent(name)
    }
    static func mime(_ name: String) -> String {
        switch (name as NSString).pathExtension {
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        default: return "image/jpeg"
        }
    }
    static func ensureDirs() { try? FileManager.default.createDirectory(at: imgDir, withIntermediateDirectories: true) }
}

// <img src="cbimg://img/<tên>"> → đọc ảnh trong thư mục images
final class ImgScheme: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let f = Store.imgURL(url.lastPathComponent), let d = try? Data(contentsOf: f) else {
            task.didFailWithError(NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist)); return
        }
        let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": Store.mime(f.lastPathComponent), "Content-Length": "\(d.count)",
                           "Access-Control-Allow-Origin": "*", "Cache-Control": "max-age=31536000"])!
        task.didReceive(resp); task.didReceive(d); task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate,
                         WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    var web: WKWebView!
    var panel: BitPanel!
    var board: NSWindow!
    var status: NSStatusItem!
    var boardMode = false
    var hitRects: [NSRect] = []
    var dragging = false
    var host: NSView!               // panel content; holds the web view so the panel can shrink while dragging
    var dragTimer: Timer?           // native drag: follows the mouse until the button is released
    var dragGrab = NSPoint.zero     // mouse position inside the shrunken panel
    var stageRect: NSRect?         // Bit itself, in web coordinates of the floating panel
    var corner = "br"               // where Bit sits inside the panel: t/b + l/r
    var pendingAnchor: NSPoint?     // keep Bit at this screen point after the corner changes
    var needsLayout = true
    var screenLocked = false        // lock screen up → don't count it as you using the Mac
    let bitSize = NSSize(width: 320, height: 420)
    let defaults = UserDefaults.standard
    var focusOn = false             // "Chế độ tập trung": Bit stays quiet
    var focusItem: NSMenuItem!
    var quickPrev: NSRunningApplication?   // app to give focus back to after quick-add
    var pageReady = false
    var updateItem: NSMenuItem!     // "Cập nhật Checkbit lên x.y…" – shown when GitHub has a newer version
    var latest: [String: Any]?      // version.json of the newer version
    var updating = false

    var backupDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Checkbit Backups", isDirectory: true)
    }

    // MARK: launch
    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()

        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(self, name: "bit")
        cfg.setURLSchemeHandler(ImgScheme(), forURLScheme: "cbimg")
        Store.ensureDirs()
        installBootScripts(cfg.userContentController)
        focusOn = defaults.bool(forKey: "focusOn")
        cfg.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        web = WKWebView(frame: NSRect(origin: .zero, size: bitSize), configuration: cfg)
        web.setValue(false, forKey: "drawsBackground")
        web.uiDelegate = self
        web.navigationDelegate = self
        if #available(macOS 13.3, *) { web.isInspectable = true }

        // floating, borderless, transparent panel for Bit
        panel = BitPanel(contentRect: bitFrame(), styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        host = NSView(frame: NSRect(origin: .zero, size: bitSize))
        web.frame = host.bounds
        host.addSubview(web)
        panel.contentView = host

        // normal window for the full board
        board = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        board.title = "Checkbit"
        board.minSize = NSSize(width: 720, height: 520)
        board.isReleasedWhenClosed = false
        board.delegate = self
        board.setFrameAutosaveName("CheckbitBoard")

        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        panel.orderFrontRegardless()

        setupStatusItem()

        // what you're doing: front app + idle time
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.sendActivity() }
        // let clicks pass through the transparent part of the floating panel
        Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.updateClickThrough() }
        // monitors plugged / unplugged / rearranged → keep Bit on a visible screen
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        corner = defaults.string(forKey: "bitCorner") ?? "br"
        // opening the laptop / waking / unlocking → Bit comes to the front (and asks about today, once a day)
        let wc = NSWorkspace.shared.notificationCenter
        wc.addObserver(self, selector: #selector(macWoke), name: NSWorkspace.didWakeNotification, object: nil)
        wc.addObserver(self, selector: #selector(macWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        wc.addObserver(self, selector: #selector(macWoke), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(screenLock), name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(screenUnlock), name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        registerQuickAddHotKey()
        // new version on GitHub? check shortly after launch, then every 3 hours
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.checkUpdate() }
        Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { [weak self] _ in self?.checkUpdate() }
    }

    // MARK: update from GitHub (repo + version come from Info.plist, written by build.sh from index.html)
    var repo: String { Bundle.main.object(forInfoDictionaryKey: "CheckbitRepo") as? String ?? "" }
    var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    func newer(_ a: String, _ b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let d = (i < x.count ? x[i] : 0) - (i < y.count ? y[i] : 0)
            if d != 0 { return d > 0 }
        }
        return false
    }
    func jsonString(_ o: Any) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }
    func updateStatus(_ stage: String, _ msg: String = "") {
        js("window.__updateStatus && window.__updateStatus(\(jsonString(["stage": stage, "msg": msg])))")
    }
    func checkUpdate(manual: Bool = false) {
        guard !repo.isEmpty, !updating,
              let url = URL(string: "https://raw.githubusercontent.com/\(repo)/main/version.json?t=\(Int(Date().timeIntervalSince1970))") else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let d = data, (resp as? HTTPURLResponse)?.statusCode == 200,
                      let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                      let v = j["version"] as? String else {
                    if manual { self.updateStatus("error", "không đọc được thông tin bản mới trên GitHub") }
                    return
                }
                if self.newer(v, self.appVersion) {
                    self.latest = j
                    self.updateItem.title = "⬆ Cập nhật Checkbit lên \(v)…"
                    self.updateItem.isHidden = false
                    if self.pageReady { self.js("window.__bitUpdate && window.__bitUpdate(\(self.jsonString(j)))") }
                } else {
                    self.latest = nil
                    self.updateItem.isHidden = true
                    if manual { self.updateStatus("latest") }
                }
            }
        }.resume()
    }
    // download the repo zip, unpack it, run its install.sh --update (detached), then quit so it can replace the app
    func performUpdate() {
        guard !repo.isEmpty, !updating, let url = URL(string: "https://codeload.github.com/\(repo)/zip/refs/heads/main") else { return }
        updating = true
        updateStatus("downloading")
        let fail: (String) -> Void = { [weak self] m in DispatchQueue.main.async { self?.updating = false; self?.updateStatus("error", m) } }
        URLSession.shared.downloadTask(with: url) { [weak self] loc, resp, err in
            let fm = FileManager.default
            let work = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Checkbit/Update", isDirectory: true)
            try? fm.removeItem(at: work)
            try? fm.createDirectory(at: work, withIntermediateDirectories: true)
            let zip = work.appendingPathComponent("checkbit.zip")
            guard let loc = loc, (resp as? HTTPURLResponse)?.statusCode == 200, (try? fm.moveItem(at: loc, to: zip)) != nil else {
                fail(err?.localizedDescription ?? "không tải được bản mới từ GitHub"); return
            }
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-x", "-k", zip.path, work.path]
            do { try unzip.run(); unzip.waitUntilExit() } catch { fail("không giải nén được"); return }
            let dirs = (try? fm.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)) ?? []
            guard let src = dirs.first(where: { fm.fileExists(atPath: $0.appendingPathComponent("install.sh").path) }) else {
                fail("gói cập nhật thiếu install.sh"); return
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                let log = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/checkbit-update.log").path
                let run = Process()
                run.executableURL = URL(fileURLWithPath: "/bin/bash")
                // nohup + & : the installer keeps running after Checkbit quits
                run.arguments = ["-c", "nohup /bin/bash \"$0\" --update >> \"$1\" 2>&1 &",
                                 src.appendingPathComponent("install.sh").path, log]
                do { try run.run(); run.waitUntilExit() } catch { self.updating = false; self.updateStatus("error", "không chạy được trình cài đặt"); return }
                self.updateStatus("installing")
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { NSApp.terminate(nil) }
            }
        }.resume()
    }
    @objc func menuUpdate() { if latest != nil { performUpdate() } else { checkUpdate(manual: true) } }
    @objc func menuCheckUpdate() { checkUpdate(manual: true) }

    // MARK: checkbit:// links (e.g. from a Shortcuts automation when a Focus turns on/off)
    //   checkbit://focus/on · checkbit://focus/off · checkbit://focus/toggle · checkbit://add?text=…
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme?.lowercased() == "checkbit" {
            let host = url.host?.lowercased() ?? ""
            let arg = url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if host == "focus" {
                setFocus(arg == "toggle" ? !focusOn : (arg == "on" || arg == "1" || arg == "true"))
            } else if host == "add" {
                let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value ?? ""
                if text.isEmpty { quickAdd() } else if let d = try? JSONSerialization.data(withJSONObject: [text]),
                    let s = String(data: d, encoding: .utf8) { js("window.__quickAddText && window.__quickAddText(\(s)[0])") }
            }
        }
    }

    func setFocus(_ on: Bool) {
        focusOn = on
        defaults.set(on, forKey: "focusOn")
        focusItem?.state = on ? .on : .off
        js("window.__bitFocus && window.__bitFocus(\(on))")
    }
    @objc func menuFocus() { setFocus(!focusOn) }

    // MARK: quick add (⌥Space)
    func quickAdd() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { quickPrev = front }
        if boardMode {
            NSApp.activate(ignoringOtherApps: true)
            board.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKey()
        }
        js("window.__quickAdd && window.__quickAdd()")
    }
    @objc func menuQuickAdd() { quickAdd() }
    func quickDone() {
        if !boardMode, let p = quickPrev { p.activate(options: []) }
        quickPrev = nil
    }

    // MARK: daily backup → ~/Documents/Checkbit Backups (keeps the last 14 days, never the tokens)
    func writeBackup(name: String, text: String) {
        let fm = FileManager.default
        var dir = backupDir
        var ok = false
        for d in [backupDir, fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Checkbit/Backups", isDirectory: true)] {
            do {
                try fm.createDirectory(at: d, withIntermediateDirectories: true)
                try text.write(to: d.appendingPathComponent(name), atomically: true, encoding: .utf8)
                dir = d; ok = true; break
            } catch { continue }
        }
        if ok, let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            let olds = files.filter { $0.lastPathComponent.hasPrefix("checkbit-backup-") && $0.pathExtension == "json" }
                            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            for f in olds.dropFirst(14) { try? fm.removeItem(at: f) }
        }
        let res: [String: Any] = ["ok": ok, "dir": dir.path]
        if let d = try? JSONSerialization.data(withJSONObject: res), let s = String(data: d, encoding: .utf8) {
            js("window.__backupDone && window.__backupDone(\(s))")
        }
    }
    @objc func menuBackups() {
        let fm = FileManager.default
        let alt = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Checkbit/Backups", isDirectory: true)
        let d = fm.fileExists(atPath: backupDir.path) ? backupDir : alt
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        NSWorkspace.shared.open(d)
    }

    // MARK: wake / unlock
    @objc func screenLock() { screenLocked = true }
    @objc func screenUnlock() { screenLocked = false; bringBitBack() }
    @objc func macWoke() {
        // give the lock screen a moment to appear; if it does, wait for the unlock instead
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self = self, !self.screenLocked else { return }
            self.bringBitBack()
        }
    }
    func bringBitBack() {
        if !boardMode { panel.orderFrontRegardless(); needsLayout = true }
        js("window.__bitWake && window.__bitWake()")
        sendActivity()
    }

    @objc func screensChanged() { needsLayout = true; relayout() }

    // Bit can sit on any screen. Near a left / top edge the bubble opens to the other side,
    // and Bit itself is always kept fully on a visible screen.
    func relayout() {
        guard !boardMode, let st = stageRect else { return }
        let f = panel.frame
        var center = NSPoint(x: f.minX + st.midX, y: f.maxY - st.midY)
        let screens = NSScreen.screens
        // the screen Bit is on, or (dropped in a gap between screens) the nearest one
        func gap(_ r: NSRect) -> CGFloat {
            let dx = max(r.minX - center.x, 0, center.x - r.maxX)
            let dy = max(r.minY - center.y, 0, center.y - r.maxY)
            return dx * dx + dy * dy
        }
        let scr = screens.first { $0.frame.contains(center) } ?? screens.min { gap($0.frame) < gap($1.frame) }
        guard let v = scr?.visibleFrame else { return }
        let hw = st.width / 2, hh = st.height / 2
        center.x = min(max(center.x, v.minX + hw), v.maxX - hw)
        center.y = min(max(center.y, v.minY + hh), v.maxY - hh)
        let left = center.x - v.minX < 300
        let top = v.maxY - center.y < 300
        let c = (top ? "t" : "b") + (left ? "l" : "r")
        if c != corner {
            corner = c
            pendingAnchor = center
            js("window.__bitCorner && window.__bitCorner('\(c)')")
        } else {
            moveStage(to: center)
        }
    }

    func moveStage(to center: NSPoint) {
        guard let st = stageRect else { return }
        let h = panel.frame.height
        let o = NSPoint(x: center.x - st.midX, y: center.y + st.midY - h)
        panel.setFrameOrigin(o)
        defaults.set(NSStringFromPoint(o), forKey: "bitOrigin")
        defaults.set(corner, forKey: "bitCorner")
    }

    // With "Displays have separate Spaces" a window is drawn on one screen only (the one holding most of it).
    // The 320×420 panel is much bigger than Bit, so near a screen edge Bit got cut off and the drag broke.
    // While dragging, the panel shrinks to Bit alone and follows the mouse natively, so it crosses screens cleanly.
    func beginNativeDrag() -> Bool {
        guard let st = stageRect, st.width > 0 else { return false }
        let pad: CGFloat = 10
        let f = panel.frame
        let r = NSRect(x: f.minX + st.minX - pad, y: f.maxY - st.maxY - pad,
                       width: st.width + pad * 2, height: st.height + pad * 2)
        dragging = true
        panel.setFrame(r, display: false)
        web.frame = NSRect(x: -(st.minX - pad), y: r.height + (st.minY - pad) - bitSize.height,
                           width: bitSize.width, height: bitSize.height)
        panel.display()
        let m = NSEvent.mouseLocation
        dragGrab = NSPoint(x: m.x - r.minX, y: m.y - r.minY)
        let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in self?.dragTick() }
        RunLoop.main.add(t, forMode: .common)
        dragTimer = t
        return true
    }
    func dragTick() {
        if NSEvent.pressedMouseButtons & 1 == 0 { endNativeDrag(); return }
        let m = NSEvent.mouseLocation
        let o = NSPoint(x: m.x - dragGrab.x, y: m.y - dragGrab.y)
        if o != panel.frame.origin { panel.setFrameOrigin(o) }
    }
    func endNativeDrag() {
        guard let t = dragTimer else { return }
        t.invalidate(); dragTimer = nil
        let c = NSPoint(x: panel.frame.midX, y: panel.frame.midY)   // Bit's centre on screen
        if let st = stageRect {
            panel.setFrame(NSRect(x: c.x - st.midX, y: c.y + st.midY - bitSize.height,
                                  width: bitSize.width, height: bitSize.height), display: false)
        }
        web.frame = host.bounds
        panel.display()
        dragging = false
        js("window.__bitDragEnd && window.__bitDragEnd()")
        relayout()
    }

    func bitFrame() -> NSRect {
        let vis = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        if let s = defaults.string(forKey: "bitOrigin") {
            let o = NSPointFromString(s)
            let f = NSRect(origin: o, size: bitSize)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(f) }) { return f }
        }
        return NSRect(x: vis.maxX - bitSize.width - 8, y: vis.minY + 8, width: bitSize.width, height: bitSize.height)
    }

    // MARK: menus
    func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Thoát Checkbit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
        NSApp.mainMenu = main
    }

    func setupStatusItem() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let img = NSImage(systemSymbolName: "checkmark.square", accessibilityDescription: "Checkbit") {
            img.isTemplate = true
            status.button?.image = img
        } else {
            status.button?.title = "✓"
        }
        let m = NSMenu()
        updateItem = m.addItem(withTitle: "⬆ Cập nhật Checkbit…", action: #selector(menuUpdate), keyEquivalent: "")
        updateItem.target = self
        updateItem.isHidden = true
        m.addItem(withTitle: "Mở bảng việc", action: #selector(menuBoard), keyEquivalent: "b").target = self
        m.addItem(withTitle: "Hiện Bit", action: #selector(menuShowBit), keyEquivalent: "").target = self
        m.addItem(withTitle: "Thu nhỏ về Bit", action: #selector(menuToBit), keyEquivalent: "").target = self
        m.addItem(.separator())
        let qa = m.addItem(withTitle: "Thêm việc nhanh", action: #selector(menuQuickAdd), keyEquivalent: " ")
        qa.keyEquivalentModifierMask = [.option]; qa.target = self
        focusItem = m.addItem(withTitle: "Chế độ tập trung (Bit im lặng)", action: #selector(menuFocus), keyEquivalent: "")
        focusItem.target = self
        focusItem.state = focusOn ? .on : .off
        m.addItem(withTitle: "Mở thư mục sao lưu", action: #selector(menuBackups), keyEquivalent: "").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Góp ý cho Checkbit…", action: #selector(menuFeedback), keyEquivalent: "").target = self
        m.addItem(withTitle: "Kiểm tra cập nhật (đang dùng \(appVersion))", action: #selector(menuCheckUpdate), keyEquivalent: "").target = self
        m.addItem(withTitle: "Thoát Checkbit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = m
    }

    @objc func menuBoard() { openBoard() }
    @objc func menuFeedback() { openBoard(); js("window.__openFeedback && window.__openFeedback()") }
    @objc func menuToBit() { closeBoard() }
    @objc func menuShowBit() {
        if boardMode { closeBoard() }
        js("window.__bitShow && window.__bitShow()")
    }

    // MARK: board <-> Bit
    func openBoard() {
        if boardMode { NSApp.activate(ignoringOtherApps: true); board.makeKeyAndOrderFront(nil); return }
        boardMode = true
        if dragTimer != nil { endNativeDrag() }
        panel.orderOut(nil)
        web.removeFromSuperview()
        board.contentView = web
        if !board.setFrameUsingName("CheckbitBoard") { board.center() }
        NSApp.activate(ignoringOtherApps: true)
        board.makeKeyAndOrderFront(nil)
        js("window.__appMode && window.__appMode('board')")
    }

    func closeBoard() {
        guard boardMode else { return }
        boardMode = false
        board.saveFrame(usingName: "CheckbitBoard")
        board.orderOut(nil)
        board.contentView = NSView()
        web.frame = host.bounds
        host.addSubview(web)
        panel.orderFrontRegardless()
        js("window.__appMode && window.__appMode('bit')")
        needsLayout = true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === board { closeBoard(); return false }
        return true
    }

    // MARK: click-through for the transparent panel
    func updateClickThrough() {
        if boardMode || dragging {
            if panel.ignoresMouseEvents { panel.ignoresMouseEvents = false }
            return
        }
        let p = NSEvent.mouseLocation, f = panel.frame
        let local = NSPoint(x: p.x - f.minX, y: f.maxY - p.y)   // web coordinates (top-left origin)
        let inside = hitRects.contains { $0.contains(local) }
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
    }

    // MARK: activity
    @objc func frontAppChanged(_ n: Notification) { sendActivity() }

    func idleSeconds() -> Double {
        let types: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged]
        return types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }

    func sendActivity() {
        if screenLocked { return }
        let app = NSWorkspace.shared.frontmostApplication
        let info: [String: Any] = ["app": app?.localizedName ?? "", "bundle": app?.bundleIdentifier ?? "", "idle": idleSeconds()]
        guard let data = try? JSONSerialization.data(withJSONObject: info),
              let s = String(data: data, encoding: .utf8) else { return }
        js("window.__bitActivity && window.__bitActivity(\(s))")
    }

    func js(_ code: String) { web.evaluateJavaScript(code, completionHandler: nil) }

    // Scripts chạy trước trang: token Keychain, thông tin app, dữ liệu trong data.json.
    // Gọi lại trước mỗi lần tải lại trang để trang luôn nhận dữ liệu mới nhất.
    func installBootScripts(_ uc: WKUserContentController) {
        uc.removeAllUserScripts()
        func add(_ src: String) { uc.addUserScript(WKUserScript(source: src, injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
        add("window.__kcBoot = \(jsonString(["slack": Keychain.get("slack"), "notion": Keychain.get("notion")]));")
        // app / macOS version for "Góp ý cho Checkbit" (only sent if the person leaves the box ticked)
        var arch = "arm64"
        #if arch(x86_64)
        arch = "x86_64"
        #endif
        let osv = ProcessInfo.processInfo.operatingSystemVersion
        add("window.__appInfo = \(jsonString(["version": appVersion, "os": "macOS \(osv.majorVersion).\(osv.minorVersion).\(osv.patchVersion)", "arch": arch, "disk": true]));")
        // data.json là JSON hợp lệ thì đưa nguyên văn cho trang (JSON cũng là JS hợp lệ)
        if let d = try? Data(contentsOf: Store.dataFile), (try? JSONSerialization.jsonObject(with: d)) is [String: Any],
           let s = String(data: d, encoding: .utf8) {
            add("window.__dataBoot = \(s);")
        }
    }
    func reloadPage() { installBootScripts(web.configuration.userContentController); web.reload() }

    func saveData(_ text: String) {
        Store.ensureDirs()
        var ok = false
        if !text.isEmpty, let d = text.data(using: .utf8) { ok = (try? d.write(to: Store.dataFile, options: .atomic)) != nil }
        js("window.__dataSaved && window.__dataSaved(\(jsonString(["ok": ok])))")
    }
    func saveImage(_ name: String, _ b64: String) {
        Store.ensureDirs()
        guard let f = Store.imgURL(name), let d = Data(base64Encoded: b64), d.count < 30_000_000 else { return }
        try? d.write(to: f, options: .atomic)
    }
    func readImage(_ name: String) {
        var r: [String: Any] = ["name": name, "ok": false]
        if let f = Store.imgURL(name), let d = try? Data(contentsOf: f) {
            r = ["name": name, "ok": true, "type": Store.mime(name), "b64": d.base64EncodedString()]
        }
        js("window.__imgRead && window.__imgRead(\(jsonString(r)))")
    }
    func deleteImages(_ names: [String]) {
        for n in names { if let f = Store.imgURL(n) { try? FileManager.default.removeItem(at: f) } }
    }
    // xoá ảnh không còn việc nào dùng, sau 15 ngày (bản sao lưu hằng ngày giữ 14 ngày vẫn mở được ảnh)
    func keepImages(_ names: [String]) {
        let keep = Set(names), fm = FileManager.default, cutoff = Date().addingTimeInterval(-15 * 86400)
        let files = (try? fm.contentsOfDirectory(at: Store.imgDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for f in files where !keep.contains(f.lastPathComponent) && Store.imgURL(f.lastPathComponent) != nil {
            let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if m < cutoff { try? fm.removeItem(at: f) }
        }
    }
    func dataInfo() {
        let fm = FileManager.default
        let data = ((try? fm.attributesOfItem(atPath: Store.dataFile.path))?[.size] as? NSNumber)?.intValue ?? 0
        var imgs = 0, n = 0
        for f in (try? fm.contentsOfDirectory(at: Store.imgDir, includingPropertiesForKeys: [.fileSizeKey])) ?? [] {
            imgs += (try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0; n += 1
        }
        let home = fm.homeDirectoryForCurrentUser.path
        js("window.__dataInfo && window.__dataInfo(\(jsonString(["data": data, "imgs": imgs, "n": n, "dir": Store.dir.path.replacingOccurrences(of: home, with: "~")])))")
    }

    // Ảnh trong tin Slack (files.slack.com) cần token và không cho trang tải trực tiếp (CORS),
    // nên app tải hộ bằng token Slack trong Keychain. Chỉ gửi token tới máy chủ của Slack.
    func fetchSlackFile(id: String, url s: String) {
        let reply: ([String: Any]) -> Void = { [weak self] r in
            DispatchQueue.main.async {
                guard let self = self else { return }
                var o = r; o["id"] = id
                self.js("window.__slackFile && window.__slackFile(\(self.jsonString(o)))")
            }
        }
        let tok = Keychain.get("slack")
        guard let u = URL(string: s), u.scheme == "https", let h = u.host?.lowercased(),
              h == "slack.com" || h.hasSuffix(".slack.com") || h.hasSuffix(".slack-edge.com"), !tok.isEmpty else {
            reply(["ok": false]); return
        }
        var req = URLRequest(url: u, timeoutInterval: 30)
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            let http = resp as? HTTPURLResponse
            let type = http?.value(forHTTPHeaderField: "Content-Type") ?? ""
            guard let d = data, http?.statusCode == 200, type.hasPrefix("image/"), d.count < 20_000_000 else {
                reply(["ok": false]); return
            }
            reply(["ok": true, "type": type, "b64": d.base64EncodedString()])
        }.resume()
    }

    // MARK: messages from the page
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let d = message.body as? [String: Any], let cmd = d["cmd"] as? String else { return }
        switch cmd {
        case "ready":
            pageReady = true
            js("window.__bitFocus && window.__bitFocus(\(focusOn))")
            sendActivity()
            needsLayout = true
            js("window.__bitCorner && window.__bitCorner('\(corner)')")
            if let l = latest { js("window.__bitUpdate && window.__bitUpdate(\(jsonString(l)))") }
        case "update":
            if latest != nil { performUpdate() } else { checkUpdate(manual: true) }
        case "checkUpdate":
            checkUpdate(manual: true)
        case "hit":
            let rs = d["rects"] as? [[String: Any]] ?? []
            hitRects = rs.map { r in
                func n(_ k: String) -> CGFloat { CGFloat((r[k] as? NSNumber)?.doubleValue ?? 0) }
                return NSRect(x: n("x"), y: n("y"), width: n("w"), height: n("h"))
            }
            stageRect = hitRects.first
            if let a = pendingAnchor, stageRect != nil { pendingAnchor = nil; moveStage(to: a) }
            if needsLayout, stageRect != nil, !dragging { needsLayout = false; relayout() }
        case "drag":
            guard !boardMode else { return }
            if dragTimer == nil && !beginNativeDrag() {
                // fallback: move by the page's deltas
                dragging = true
                let dx = CGFloat((d["dx"] as? NSNumber)?.doubleValue ?? 0)
                let dy = CGFloat((d["dy"] as? NSNumber)?.doubleValue ?? 0)
                var o = panel.frame.origin
                o.x += dx; o.y -= dy
                panel.setFrameOrigin(o)
            }
        case "dragEnd":
            if dragTimer != nil { endNativeDrag(); return }
            dragging = false
            relayout()
        case "board":
            openBoard()
        case "bit":
            closeBoard()
        case "slackFile":
            fetchSlackFile(id: d["id"] as? String ?? "", url: d["url"] as? String ?? "")
        case "kcSet":
            if let k = d["key"] as? String, ["slack", "notion"].contains(k) { Keychain.set(k, d["value"] as? String ?? "") }
        case "backup":
            writeBackup(name: d["name"] as? String ?? "checkbit-backup.json", text: d["data"] as? String ?? "")
        case "dataSave":
            saveData(d["data"] as? String ?? "")
        case "imgSave":
            saveImage(d["name"] as? String ?? "", d["b64"] as? String ?? "")
        case "imgRead":
            readImage(d["name"] as? String ?? "")
        case "imgDel":
            deleteImages(d["names"] as? [String] ?? [])
        case "imgKeep":
            keepImages(d["names"] as? [String] ?? [])
        case "dataInfo":
            dataInfo()
        case "dataReveal":
            NSWorkspace.shared.activateFileViewerSelecting([Store.dataFile])
        case "reload":
            reloadPage()
        case "quickDone":
            quickDone()
        case "focus":
            setFocus((d["on"] as? Bool) ?? false)
        case "save":
            let name = d["name"] as? String ?? "checkbit-data.json"
            let text = d["data"] as? String ?? ""
            let sp = NSSavePanel()
            sp.nameFieldStringValue = name
            sp.allowedContentTypes = [.json]
            NSApp.activate(ignoringOtherApps: true)
            if sp.runModal() == .OK, let url = sp.url {
                try? text.write(to: url, atomically: true, encoding: .utf8)
            }
        default:
            break
        }
    }

    // MARK: page UI hooks (file picker, alert/confirm, external links)
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let op = NSOpenPanel()
        op.allowsMultipleSelection = parameters.allowsMultipleSelection
        op.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        completionHandler(op.runModal() == .OK ? op.urls : nil)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert(); a.messageText = "Checkbit"; a.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        a.runModal(); completionHandler()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert(); a.messageText = "Checkbit"; a.informativeText = message
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Huỷ")
        NSApp.activate(ignoringOtherApps: true)
        completionHandler(a.runModal() == .alertFirstButtonReturn)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = NSAlert(); a.messageText = "Checkbit"; a.informativeText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        a.accessoryView = field
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Huỷ")
        NSApp.activate(ignoringOtherApps: true)
        completionHandler(a.runModal() == .alertFirstButtonReturn ? field.stringValue : nil)
    }

    // links with target=_blank → default browser
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, ["http", "https", "mailto"].contains(url.scheme ?? ""),
           navigationAction.navigationType == .linkActivated {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

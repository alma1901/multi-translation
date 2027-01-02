// Multi_Tran for Mac — 드래그한 글을 ⌘C 두 번·단축키·오른쪽 클릭 'Multi_Tran 번역'으로 마우스 옆 작은 창에 번역해 보여 준다.
// 번역·음성은 무료 공개 서비스(Google 번역 공개 주소)를 쓰며, 유료 API나 Claude는 전혀 쓰지 않는다.
import Cocoa
import WebKit
import Carbon
import ServiceManagement
import ApplicationServices
import UserNotifications
import Speech
import AVFoundation
import Network

// 구글 계정 연결: 로그인은 기본 브라우저에서 하고, 끝나면 이 컴퓨터 안의 임시 주소(127.0.0.1)로 답을 받는다.
// 바깥에서는 들어올 수 없고, 답을 받거나 5분이 지나면 닫는다. 답이 맞는지는 화면(state)이 확인한다.
final class GoogleBack {
    private var li: NWListener?, n = 0
    private let run: (String, Bool) -> Void
    init(_ run: @escaping (String, Bool) -> Void) { self.run = run }
    func stop() { n += 1; li?.cancel(); li = nil }
    func start(_ url: String, ok: String, no: String) {
        stop(); let me = n
        guard url.hasPrefix("https://accounts.google.com/"), url.contains("redirect_uri=__R__") else { return }
        let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        guard let l = try? NWListener(using: p) else { run("window.gaFail && gaFail('net')", false); return }
        li = l
        l.stateUpdateHandler = { [weak self, weak l] st in
            guard let s = self, s.n == me else { return }
            if case .failed = st { s.stop(); s.run("window.gaFail && gaFail('net')", false) }
            guard case .ready = st, let port = l?.port?.rawValue else { return }
            let r = "http://127.0.0.1:\(port)"
            if let u = URL(string: url.replacingOccurrences(of: "__R__", with: "http%3A%2F%2F127.0.0.1%3A\(port)")) { NSWorkspace.shared.open(u) }
            l?.newConnectionHandler = { [weak s] c in s?.take(c, me, r, ok, no) }
        }
        l.newConnectionHandler = { $0.cancel() }
        l.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in guard let s = self, s.n == me else { return }; s.stop(); s.run("window.gaFail && gaFail('cancel')", false) }
    }
    private func take(_ c: NWConnection, _ me: Int, _ red: String, _ ok: String, _ no: String) {
        c.start(queue: .main)
        var buf = Data()
        func more() {
            c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] d, _, end, err in
                if let d = d { buf.append(d) }
                let t = String(decoding: buf, as: UTF8.self)
                guard t.contains("\r\n\r\n") else { if end || err != nil || buf.count > 65536 { c.cancel() } else { more() }; return }
                let w = t.prefix { $0 != "\r\n" }.split(separator: " "), path = w.count > 1 && w[0] == "GET" ? String(w[1]) : ""
                let q = path.hasPrefix("/?") ? String(path.dropFirst(2)) : "", hit = q.contains("state=") && (q.contains("code=") || q.contains("error="))
                let msg = (q.contains("error=") ? no : ok).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                let body = hit ? "<!doctype html><meta charset=utf-8><meta name=viewport content=\"width=device-width\"><title>Multi_Tran</title><body style=\"font:18px/1.6 system-ui;text-align:center;padding:15vh 24px\"><h1>Multi_Tran</h1><p>\(msg)</p>" : ""
                let head = "HTTP/1.1 \(hit ? "200 OK" : "404 Not Found")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nReferrer-Policy: no-referrer\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
                c.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in c.cancel() })
                guard hit, let s = self, s.n == me, let a = try? JSONSerialization.data(withJSONObject: [q, red]), let js = String(data: a, encoding: .utf8) else { return }
                s.run("window.gaBack && gaBack(...\(js))", true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if s.n == me { s.stop() } }
            }
        }
        more()
    }
}

let D = UserDefaults.standard
D.register(defaults: [
    "doubleCopy": true,          // ⌘C 두 번
    "doubleInterval": 0.5,       // 두 번 누르는 간격(초)
    "hotkeyOn": true,            // 사용자 지정 단축키
    "hotKeyCode": kVK_ANSI_T,    // 기본: ⌃⌥T
    "hotKeyMods": controlKey | optionKey,
    "hotkey2On": true,           // 바로 학습 단축키
    "hotKey2Code": kVK_ANSI_S,   // 기본: ⌃⌥S
    "hotKey2Mods": controlKey | optionKey,
    "popupPrefs": "",
    "selButton": true,           // 글을 선택하면 작은 '번역' 단추
])

// MARK: - 학습에서 말할 때 기기의 음성 인식 (소리는 이 Mac 밖으로 나가지 않는다: 기기 안에서만 인식)
final class Ear {
    private let js: (String) -> Void
    private var id = "", rec: SFSpeechRecognizer?, req: SFSpeechAudioBufferRecognitionRequest?, task: SFSpeechRecognitionTask?
    private let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    init(_ f: @escaping (String) -> Void) { js = f }
    private func q(_ t: String) -> String { String(data: try! JSONSerialization.data(withJSONObject: [t]), encoding: .utf8)! + "[0]" }
    private func fail(_ i: String, _ stay: Bool) { js("window.earFail && earFail(\(q(i)), '', \(stay))") }
    func take(_ v: String, id i: String, loc: String, b64: String) {
        switch v {
        case "start": start(i, loc)
        case "pcm": guard i == id, let r = req, let d = Data(base64Encoded: b64) else { return }; push(d, r)
        case "end": if i == id { req?.endAudio() }
        default: if i == id { stop() }
        }
    }
    private func stop() { task?.cancel(); task = nil; req = nil; id = "" }
    private func start(_ i: String, _ loc: String) {
        stop()
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: break
        case .notDetermined: SFSpeechRecognizer.requestAuthorization { _ in }; fail(i, false); return   // 허락은 사용자가 고른다. 이번에는 지금까지처럼 AI가 듣는다
        default: fail(i, true); return
        }
        // 고른 지역의 영어가 기기에 없으면 기기에 있는 영어로 듣는다
        let R = ([loc] + (loc.hasPrefix("en") ? ["en-US", "en-GB", "en-AU"] : [])).lazy.compactMap { SFSpeechRecognizer(locale: Locale(identifier: $0)) }
        guard let r = R.first(where: { $0.supportsOnDeviceRecognition && $0.isAvailable }) else { fail(i, true); return }
        let b = SFSpeechAudioBufferRecognitionRequest(); b.requiresOnDeviceRecognition = true; b.shouldReportPartialResults = true; b.taskHint = .dictation
        id = i; rec = r; req = b
        task = r.recognitionTask(with: b) { [weak self] res, err in DispatchQueue.main.async {
            guard let s = self, s.id == i else { return }
            if let t = res { s.js("window.earText && earText(\(s.q(i)), \(s.q(t.bestTranscription.formattedString)), \(t.isFinal))"); if t.isFinal { s.stop() } } else if err != nil { s.fail(i, false); s.stop() }
        } }
    }
    private func push(_ d: Data, _ r: SFSpeechAudioBufferRecognitionRequest) {
        let n = d.count / 2; guard n > 0, let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n)) else { return }
        b.frameLength = AVAudioFrameCount(n); let o = b.floatChannelData![0]
        d.withUnsafeBytes { p in let x = p.bindMemory(to: Int16.self); for k in 0..<n { o[k] = Float(Int16(littleEndian: x[k])) / 32768 } }
        r.append(b)
    }
}

// MARK: - 화면 언어 (전체 화면에서 고른 언어를 따른다. 처음에는 영어. 문구 표: Strings.swift)
func curUI() -> String { let u = D.string(forKey: "uiLang") ?? ""; return UI_LANGS.contains(u) ? u : "en" }
func T(_ k: String, _ a: String...) -> String {
    guard let v = STR[k] else { return k }
    let i = UI_LANGS.firstIndex(of: curUI()) ?? 0
    var s = i < v.count && !v[i].isEmpty ? v[i] : v[0]
    for (n, x) in a.enumerated() { s = s.replacingOccurrences(of: "{\(n)}", with: x) }
    return s
}

// MARK: - 진단 기록 (글 내용은 남기지 않고 형식·시간만)
let LOG_URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Multi_Tran.log")
func mtLog(_ s: String) {
    let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm:ss.SSS"
    let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
    let line = "\(f.string(from: Date())) [\(app)] \(s)\n"
    if let h = try? FileHandle(forWritingTo: LOG_URL) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!)
        if h.offsetInFile > 400_000 { h.truncateFile(atOffset: 0) }
        try? h.close()
    } else { try? line.write(to: LOG_URL, atomically: true, encoding: .utf8) }
}
// 클립보드에서 글을 꺼낸다: 일반 글 → RTF → HTML 순서
func readText(_ pb: NSPasteboard = .general) -> String? {
    if let s = pb.string(forType: .string), !s.isEmpty { return s }
    if let s = pb.string(forType: NSPasteboard.PasteboardType("public.utf16-external-plain-text")), !s.isEmpty { return s }
    for (t, k) in [(NSPasteboard.PasteboardType.rtf, NSAttributedString.DocumentType.rtf), (.html, .html)] {
        if let d = pb.data(forType: t), let a = try? NSAttributedString(data: d, options: [.documentType: k], documentAttributes: nil), !a.string.isEmpty { return a.string }
    }
    return nil
}

// MARK: - 단축키 표시
func keyName(_ code: Int) -> String {
    let fixed: [Int: String] = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋", kVK_Delete: "⌫",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"]
    if let f = fixed[code] { return f }
    guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
          let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return "#\(code)" }
    let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
    var dead: UInt32 = 0, len = 0, chars = [UniChar](repeating: 0, count: 4)
    let st = data.withUnsafeBytes { raw -> OSStatus in
        UCKeyTranslate(raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                       UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
    }
    return st == noErr && len > 0 ? String(utf16CodeUnits: chars, count: len).uppercased() : "#\(code)"
}
func comboName(_ code: Int, _ mods: Int) -> String {
    var s = ""
    if mods & controlKey != 0 { s += "⌃" }
    if mods & optionKey != 0 { s += "⌥" }
    if mods & shiftKey != 0 { s += "⇧" }
    if mods & cmdKey != 0 { s += "⌘" }
    return s + keyName(code)
}
func carbonMods(_ f: NSEvent.ModifierFlags) -> Int {
    var m = 0
    if f.contains(.control) { m |= controlKey }
    if f.contains(.option) { m |= optionKey }
    if f.contains(.shift) { m |= shiftKey }
    if f.contains(.command) { m |= cmdKey }
    return m
}

// MARK: - 전역 단축키 (Carbon: 권한 없이 등록된다)
final class HotKey {
    static var refs: [UInt32: EventHotKeyRef] = [:]
    static var handlerInstalled = false
    static var actions: [UInt32: () -> Void] = [:]   // 1 = 번역, 2 = 바로 학습
    static func register(_ n: UInt32, code: Int, mods: Int) {
        unregister(n)
        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, ev, _ in
                var k = EventHotKeyID()
                GetEventParameter(ev, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &k)
                let n = k.id
                DispatchQueue.main.async { HotKey.actions[n]?() }; return noErr
            }, 1, &spec, nil, nil)
            handlerInstalled = true
        }
        let id = EventHotKeyID(signature: OSType(0x4D545452), id: n) // 'MTTR'
        var ref: EventHotKeyRef?
        let e = RegisterEventHotKey(UInt32(code), UInt32(mods), id, GetApplicationEventTarget(), 0, &ref)
        if e == noErr, let r = ref { refs[n] = r } else { mtLog("단축키 \(n) 등록 실패: \(e)") }
    }
    static func unregister(_ n: UInt32) { if let r = refs.removeValue(forKey: n) { UnregisterEventHotKey(r) } }
    static func unregisterAll() { for n in Array(refs.keys) { unregister(n) } }
}

// MARK: - 글을 고르면 잠깐 뜨는 작은 '번역' 단추
final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class SelButton: NSObject {
    let panel: Panel
    var action: (() -> Void)?
    var hideWork: DispatchWorkItem?
    let btn = NSButton(title: "", target: nil, action: nil)
    // 화면 언어에 맞춰 글자와 폭을 바꾼다
    func relocalize() {
        btn.title = T("n_btn"); btn.toolTip = T("n_btnTip"); btn.sizeToFit()
        let w = max(66, ceil(btn.frame.width) + 6)
        btn.frame = NSRect(x: 0, y: 0, width: w, height: 28); panel.setContentSize(NSSize(width: w, height: 28))
    }
    override init() {
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 66, height: 28), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        let b = btn
        b.bezelStyle = .rounded; b.controlSize = .regular
        b.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: nil); b.imagePosition = .imageLeading
        b.frame = NSRect(x: 0, y: 0, width: 66, height: 28)
        b.target = self; b.action = #selector(clicked)
        panel.contentView = b
        relocalize()
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false; panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
    }
    // 마우스 바로 위쪽에 2.5초 동안 보여 준다 (창을 가리지 않게 작게)
    func show(at p: NSPoint, _ act: @escaping () -> Void) {
        action = act
        let scr = NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main!
        var o = NSPoint(x: p.x + 8, y: p.y + 10)
        o.x = min(o.x, scr.visibleFrame.maxX - 70); o.y = min(o.y, scr.visibleFrame.maxY - 30)
        panel.setFrameOrigin(o)
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: w)
    }
    func hide() { hideWork?.cancel(); if panel.isVisible { panel.orderOut(nil) } }
    @objc func clicked() { hide(); action?() }
}

// 번역 창 화면: 머리줄을 끌면 창이 옮겨지고, 오른쪽 아래 손잡이를 끌면 크기가 바뀐다
final class DragWebView: WKWebView {
    var head = CGRect.zero, grip = CGRect.zero, ctls: [CGRect] = []
    var onGrip: ((NSEvent) -> Void)?
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }   // 다른 앱이 앞에 있어도 첫 클릭부터 바로
    func webPoint(_ e: NSEvent) -> CGPoint {
        let p = convert(e.locationInWindow, from: nil)
        return isFlipped ? p : CGPoint(x: p.x, y: bounds.height - p.y)
    }
    // 누른 자리가 크기 손잡이인지, 창을 옮기는 맨 위 줄인지, 보통 화면인지
    func kind(at p: CGPoint) -> String {
        if grip.insetBy(dx: -3, dy: -3).contains(p) { return "grip" }
        if head.contains(p), !ctls.contains(where: { $0.contains(p) }) { return "move" }
        return "web"
    }
    override func mouseDown(with e: NSEvent) {
        switch kind(at: webPoint(e)) {
        case "grip" where e.clickCount == 1: onGrip?(e)
        case "move": window?.performDrag(with: e)
        default: super.mouseDown(with: e)
        }
    }
}

final class Popup: NSObject, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    let panel: Panel
    let web: DragWebView
    var ready = false, pinned = false, pending: String?
    var outsideMonitor: Any?
    var onFull: ((String) -> Void)?
    var onCopy: ((String) -> Void)?
    var onDue: (([String: Any]) -> Void)?
    // 복습할 것이 몇 개인지 다시 세어 달라고 한다(답은 'due' 메시지로 온다)
    func due() { if ready { web.evaluateJavaScript("MT.due && MT.due()") } }
    static let defaultWidth: CGFloat = 420
    let minSize = NSSize(width: 300, height: 150)
    // 사용자가 끌어서 정한 크기(없으면 내용에 맞춰 높이가 저절로 바뀜)
    var userSize: NSSize? {
        get { let w = D.double(forKey: "popupW"), h = D.double(forKey: "popupH"); return w > 0 && h > 0 ? NSSize(width: w, height: h) : nil }
        set { D.set(newValue?.width ?? 0, forKey: "popupW"); D.set(newValue?.height ?? 0, forKey: "popupH") }
    }

    override init() {
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: Popup.defaultWidth, height: 200),
                      styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        let cfg = WKWebViewConfiguration()
        cfg.mediaTypesRequiringUserActionForPlayback = []
        let prefs = D.string(forKey: "popupPrefs") ?? ""
        let theme = D.string(forKey: "popupTheme") ?? "auto"
        let ui = D.string(forKey: "uiLang").map { UI_LANGS.contains($0) ? "window.MT_UI = '\($0)';" : "" } ?? ""
        let js = "window.MT_PREFS = " + (prefs.isEmpty ? "null" : prefs) + "; window.MT_THEME = '\(theme)'; " + ui
        cfg.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = DragWebView(frame: NSRect(x: 0, y: 0, width: Popup.defaultWidth, height: 200), configuration: cfg)
        super.init()
        cfg.userContentController.add(self, name: "mt")
        web.setValue(false, forKey: "drawsBackground")
        web.autoresizingMask = [.width, .height]
        web.onGrip = { [weak self] e in self?.trackResize(e) }
        panel.contentView = web
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false               // 그림자는 화면(HTML)이 그린다
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.minSize = minSize
        panel.delegate = self
        if let url = Bundle.main.url(forResource: "popup", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    func show(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        place(size: userSize ?? NSSize(width: Popup.defaultWidth, height: panel.frame.height))
        panel.orderFrontRegardless()
        panel.makeKey()
        if ready { call(t) } else { pending = t }
        if outsideMonitor == nil {
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let s = self, !s.pinned else { return }
                if !s.panel.frame.contains(NSEvent.mouseLocation) { s.hide() }
            }
        }
    }
    func call(_ t: String) {
        let data = try! JSONSerialization.data(withJSONObject: [t])
        let arg = String(data: data, encoding: .utf8)!
        web.evaluateJavaScript("MT.setSized(\(userSize != nil)); MT.show(\(arg)[0], \(pinned))")
    }
    // 창을 열기 전에 미리: 선택한 글 번역 시작 / 번역 서버 연결 열기
    func pre(_ t: String) {
        guard ready, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let d = try? JSONSerialization.data(withJSONObject: [t]), let a = String(data: d, encoding: .utf8) else { return }
        web.evaluateJavaScript("MT.pre && MT.pre(\(a)[0])")
    }
    func warm() { if ready { web.evaluateJavaScript("MT.warm && MT.warm()") } }
    func hide() {
        web.evaluateJavaScript("MT.stop && MT.stop()")
        panel.orderOut(nil)
        if let m = outsideMonitor { NSEvent.removeMonitor(m); outsideMonitor = nil }
    }
    func setTheme(_ t: String) { D.set(t, forKey: "popupTheme"); web.evaluateJavaScript("MT.setTheme('\(t)')") }
    var onUI: ((String) -> Void)?
    func setUI(_ l: String) { if ready { web.evaluateJavaScript("MT.setUI && MT.setUI('\(l)')") } }
    func resetSize() {
        userSize = nil
        web.evaluateJavaScript("MT.setSized(false); fit()")
        let f = panel.frame
        panel.setFrame(NSRect(x: f.minX, y: f.maxY - f.height, width: Popup.defaultWidth, height: f.height), display: true)
    }
    // 마우스 오른쪽 아래에 두되 화면 밖으로 나가지 않게
    func place(size: NSSize) {
        let m = NSEvent.mouseLocation
        let scr = NSScreen.screens.first { $0.frame.contains(m) } ?? NSScreen.main!
        let v = scr.visibleFrame
        let w = min(size.width, v.width), h = min(size.height, v.height)
        var x = m.x + 14, y = m.y - 14 - h
        if x + w > v.maxX { x = max(v.minX, m.x - 14 - w) }
        if y < v.minY { y = min(v.maxY - h, m.y + 14) }
        panel.setFrame(NSRect(x: x, y: max(v.minY, y), width: w, height: h), display: true)
    }
    // 내용에 맞춰 높이 조절(사용자가 크기를 정했으면 그대로 둔다)
    func resize(_ h: CGFloat) {
        guard userSize == nil else { return }
        let f = panel.frame
        let scr = panel.screen ?? NSScreen.main!
        let hh = min(h, scr.visibleFrame.height - 20)
        var y = f.maxY - hh // 위쪽 모서리를 그대로 둔다
        if y < scr.visibleFrame.minY { y = scr.visibleFrame.minY }
        panel.setFrame(NSRect(x: f.minX, y: y, width: f.width, height: hh), display: true)
    }
    // 오른쪽 아래 손잡이를 끄는 동안 창 크기를 바꾼다(왼쪽 위 모서리는 고정)
    func trackResize(_ e: NSEvent) {
        let start = NSEvent.mouseLocation, f0 = panel.frame
        let v = (panel.screen ?? NSScreen.main!).visibleFrame
        web.evaluateJavaScript("MT.setSized(true)")
        while let ev = panel.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let m = NSEvent.mouseLocation
            let w = min(max(minSize.width, f0.width + (m.x - start.x)), v.maxX - f0.minX)
            let h = min(max(minSize.height, f0.height - (m.y - start.y)), f0.maxY - v.minY)
            panel.setFrame(NSRect(x: f0.minX, y: f0.maxY - h, width: w, height: h), display: true)
            if ev.type == .leftMouseUp { break }
        }
        userSize = panel.frame.size
    }
    // 창 가장자리를 끌어 크기를 바꾼 경우에도 기억한다
    func windowDidEndLiveResize(_ n: Notification) {
        userSize = panel.frame.size
        web.evaluateJavaScript("MT.setSized(true)")
    }
    func rects(_ any: Any?) -> [CGRect] {
        ((any as? [[Double]]) ?? []).compactMap { $0.count == 4 ? CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) : nil }
    }

    func userContentController(_ c: WKUserContentController, didReceive msg: WKScriptMessage) {
        guard let m = msg.body as? [String: Any], let t = m["t"] as? String else { return }
        switch t {
        case "ready": ready = true
            // 화면 언어: 앱에 저장된 값이 있으면 그것을 따르게 하고, 없으면(처음) 전체 화면이 저장해 둔 값을 이어받는다
            if let u = m["ui"] as? String { if let sv = D.string(forKey: "uiLang") { if sv != u { setUI(sv) } } else { onUI?(u) } }
            if let p = pending { pending = nil; call(p) }
        case "height": if let h = m["v"] as? Double { resize(CGFloat(h)) }
        case "regions":
            web.head = rects([m["head"] ?? []]).first ?? .zero
            web.grip = rects([m["grip"] ?? []]).first ?? .zero
            web.ctls = rects(m["ctl"])
        case "close": hide()
        case "pin": pinned = (m["v"] as? Bool) ?? false
        case "theme": if let v = m["v"] as? String { D.set(v, forKey: "popupTheme") }
        case "resetSize": resetSize()
        case "prefs": if let v = m["v"] as? String { D.set(v, forKey: "popupPrefs") }
        case "copy": if let v = m["v"] as? String { onCopy?(v) }
        case "full": if let v = m["v"] as? String { hide(); onFull?(v) }
        case "due": onDue?(m)
        case "url": if let v = m["v"] as? String, let u = URL(string: v), u.scheme == "https" { NSWorkspace.shared.open(u) } // 다른 번역기 비교 링크 → 기본 브라우저
        default: break
        }
    }
}

// MARK: - 전체 Multi_Tran 창 (문법·어원까지)
final class MainWindow: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    var win: NSWindow?
    var onUI: ((String) -> Void)?
    var onCopy: ((String) -> Void)?, onDueNow: (() -> Void)?
    // 하루 알림 시각을 고르면 알림 허락을 묻는다(처음 한 번 macOS가 묻는다)
    func askNotify() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            if !ok { DispatchQueue.main.async { self.web?.evaluateJavaScript("window.remDenied && window.remDenied()") } }
        }
    }
    // 전체 화면에서 화면 언어를 바꾸면 앱(메뉴·작은 번역 창)도 따라 바꾼다
    func userContentController(_ c: WKUserContentController, didReceive msg: WKScriptMessage) {
        guard let m = msg.body as? [String: Any], let v = m["v"] as? String else { return }
        switch m["t"] as? String {
        case "ui": onUI?(v)
        case "copy": onCopy?(v)
        case "dueNow": onDueNow?()
        case "oauth": back.start(v, ok: (m["ok"] as? String) ?? "", no: (m["no"] as? String) ?? "")
        case "oauthStop": back.stop()
        case "oa": // ChatGPT API: 본인 키로 OpenAI에만 직접 묻는다(키는 적어 두지 않는다)
            let id = (m["id"] as? String) ?? "", key = (m["k"] as? String) ?? ""
            var rq = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!, timeoutInterval: 120)
            rq.httpMethod = "POST"; rq.httpBody = Data(v.utf8); rq.setValue("Bearer " + key, forHTTPHeaderField: "Authorization"); rq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            URLSession.shared.dataTask(with: rq) { [weak self] d, r, _ in
                guard let a = try? JSONSerialization.data(withJSONObject: [id, (r as? HTTPURLResponse)?.statusCode ?? 0, String(decoding: d ?? Data(), as: UTF8.self)] as [Any]), let j = String(data: a, encoding: .utf8) else { return }
                DispatchQueue.main.async { self?.web?.evaluateJavaScript("window.oaGot && oaGot(...\(j))") }
            }.resume()
        case "remAsk": askNotify()
        case "ear": ear.take(v, id: (m["id"] as? String) ?? "", loc: (m["loc"] as? String) ?? "", b64: (m["b"] as? String) ?? "")
        #if PLAN
        case "cl": let id = (m["id"] as? String) ?? "", w = (m["w"] as? String) ?? "p", md = (m["m"] as? String) ?? "", sc = (m["s"] as? String) ?? ""
            let back: (String) -> Void = { [weak self] r in
            guard let a = try? JSONSerialization.data(withJSONObject: [id, r]), let j = String(data: a, encoding: .utf8) else { return }
            DispatchQueue.main.async { self?.web?.evaluateJavaScript("window.clGot && clGot(...\(j))") } }
            if w == "x" || w == "a" { plan.other(w, v, model: md, schema: sc, done: back) } else { plan.ask(v, model: md, schema: sc, done: back) }
        #endif
        case "save": save(name: (m["name"] as? String) ?? "Multi_Tran_backup.json", text: v)
        default: break
        }
    }
    // 학습 기록 백업: 저장할 곳은 사용자가 고른다
    func save(name: String, text: String) {
        guard let win = win else { return }
        let p = NSSavePanel(); p.nameFieldStringValue = (name as NSString).lastPathComponent; p.canCreateDirectories = true
        p.beginSheetModal(for: win) { r in
            guard r == .OK, let u = p.url else { return }
            do { try text.write(to: u, atomically: true, encoding: .utf8) } catch { NSAlert(error: error).runModal() }
        }
    }
    // 백업 불러오기: <input type="file">이 여는 파일 고르기 창
    func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let o = NSOpenPanel(); o.canChooseFiles = true; o.canChooseDirectories = false; o.allowsMultipleSelection = false
        guard let win = win else { completionHandler(nil); return }
        o.beginSheetModal(for: win) { r in completionHandler(r == .OK ? o.urls : nil) }
    }
    func setUI(_ l: String) { if loaded { web?.evaluateJavaScript("typeof setUI === 'function' && UI !== '\(l)' && setUI('\(l)')") } }
    var web: WKWebView?
    var loaded = false, pending: String?, study = false, lesson = false
    lazy var back = GoogleBack { [weak self] js, done in
        self?.web?.evaluateJavaScript(js)
        if done { NSApp.activate(ignoringOtherApps: true); self?.win?.makeKeyAndOrderFront(nil) }
    }
    #if PLAN
    let plan = Plan()
    #endif
    lazy var ear = Ear { [weak self] js in self?.web?.evaluateJavaScript(js) }
    // 창을 띄우지 않고 화면만 미리 만들어 둔다: '열기'를 누르면 기다림 없이 나온다
    func prepare() {
        if win == nil {
            let cfg = WKWebViewConfiguration()
            cfg.mediaTypesRequiringUserActionForPlayback = []
            if let u = D.string(forKey: "uiLang"), UI_LANGS.contains(u) {
                cfg.userContentController.addUserScript(WKUserScript(source: "window.MT_UI = '\(u)';", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            }
            cfg.userContentController.addUserScript(WKUserScript(source: "window.MT_EAR = true; window.MT_GA = true; window.MT_OA = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            #if PLAN
            cfg.userContentController.addUserScript(WKUserScript(source: "window.MT_CLP = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            #endif
            cfg.userContentController.add(self, name: "mt")
            let w = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 820), configuration: cfg)
            w.navigationDelegate = self; w.uiDelegate = self
            let win = NSWindow(contentRect: w.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            win.title = "Multi_Tran"; win.contentView = w; win.isReleasedWhenClosed = false
            win.setFrameAutosaveName("MultiTranMain"); win.center()
            self.win = win; self.web = w
            if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") {
                w.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
            }
        }
    }
    func openStudy() { study = true; open(text: nil); goStudy() }
    func openLesson() { study = true; lesson = true; open(text: nil); goStudy() }   // 오늘의 수업을 바로 시작한다
    func goStudy() { if loaded && study { study = false; web?.evaluateJavaScript(lesson ? "window.openLesson && openLesson()" : "window.openStudy && openStudy('today')"); lesson = false } }
    func open(text: String?) {
        prepare()
        NSApp.activate(ignoringOtherApps: true)
        win?.makeKeyAndOrderFront(nil)
        if let t = text, !t.isEmpty { if loaded { fill(t) } else { pending = t } }
    }
    func fill(_ t: String) {
        let arg = String(data: try! JSONSerialization.data(withJSONObject: [t]), encoding: .utf8)!
        web?.evaluateJavaScript("(function(t){var s=document.getElementById('setup'); if(s) s.hidden=true; var e=document.getElementById('src'); e.value=t; e.dispatchEvent(new Event('input')); run(); window.scrollTo(0,0);})(\(arg)[0])")
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { loaded = true; if let p = pending { pending = nil; fill(p) }; goStudy() }
    // 바깥 링크는 기본 브라우저로
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let u = a.request.url, u.scheme == "http" || u.scheme == "https", a.navigationType == .linkActivated { NSWorkspace.shared.open(u); decisionHandler(.cancel); return }
        decisionHandler(.allow)
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { NSWorkspace.shared.open(u) }; return nil
    }
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert(); a.messageText = m; a.runModal(); completionHandler()
    }
    // 앱 안의 화면(🎤 음성 입력)이 마이크를 쓰도록 허용한다. macOS 자체 권한 창은 처음 한 번 따로 뜬다.
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(type == .microphone ? .grant : .prompt)
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert(); a.messageText = m; a.addButton(withTitle: T("n_ok")); a.addButton(withTitle: T("n_cancel")); completionHandler(a.runModal() == .alertFirstButtonReturn)
    }
}

// MARK: - 설정 창
final class KeyRecorder: NSButton {
    var key = "hotKey" { didSet { code = D.integer(forKey: key + "Code"); mods = D.integer(forKey: key + "Mods") } }   // 바로 학습은 "hotKey2"
    var code = D.integer(forKey: "hotKeyCode"), mods = D.integer(forKey: "hotKeyMods")
    var monitor: Any?
    static weak var now: KeyRecorder?
    var onChange: (() -> Void)?
    func refresh() { title = comboName(code, mods) }
    func start() {
        if monitor != nil { return }
        KeyRecorder.now?.stop(); KeyRecorder.now = self   // 한 번에 하나만 받는다
        title = T("n_rec")
        HotKey.unregisterAll()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let s = self else { return e }
            let m = carbonMods(e.modifierFlags.intersection(.deviceIndependentFlagsMask))
            if Int(e.keyCode) == kVK_Escape && m == 0 { s.stop(); return nil }
            if m == 0 || m == shiftKey { NSSound.beep(); return nil } // ⌃·⌥·⌘ 중 하나는 꼭 들어가야 한다
            let o = s.key == "hotKey" ? "hotKey2" : "hotKey"   // 두 단축키가 같아지지 않게 한다
            if Int(e.keyCode) == D.integer(forKey: o + "Code") && m == D.integer(forKey: o + "Mods") { NSSound.beep(); return nil }
            s.code = Int(e.keyCode); s.mods = m
            D.set(s.code, forKey: s.key + "Code"); D.set(s.mods, forKey: s.key + "Mods")
            s.stop(); return nil
        }
    }
    func stop() { if let m = monitor { NSEvent.removeMonitor(m); monitor = nil; if KeyRecorder.now === self { KeyRecorder.now = nil } }; refresh(); onChange?() }
}

final class Settings: NSObject {
    var win: NSWindow?
    var onChange: (() -> Void)?
    var onTheme: ((String) -> Void)?
    var onResetSize: (() -> Void)?
    let axLabel = NSTextField(labelWithString: "")
    let selBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let themeMenu = NSPopUpButton()
    static let THEMES = [("auto", "n_th_auto"), ("light", "n_th_light"), ("dark", "n_th_dark")]
    // 화면 언어가 바뀌면 다음에 열 때 새 언어로 다시 만든다(열려 있으면 바로)
    func relocalize() { let open = win?.isVisible ?? false; win?.close(); win = nil; themeMenu.removeAllItems(); if open { self.open() } }
    func open() {
        if win == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        win?.makeKeyAndOrderFront(nil)
    }
    // 메뉴 막대나 번역 창에서 바꾼 값을 설정 창에도 맞춘다
    func refresh() {
        updateAX()
        selBox.state = D.bool(forKey: "selButton") ? .on : .off
        let t = D.string(forKey: "popupTheme") ?? "auto"
        if let i = Settings.THEMES.firstIndex(where: { $0.0 == t }) { themeMenu.selectItem(at: i) }
    }
    func updateAX() {
        let ok = AXIsProcessTrusted()
        axLabel.stringValue = T(ok ? "m_axOk" : "m_axNo")
        axLabel.textColor = ok ? .secondaryLabelColor : .systemOrange
    }
    func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 480), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = T("n_setTitle"); w.isReleasedWhenClosed = false
        selBox.title = T("n_selBox")
        let st = NSStackView(); st.orientation = .vertical; st.alignment = .leading; st.spacing = 12
        st.edgeInsets = NSEdgeInsets(top: 20, left: 22, bottom: 20, right: 22)

        func head(_ s: String) -> NSTextField { let t = NSTextField(labelWithString: s); t.font = .boldSystemFont(ofSize: 13); return t }
        func note(_ s: String) -> NSTextField { let t = NSTextField(wrappingLabelWithString: s); t.textColor = .secondaryLabelColor; t.font = .systemFont(ofSize: 11.5); t.preferredMaxLayoutWidth = 490; return t }
        func row(_ v: [NSView]) -> NSStackView { let r = NSStackView(views: v); r.orientation = .horizontal; r.spacing = 8; return r }

        // 1) ⌘C 두 번
        st.addArrangedSubview(head(T("n_hQuick")))
        let dc = NSButton(checkboxWithTitle: T("m_dc"), target: self, action: #selector(toggleDouble(_:)))
        dc.state = D.bool(forKey: "doubleCopy") ? .on : .off
        let iv = NSPopUpButton()
        for (t, v) in [(T("n_sec", "0.3"), 0.3), (T("n_sec", "0.4"), 0.4), (T("n_secDef", "0.5"), 0.5), (T("n_sec", "0.6"), 0.6), (T("n_sec", "0.8"), 0.8), (T("n_sec", "1"), 1.0)] {
            iv.addItem(withTitle: t); iv.lastItem?.representedObject = v
            if abs(v - D.double(forKey: "doubleInterval")) < 0.01 { iv.select(iv.lastItem) }
        }
        iv.target = self; iv.action = #selector(setInterval(_:))
        st.addArrangedSubview(row([dc, NSTextField(labelWithString: T("n_gap")), iv]))
        selBox.target = self; selBox.action = #selector(toggleSel(_:))
        st.addArrangedSubview(selBox)

        // 2) 사용자 지정 단축키
        let hk = NSButton(checkboxWithTitle: T("n_hk"), target: self, action: #selector(toggleHot(_:)))
        hk.state = D.bool(forKey: "hotkeyOn") ? .on : .off
        let rec = KeyRecorder(title: "", target: nil, action: nil); rec.bezelStyle = .rounded; rec.refresh()
        rec.target = self; rec.action = #selector(record(_:)); rec.onChange = { [weak self] in self?.onChange?() }
        st.addArrangedSubview(row([hk, rec, NSTextField(labelWithString: T("m_hkClick"))]))
        st.addArrangedSubview(note(T("m_hkNote")))
        let hk2 = NSButton(checkboxWithTitle: T("n_hk2"), target: self, action: #selector(toggleHot2(_:)))
        hk2.state = D.bool(forKey: "hotkey2On") ? .on : .off
        let rec2 = KeyRecorder(title: "", target: nil, action: nil); rec2.key = "hotKey2"; rec2.bezelStyle = .rounded; rec2.refresh()
        rec2.target = self; rec2.action = #selector(record(_:)); rec2.onChange = { [weak self] in self?.onChange?() }
        st.addArrangedSubview(row([hk2, rec2, NSTextField(labelWithString: T("m_hkClick"))]))
        st.addArrangedSubview(note(T("n_hk2Note")))
        st.addArrangedSubview(axLabel)
        st.addArrangedSubview(row([NSButton(title: T("m_openAX"), target: self, action: #selector(openAX)),
                                   NSButton(title: T("m_recheck"), target: self, action: #selector(recheck))]))

        st.addArrangedSubview(note(T("m_btnNote")))

        // 3) 번역 창 모양
        st.addArrangedSubview(head(T("n_hWin")))
        for (_, n) in Settings.THEMES { themeMenu.addItem(withTitle: T(n)) }
        themeMenu.target = self; themeMenu.action = #selector(setTheme(_:))
        st.addArrangedSubview(row([NSTextField(labelWithString: T("n_winColor")), themeMenu,
                                   NSButton(title: T("n_resetSize"), target: self, action: #selector(resetSize))]))
        st.addArrangedSubview(note(T("m_winNote")))

        // 4) 오른쪽 클릭
        st.addArrangedSubview(head(T("n_hRight")))
        st.addArrangedSubview(note(T("m_rightNote")))
        st.addArrangedSubview(row([NSButton(title: T("m_openSvc"), target: self, action: #selector(openServices))]))

        // 5) 언어
        st.addArrangedSubview(head(T("n_hLang")))
        st.addArrangedSubview(note(T("m_langNote")))

        // 6) 로그인 시 실행
        let li = NSButton(checkboxWithTitle: T("m_login"), target: self, action: #selector(toggleLogin(_:)))
        li.state = SMAppService.mainApp.status == .enabled ? .on : .off
        st.addArrangedSubview(li)

        w.contentView = st
        w.center(); win = w
    }
    @objc func toggleDouble(_ b: NSButton) { D.set(b.state == .on, forKey: "doubleCopy") }
    @objc func toggleSel(_ b: NSButton) { D.set(b.state == .on, forKey: "selButton") }
    @objc func setTheme(_ p: NSPopUpButton) { onTheme?(Settings.THEMES[max(0, p.indexOfSelectedItem)].0) }
    @objc func resetSize() { onResetSize?() }
    @objc func setInterval(_ p: NSPopUpButton) { if let v = p.selectedItem?.representedObject as? Double { D.set(v, forKey: "doubleInterval") } }
    @objc func toggleHot(_ b: NSButton) { D.set(b.state == .on, forKey: "hotkeyOn"); onChange?() }
    @objc func toggleHot2(_ b: NSButton) { D.set(b.state == .on, forKey: "hotkey2On"); onChange?() }
    @objc func record(_ b: KeyRecorder) { b.start() }
    @objc func openAX() { Settings.requestAX(); updateAX() }
    static func requestAX() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
    @objc func recheck() { updateAX() }
    @objc func openServices() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!) }
    @objc func toggleLogin(_ b: NSButton) {
        do { if b.state == .on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { let a = NSAlert(); a.messageText = T("m_loginFail"); a.informativeText = error.localizedDescription; a.runModal()
                b.state = SMAppService.mainApp.status == .enabled ? .on : .off }
    }
}

// MARK: - 앱
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    var status: NSStatusItem!
    var selItem: NSMenuItem?, dueItem: NSMenuItem?
    var due: (n: Int, menu: String) = (0, "")
    let popup = Popup()
    let main = MainWindow()
    let settings = Settings()
    var lastCount = NSPasteboard.general.changeCount
    var ignoreUntil: TimeInterval = 0
    var timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        popup.onFull = { [weak self] t in self?.main.open(text: t) }
        popup.onCopy = { [weak self] t in self?.writeClipboard(t) }
        popup.onUI = { [weak self] l in self?.changeUI(l, from: "popup") }
        main.onUI = { [weak self] l in self?.changeUI(l, from: "main") }
        main.onCopy = { [weak self] t in self?.writeClipboard(t) }
        main.onDueNow = { [weak self] in DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.popup.due() } }
        popup.onDue = { [weak self] m in self?.showDue(m) }
        Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in self?.popup.due() }
        UNUserNotificationCenter.current().delegate = self
        settings.onChange = { [weak self] in self?.applyHotKey() }
        settings.onTheme = { [weak self] t in self?.popup.setTheme(t) }
        settings.onResetSize = { [weak self] in self?.popup.resetSize() }
        HotKey.actions = [1: { [weak self] in self?.hotkeyPressed() }, 2: { [weak self] in self?.studyPressed() }]
        applyHotKey()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        // ⌘C 두 번: 권한이 있으면 키 입력으로, 없으면 클립보드 변화로 알아챈다
        timer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] _ in self?.pollClipboard() }
        RunLoop.main.add(timer!, forMode: .common)
        installMonitors()
        // 손쉬운 사용 권한이 나중에 켜지면 키 감시를 다시 건다
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let s = self else { return }
            if AXIsProcessTrusted() != s.trusted { s.installMonitors() }
        }
        mtLog("시작: 손쉬운 사용 권한 \(AXIsProcessTrusted() ? "있음" : "없음")")
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--selftest"), i + 2 < args.count { selftest(text: args[i + 1], out: args[i + 2]); return }
        #if PLAN
        if let i = args.firstIndex(of: "--plantest"), i + 1 < args.count { plantest(out: args[i + 1]); return }
        #endif
        if let i = args.firstIndex(of: "--convtest"), i + 1 < args.count { convtest(out: args[i + 1], wav: i + 2 < args.count ? args[i + 2] : nil); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in self?.main.prepare() }
        if !D.bool(forKey: "welcomed") { D.set(true, forKey: "welcomed"); welcome() }
    }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows f: Bool) -> Bool { settings.open(); return true }

    // 하루 알림: 메뉴 막대에 복습할 개수를 보이고, 정한 시각이 지나면 하루 한 번 알린다
    func showDue(_ m: [String: Any]) {
        due = ((m["n"] as? Int) ?? 0, (m["menu"] as? String) ?? "")
        paintDue()
        guard let h = m["h"] as? Int, h >= 0, due.n > 0, Calendar.current.component(.hour, from: Date()) >= h, !CommandLine.arguments.contains("--selftest"), !CommandLine.arguments.contains("--convtest") else { return }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; let today = f.string(from: Date())
        if D.string(forKey: "dueDay") == today { return }
        let c = UNMutableNotificationContent(); c.title = (m["title"] as? String) ?? "Multi_Tran"; c.body = (m["text"] as? String) ?? ""
        UNUserNotificationCenter.current().getNotificationSettings { s in
            guard s.authorizationStatus == .authorized else { return }
            D.set(today, forKey: "dueDay")
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "mt-due", content: c, trigger: nil))
        }
    }
    func paintDue() {
        status.button?.imagePosition = due.n > 0 ? .imageLeading : .imageOnly
        status.button?.title = due.n > 0 ? (due.n > 99 ? "99+" : "\(due.n)") : ""
        dueItem?.title = "🎓 " + due.menu; dueItem?.isHidden = due.menu.isEmpty
    }
    @objc func openStudy() { main.openStudy() }
    @objc func openLesson() { main.openLesson() }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) { DispatchQueue.main.async { self.main.openStudy() }; done() }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([.banner, .sound]) }

    func buildMenu() {
        if status == nil {
            status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let b = status.button {
                b.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "Multi_Tran")
                b.image?.isTemplate = true
            }
        }
        let m = NSMenu()
        m.addItem(withTitle: T("n_mClip"), action: #selector(translateClipboard), keyEquivalent: "")
        m.addItem(withTitle: T("n_mOpen"), action: #selector(openMain), keyEquivalent: "")
        m.addItem(withTitle: "🚀 " + T("n_mLes"), action: #selector(openLesson), keyEquivalent: "")
        dueItem = m.addItem(withTitle: "🎓", action: #selector(openStudy), keyEquivalent: "")
        m.addItem(.separator())
        selItem = m.addItem(withTitle: T("n_mSel"), action: #selector(toggleSelMenu), keyEquivalent: "")
        let tm = NSMenu()
        for (k, n) in Settings.THEMES { let it = tm.addItem(withTitle: T(n), action: #selector(themeMenu(_:)), keyEquivalent: ""); it.representedObject = k; it.target = self }
        let ti = m.addItem(withTitle: T("n_mColor"), action: nil, keyEquivalent: ""); ti.submenu = tm
        m.addItem(withTitle: T("n_mReset"), action: #selector(resetSizeMenu), keyEquivalent: "")
        // 화면 언어: 메뉴·작은 번역 창·전체 화면이 함께 바뀐다
        let um = NSMenu()
        for (c, n) in zip(UI_LANGS, UI_NAMES) { let it = um.addItem(withTitle: n, action: #selector(uiMenu(_:)), keyEquivalent: ""); it.representedObject = "ui:" + c; it.target = self }
        let ui = m.addItem(withTitle: T("n_mUi"), action: nil, keyEquivalent: ""); ui.submenu = um
        m.addItem(.separator())
        m.addItem(withTitle: T("n_mSettings"), action: #selector(openSettings), keyEquivalent: ",")
        m.addItem(withTitle: T("n_mHelp"), action: #selector(welcomeAction), keyEquivalent: "")
        m.addItem(withTitle: T("n_mLog"), action: #selector(openLog), keyEquivalent: "")
        m.addItem(.separator())
        m.addItem(withTitle: T("m_mQuit"), action: #selector(quit), keyEquivalent: "q")
        m.items.forEach { if $0.submenu == nil { $0.target = self } }
        m.delegate = self
        status.menu = m; paintDue()
        // 숨은 앱 메뉴: 전체 창에서 ⌘C·⌘V·⌘A·⌘Z가 되게
        let mm = NSMenu(), appItem = NSMenuItem(), editItem = NSMenuItem()
        mm.addItem(appItem); mm.addItem(editItem)
        let am = NSMenu(); am.addItem(withTitle: T("m_mQuit"), action: #selector(quit), keyEquivalent: "q").target = self
        appItem.submenu = am
        let em = NSMenu(title: T("m_edit"))
        em.addItem(withTitle: T("m_undo"), action: Selector(("undo:")), keyEquivalent: "z")
        em.addItem(withTitle: T("m_cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        em.addItem(withTitle: T("m_copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        em.addItem(withTitle: T("m_paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        em.addItem(withTitle: T("m_selAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = em
        NSApp.mainMenu = mm
    }
    func applyHotKey() {
        for (n, on, k) in [(UInt32(1), "hotkeyOn", "hotKey"), (UInt32(2), "hotkey2On", "hotKey2")] {
            if D.bool(forKey: on) { HotKey.register(n, code: D.integer(forKey: k + "Code"), mods: D.integer(forKey: k + "Mods")) }
            else { HotKey.unregister(n) }
        }
    }

    // MARK: 클립보드·키 감시
    var trusted = false
    var keyMonitor: Any?, mouseMonitors: [Any] = []
    var burstLast: TimeInterval = 0, prevBurst: TimeInterval?
    var lastCmdC: (time: TimeInterval, count: Int)?
    var downPoint = NSPoint.zero, downTime: TimeInterval = 0
    let selButton = SelButton()

    func clipText() -> String? { readText() }
    func installMonitors() {
        trusted = AXIsProcessTrusted()
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        if trusted {
            keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.keyDown(e) }
        }
        if mouseMonitors.isEmpty {
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] e in self?.mouseDown(e) }) { mouseMonitors.append(m) }
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] e in self?.mouseUp(e) }) { mouseMonitors.append(m) }
            if let m = NSEvent.addGlobalMonitorForEvents(matching: [.rightMouseDown, .scrollWheel], handler: { [weak self] _ in self?.selButton.hide() }) { mouseMonitors.append(m) }
        }
        mtLog("감시 설치: 키 감시 \(keyMonitor != nil ? "켬" : "끔(권한 없음)")")
    }
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // 1) 권한이 있을 때: ⌘C 키를 직접 센다 (어느 앱이든 같은 방식)
    func keyDown(_ e: NSEvent) {
        selButton.hide()
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        guard Int(e.keyCode) == kVK_ANSI_C, mods == .command, !e.isARepeat, D.bool(forKey: "doubleCopy"), now >= ignoreUntil else { return }
        let pb = NSPasteboard.general
        if let p = lastCmdC, now - p.time <= D.double(forKey: "doubleInterval") {
            lastCmdC = nil
            mtLog("⌘C 두 번 감지(키)")
            waitClipboard(since: p.count) { [weak self] t in self?.showSelection(t, from: "⌘C⌘C") }
        } else {
            lastCmdC = (now, pb.changeCount)
            // 첫 ⌘C 때 미리 번역을 시작해 두면 두 번째 ⌘C로 창이 뜰 때 결과가 바로 나온다
            if let s = axSelectedText(), !s.isEmpty { popup.pre(s) }
            else { let base = pb.changeCount
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in if pb.changeCount != base, let t = readText() { self?.popup.pre(t) } } }
        }
    }
    // 앱이 클립보드에 다 쓸 때까지 기다렸다가 읽는다(Logos처럼 여러 번에 나눠 쓰는 앱 대비)
    func waitClipboard(since base: Int, _ done: @escaping (String?) -> Void) {
        let pb = NSPasteboard.general
        var tries = 0, last = pb.changeCount, stable = 0
        func tick() {
            tries += 1
            let c = pb.changeCount
            if c != last { last = c; stable = 0 } else { stable += 1 }
            if c != base && stable >= 2 { mtLog("클립보드 읽음: 형식 \(pb.types?.count ?? 0)개"); done(readText()); return }
            if tries > 100 { mtLog("클립보드가 바뀌지 않음 → 선택 글 직접 읽기 시도"); done(nil); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01, execute: tick) // 10ms마다(예전 25ms) 살펴 더 빨리 읽는다
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01, execute: tick)
    }
    func showSelection(_ t: String?, from: String) {
        if let t = t, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { popup.show(t); return }
        if let s = axSelectedText(), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { popup.show(s); return }
        mtLog("\(from): 가져온 글 없음")
        popup.show("")
    }

    // 2) 권한이 없을 때: 클립보드가 짧은 간격으로 두 번 '묶음 단위로' 바뀌면
    func pollClipboard() {
        let pb = NSPasteboard.general, c = pb.changeCount
        guard c != lastCount else { return }
        let jump = c - lastCount; lastCount = c
        let t = now
        let newBurst = t - burstLast > 0.07   // 70ms 안의 연속 변화는 한 번의 복사로 본다
        burstLast = t
        guard newBurst else { return }
        mtLog("클립보드 변화 +\(jump) 형식 \(pb.types?.count ?? 0)개")
        guard keyMonitor == nil, D.bool(forKey: "doubleCopy"), t >= ignoreUntil else { prevBurst = nil; return }
        if let p = prevBurst, t - p <= D.double(forKey: "doubleInterval"), t - p >= 0.08 {
            prevBurst = nil
            mtLog("⌘C 두 번 감지(클립보드)")
            waitClipboard(since: c - jump) { [weak self] s in self?.showSelection(s, from: "⌘C⌘C") }
        } else {
            prevBurst = t
        }
    }
    func writeClipboard(_ t: String) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(t, forType: .string)
        lastCount = pb.changeCount; burstLast = now; prevBurst = nil
    }

    // 3) 글을 드래그하거나 두 번 눌러 고르면 작은 '번역' 단추 (오른쪽 클릭 메뉴에 넣을 수 없는 앱용)
    func mouseDown(_ e: NSEvent) {
        downPoint = NSEvent.mouseLocation; downTime = now
        if D.bool(forKey: "selButton") { popup.warm() } // 드래그를 시작하면 번역 서버 연결을 미리 열어 둔다(30초에 한 번)
        if !selButton.panel.frame.contains(downPoint) { selButton.hide() }
    }
    func mouseUp(_ e: NSEvent) {
        guard D.bool(forKey: "selButton") else { return }
        let p = NSEvent.mouseLocation
        let dragged = hypot(p.x - downPoint.x, p.y - downPoint.y) > 8 && now - downTime < 15
        guard dragged || e.clickCount >= 2 else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier { return }
        if popup.panel.isVisible && popup.panel.frame.contains(p) { return }
        DispatchQueue.main.async { [weak self] in if let s = self?.axSelectedText(), !s.isEmpty { self?.popup.pre(s) } } // 드래그를 끝낸 순간 바로 미리 번역(같은 글이면 아래에서 다시 묻지 않는다)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            self?.selButton.show(at: p) { self?.selButtonClicked() }
            // 단추를 누르기 전에 고른 글을 미리 번역해 둔다(누르면 결과가 곧바로)
            if let s = self?.axSelectedText(), !s.isEmpty { self?.popup.pre(s) }
        }
    }
    func selButtonClicked() {
        mtLog("번역 단추 누름")
        if let s = axSelectedText(), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { popup.show(s); return }
        guard AXIsProcessTrusted() else { askPermission(); return }
        copySelection { [weak self] t in self?.showSelection(t, from: "번역 단추") }
    }
    func askPermission() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = T("m_axNeed")
        a.informativeText = T("m_axInfo")
        a.addButton(withTitle: T("m_openSet")); a.addButton(withTitle: T("m_later"))
        if a.runModal() == .alertFirstButtonReturn { Settings.requestAX() }
    }

    // MARK: 단축키: 선택한 글을 가져온다
    func hotkeyPressed() {
        mtLog("단축키 누름")
        if AXIsProcessTrusted() {
            if let s = axSelectedText(), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { popup.show(s); return }
            copySelection { [weak self] t in self?.showSelection(t, from: "단축키") }
        } else {
            popup.show(clipText() ?? "")
        }
    }
    // 바로 학습 단축키: 작은 창 없이 본 창의 학습 화면으로 간다. 앞에 붙인 U+2063이 "바로 학습" 표시다
    func studyPressed() {
        mtLog("바로 학습 단축키 누름")
        func go(_ t: String?) {
            let s = (t ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { main.openStudy() } else { main.open(text: "\u{2063}" + s) }
        }
        guard AXIsProcessTrusted() else { go(clipText()); return }
        if let s = axSelectedText(), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { go(s); return }
        copySelection { go($0) }
    }
    func axSelectedText() -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let sys = AXUIElementCreateSystemWide()
        var f: CFTypeRef?
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &f) == .success, let el = f else { return nil }
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el as! AXUIElement, kAXSelectedTextAttribute as CFString, &v) == .success else { return nil }
        return v as? String
    }
    // ⌘C를 대신 눌러 선택한 글을 복사하고, 원래 클립보드는 되돌려 놓는다
    func copySelection(_ done: @escaping (String?) -> Void) {
        let pb = NSPasteboard.general
        let saved: [[NSPasteboard.PasteboardType: Data]] = (pb.pasteboardItems ?? []).map { it in
            var d: [NSPasteboard.PasteboardType: Data] = [:]; for t in it.types { if let x = it.data(forType: t) { d[t] = x } }; return d }
        let before = pb.changeCount
        ignoreUntil = now + 1.5; lastCmdC = nil; prevBurst = nil
        let src = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false)
        down?.flags = .maskCommand; up?.flags = .maskCommand
        // 사용자가 아직 누르고 있는 ⌃·⌥가 섞이지 않게 잠깐 기다린다
        // 사용자가 아직 ⌃·⌥·⇧를 누르고 있을 때만 잠깐 기다린다(아니면 곧바로)
        let held = !CGEventSource.flagsState(.combinedSessionState).intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).isEmpty
        DispatchQueue.main.asyncAfter(deadline: .now() + (held ? 0.15 : 0)) {
            down?.post(tap: .cghidEventTap); up?.post(tap: .cghidEventTap)
            self.waitClipboard(since: before) { t in
                if pb.changeCount != before {
                    pb.clearContents()
                    let items = saved.map { d -> NSPasteboardItem in let it = NSPasteboardItem(); for (k, v) in d { it.setData(v, forType: k) }; return it }
                    if !items.isEmpty { pb.writeObjects(items) }
                    self.lastCount = pb.changeCount; self.burstLast = self.now
                }
                done(t)
            }
        }
    }

    // MARK: 오른쪽 클릭 → 서비스 'Multi_Tran 번역'
    @objc func translateService(_ pb: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let t = pb.string(forType: .string) ?? ""
        DispatchQueue.main.async { self.popup.show(t) }
    }

    // 회화 점검: 마이크를 켜지 않고, 이 앱이 녹음한 소리를 WAV로 바꾸는지 본다. 소리 파일을 주면 저장된 키로 실제 호출도 한 번씩 해 본다(키는 읽거나 적지 않는다)
    #if PLAN
    // 자체 점검: 내 Claude 플랜과 Claude API 연결이 이 앱 안에서 되는지 본다(저장된 설정은 바꾸지 않는다. API는 가짜 키로 거절 답이 읽히는지만 본다)
    func plantest(out: String) {
        main.prepare()
        let code = """
        const R = {ver: APP_VERSION, clp: !!window.MT_CLP, sel: aiSel(), claudeKey: !!gvLS.get('claude_key')}, G = gvLS.get, S = cvO({ok: {type: 'boolean'}}), run = async (n, w) => { gvLS.get = k => k === 'ai_w' ? w : k === 'claude_key' ? 'sk-ant-not-a-key' : k === 'gpt_key' ? 'sk-not-a-key' : k === 'ai_m' ? 'claude-haiku-5-5' : G.call(gvLS, k); const t = Date.now(); try { R[n] = JSON.stringify(await aiAsk('Reply with ok set to true.', S)); } catch (e) { R[n] = e.kind + ': ' + cvErr(e); } R[n + '_ms'] = Date.now() - t; };
        for (const [n, w] of [['plan', 'p'], ['chatgpt', 'x'], ['antigravity', 'a'], ['api', 'c'], ['openai', 'o']]) await run(n, w);
        if (full) { store.set = () => {}; gvLS.set = () => {}; localStorage.__proto__.setItem = () => {}; cvKeep = () => false; speak = async () => {}; ST.known = 'ko'; ST.tab = 'cards'; // 기록에 남기지 않는다
          const go = async (n, m, f, w = 'p') => { gvLS.get = k => k === 'ai_w' ? w : k === 'ai_m' ? m : k === 'gemini_key' ? '' : G.call(gvLS, k); const t = Date.now(); try { R[n] = await f(); } catch (e) { R[n] = 'ERR ' + e.kind + ' ' + cvErr(e); } R[n + '_ms'] = Date.now() - t; };
          const fix = (l, x) => async () => { ST.lang = l; const s = cvS = cvNew(); await cvFix({text: x}); if (s.err) throw s.err; const i = s.it; return {ok: i.ok, best: i.best, k: i.k, note: i.note, list: i.list, vary: i.vary}; };
          const talk = (l, x) => async () => { ST.lang = l; const s = cvS = cvNew(); cvAll(l).talk = {t: 'x', ctx: CV_TP[0], msgs: [{r: 'a', x: CV_L[l].op[0]}], at: 1}; await cvTurn({text: x}); if (s.err) throw s.err; return cvAll(l).talk.msgs.slice(1); };
          if (full === 3) { FC.put = () => {}; // 번역 화면의 어법 점검과 학습에 서로 다른 AI를 고른 때(가짜 문장)
            for (const [w, s] of [['x', 'p'], ['p', 'a'], ['a', 'x'], ['f', 'p'], ['', 'p']]) { gvLS.get = k => k === 'ai_t' ? w : k === 'ai_w' ? s : k === 'ai_m' ? 'claude-haiku-5-5' : G.call(gvLS, k); for (const [l, x] of w === 'x' ? [['en', 'Yesterday I go to market.'], ['ky', 'Мен кечээ базарга барам.']] : [w ? ['en', 'She do not likes tea.'] : ['ky', 'Мен кечээ базарга барам.']]) { const t = Date.now(); await preflight(x, l, ++runId); R['pre_' + (w || 'auto') + '_study_' + s + '_' + l] = $('pre').innerText.replace(/\\s+/g, ' ') + ' (' + (Date.now() - t) + 'ms)'; } if (w === 'x' || w === 'p') { const r = await aiAsk('Reply with ok set to true.', S); R['study_' + s] = [aiNm(), JSON.stringify(r)]; } }
            setOpen(); R.opts = [...$('setB').querySelector('[data-k=ai_w]').options].map(o => o.value + ':' + o.text); setShut(); gvLS.get = G; return JSON.stringify(R, null, 1); }
          if (full === 5) { // 귀·입 훈련: 하나 바꿔 말하기(지어낸 문장). 기록은 남기지 않는다
            const Q5 = {en: [['I would like a cup of coffee, please.', '커피 한 잔 주세요.'], ['Where is the nearest bus stop?', '가장 가까운 버스 정류장이 어디예요?'], ['She usually walks to school in the morning.', '그녀는 보통 아침에 걸어서 학교에 가요.']], ru: [['Я хочу купить билет на поезд.', '나는 기차표를 사고 싶어요.'], ['Завтра мы поедем в город.', '우리는 내일 시내에 갈 거예요.'], ['Мой брат работает в больнице.', '제 형은 병원에서 일해요.']], ky: [['Мен күн сайын эртең менен чай ичем.', '나는 매일 아침 차를 마셔요.'], ['Базарга кантип барса болот?', '시장에 어떻게 가요?'], ['Биз эртең тоого барабыз.', '우리는 내일 산에 가요.']]};
            const SG = store.get; store.get = k => k === 'cvset' ? JSON.stringify({...JSON.parse(SG.call(store, k) || '{}'), okc: 1, oka: 1, oko: 1, ok: 1}) : SG.call(store, k); // 이 점검 동안만. 저장하지 않는다
            for (const w of ['p', 'x', 'a']) await go('vary_' + w, '', async () => { const A = await Promise.all(Object.keys(Q5).map(async l => { const g = {l, kn: 'ko', on: 1, I: Q5[l].map(([x, k]) => ({x, k}))}; await glVary(g); return g.I.map(v => v.x + ' → ' + (v.va ? v.va.x + ' = ' + v.va.k : '-')); })); return [zrKey(), ...A.flat()]; }, w); store.get = SG; gvLS.get = G;
            return JSON.stringify(R, null, 1); }
          if (full === 4) { FC.put = () => {}; // 단어 가족: 사전 후보 → AI 추천 → 사전 확인(흔한 낱말만)
            for (const [w, l, x, m] of [['p', 'ky', 'жазуучу', '작가'], ['x', 'ky', 'билим', '지식'], ['p', 'ru', 'письмо', '편지'], ['a', 'en', 'decide', '결정하다']]) await go('fam_' + w + '_' + l + '_' + x, '', async () => { ST.lang = l; const D = await famDict(l, x); return {dict: D.map(v => v.r + ':' + v.w + '=' + v.m), ai: (await famAi(l, x, m, D)).map(v => [v.r, v.w, v.m, v.ln, v.ex, v.exk, v.q ? '확인 필요' : ''].join(' | '))}; }, w); gvLS.get = G; return JSON.stringify(R, null, 1); }
          if (full === 2) { for (const w of ['x', 'a']) { await go(w + '_ky_fix', '', fix('ky', 'Мен кечээ базарга барам.'), w); await go(w + '_ru_talk', '', talk('ru', 'Я сегодня ходил в магазин и купил хлеба свежий.'), w); await go(w + '_ky_check', '', () => checkClaude('Мен кыргыз тилин үйрөнөм жатам.', 'ky'), w); } gvLS.get = G; return JSON.stringify(R, null, 1); }
          await go('en_fix_opus', 'claude-opus-5-6', fix('en', 'Yesterday I go to market and buyed some apple.')); await go('ky_fix_opus', 'claude-opus-5-6', fix('ky', 'Мен кечээ базарга барам.')); await go('ru_talk_sonnet', 'claude-sonnet-5-6', talk('ru', 'Я сегодня ходил в магазин и купил хлеба свежий.')); await go('en_talk_haiku', 'claude-haiku-5-5', talk('en', 'I am very tired because I work all day.'));
          await go('ky_check', 'claude-opus-5-6', () => checkClaude('Мен кыргыз тилин үйрөнөм жатам.', 'ky')); }
        gvLS.get = G; return JSON.stringify(R, null, 1);
        """
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            self.main.web?.callAsyncJavaScript(code, arguments: ["full": CommandLine.arguments.contains("full5") ? 5 : CommandLine.arguments.contains("full4") ? 4 : CommandLine.arguments.contains("full3") ? 3 : CommandLine.arguments.contains("full2") ? 2 : CommandLine.arguments.contains("full") ? 1 : 0], in: nil, in: .page) { r in
                let t: String; switch r { case .success(let v): t = "\(v)"; case .failure(let e): t = "FAIL \(e)" }
                try? t.write(toFile: out, atomically: true, encoding: .utf8); NSApp.terminate(nil)
            }
        }
    }
    #endif
    func convtest(out: String, wav: String?) {
        main.prepare()
        let b64 = wav.flatMap { FileManager.default.contents(atPath: $0) }?.base64EncodedString() ?? ""
        let code = """
        const R = {ver: APP_VERSION, secure: isSecureContext, mic: !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia), rec: typeof MediaRecorder, key: !!store.get('gemini_key')}, sl = ms => new Promise(r => setTimeout(r, ms));
        try { const c = new AudioContext(); await c.resume(); R.ctx = c.state; const o = c.createOscillator(), g = c.createGain(), d = c.createMediaStreamDestination(); g.gain.value = 0.3; o.connect(g).connect(d); o.start(); const ch = [], m = new MediaRecorder(d.stream); m.ondataavailable = e => ch.push(e.data); const end = new Promise(r => { m.onstop = r; }); m.start(); await sl(1500); m.stop(); await end; R.type = m.mimeType; const w = await cvWav(new Blob(ch, {type: m.mimeType})); R.wav = [w.mime, +w.sec.toFixed(2), w.loud]; c.close(); } catch (e) { R.recErr = String(e); }
        if (b64 && R.key) { const bin = atob(b64), u = new Uint8Array(bin.length); for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
          const clip = await cvWav(new Blob([u], {type: 'audio/wav'})); R.clip = [clip.sec, clip.loud];
          const run = async (n, f) => { const t = performance.now(); try { R[n] = await f(); } catch (e) { R[n] = 'ERR ' + e.kind + ' ' + cvErr(e); } R[n + '_ms'] = Math.round(performance.now() - t); R[n + '_model'] = cvLast; };
          store.set = () => {}; cvKeep = () => false; ST.tab = 'cards'; ST.known = 'ko'; const real = speak; speak = async () => {}; // 기록에 남기지 않는다
          const fix = (l, text) => run(l + ':' + text, async () => { ST.lang = l; cvS = cvNew(); await cvFix({text}); if (cvS.err) throw cvS.err; const i = cvS.it; return {ok: i.ok, best: i.best, k: i.k, note: i.note, list: i.list, vary: i.vary}; });
          await fix('ky', 'Мен кечээ базарга барам.');
          const tt = (l, q, text) => run(l + ' talk:' + text, async () => { ST.lang = l; cvS = cvNew(); cvAll(l).talk = {t: 'x', ctx: CV_TP[0], msgs: [{r: 'a', x: CV_L[l].op[q]}], at: 1}; await cvTurn({text}); if (cvS.err) throw cvS.err; return cvAll(l).talk.msgs.slice(1); });
          await tt('ky', 0, 'Мен бүгүн дос менен базарга барам жана мөмө сатып алдым.'); await tt('ky', 0, 'Жакшы өттү, рахмат. Мен үйдө болдум.'); await tt('ky', 3, 'Мен азыр китеп которуп жатамын, бирок убакыт аз.'); await tt('ru', 0, 'Сегодня я ходил в парк с моя сестра.');
          await run('talk', async () => { ST.lang = 'en'; cvS = cvNew(); cvAll('en').talk = {t: 'x', ctx: CV_TP[3], msgs: [{r: 'a', x: CV_L.en.op[3]}], at: 1}; let first = 0; const t = performance.now(); speak = async () => { first = first || Math.round(performance.now() - t); }; cvS.v = 'talk'; await cvTurn({clip}); if (cvS.err) throw cvS.err; return {firstReplyMs: first, msgs: cvAll('en').talk.msgs.slice(1)}; });
          speak = real; await run('voice_ky', async () => { cvS = null; const n = {hidden: true, textContent: ''}; gvLast = null; await speak('Саламатсызбы!', 'ky', document.createElement('button'), {gem: true, auto: true, note: n}); return {ms: gvLast && gvLast.ms, note: n.textContent}; }); }
        return JSON.stringify(R, null, 1);
        """
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            guard let w = self.main.web else { try? "no web".write(toFile: out, atomically: true, encoding: .utf8); NSApp.terminate(nil); return }
            w.callAsyncJavaScript(code, arguments: ["b64": b64], in: nil, in: .page) { r in
                let t: String; switch r { case .success(let v): t = "\(v)"; case .failure(let e): t = "FAIL \(e)" }
                try? t.write(toFile: out, atomically: true, encoding: .utf8); NSApp.terminate(nil)
            }
        }
    }

    // 자체 점검: 팝업을 띄워 번역 결과와 음성 재생 가능 여부를 파일로 남기고 끝낸다
    func selftest(text: String, out: String) {
        // 사용자 설정을 건드리지 않도록 시험 전 값을 기억했다가 되돌린다
        let keep = ["popupTheme", "popupW", "popupH"].map { ($0, D.object(forKey: $0)) }
        var log = ""
        let w = popup.web
        func js(_ code: String, _ k: @escaping (Any?) -> Void) { w.evaluateJavaScript(code) { r, e in k(r ?? "ERR \(String(describing: e))") } }
        let bg = "getComputedStyle(document.querySelector('.box')).backgroundColor + ' / theme=' + (document.documentElement.dataset.theme||'')"
        popup.show(text); main.prepare()
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
            log += "FRAME \(self.popup.panel.frame)\nVISIBLE \(self.popup.panel.isVisible)\n"
            log += "HEAD \(w.head) GRIP \(w.grip) CTLS \(w.ctls.count)\n"
            let hp = CGPoint(x: w.head.minX + 2, y: w.head.midY)
            let gp = CGPoint(x: w.grip.midX, y: w.grip.midY)
            let cp = w.ctls.first.map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero
            log += "HIT head-edge=\(w.kind(at: hp)) grip=\(w.kind(at: gp)) control=\(w.kind(at: cp)) body=\(w.kind(at: CGPoint(x: w.bounds.midX, y: w.bounds.midY)))\n"
            js(bg) { light in
                log += "THEME before: \(light ?? "")\n"
                self.popup.setTheme("dark")
                js(bg) { dark in
                    log += "THEME dark: \(dark ?? "")\n"
                    self.popup.setTheme("light")
                    js(bg) { lt in
                        log += "THEME light: \(lt ?? "")\n"
                        // 크기 바꾸기: 손잡이 끌기와 같은 결과(userSize 저장 + 꽉 찬 배치)
                        let f = self.popup.panel.frame
                        self.popup.panel.setFrame(NSRect(x: f.minX, y: f.maxY - 420, width: 560, height: 420), display: true)
                        self.popup.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification))
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                            js("[innerWidth, innerHeight, Math.round(document.querySelector('.box').getBoundingClientRect().bottom), Math.round(document.getElementById('grip').getBoundingClientRect().bottom), document.body.classList.contains('sized')].join(',')") { r in
                                log += "RESIZED frame=\(self.popup.panel.frame.size) userSize=\(String(describing: self.popup.userSize)) web(w,h,boxBottom,gripBottom,sized)=\(r ?? "")\n"
                                // 크기가 정해진 뒤 새 글을 띄워도 크기가 그대로인지
                                self.popup.show("Second test sentence.")
                                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                                    log += "AFTER-SHOW frame=\(self.popup.panel.frame.size)\n"
                                    self.popup.resetSize()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                                        log += "RESET frame=\(self.popup.panel.frame.size) userSize=\(String(describing: self.popup.userSize))\n"
                                        // 원문 칸을 고쳐 Enter → 다시 번역되는지
                                        let edit = "const e = document.getElementById('ed'); e.value = 'Bonjour tout le monde'; e.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', bubbles: true})); await new Promise(r => setTimeout(r, 3500)); return [...document.querySelectorAll('#trs .sec.tr')].map(x => x.dataset.lang + '=' + x.querySelector('.txt').textContent).join(' | ')"
                                        w.callAsyncJavaScript(edit, arguments: [:], in: nil, in: .page) { r2 in
                                        log += "EDIT \((try? r2.get()) ?? "fail")\nKEY \(self.popup.panel.isKeyWindow) canKey=\(self.popup.panel.canBecomeKey)\n"
                                        js("document.getElementById('box').innerText") { body in
                                            w.callAsyncJavaScript("window.MT_NOGV = 1; const sl = ms => new Promise(r => setTimeout(r, ms)); let plays = 0; const op = HTMLMediaElement.prototype.play; HTMLMediaElement.prototype.play = function () { plays++; return op.call(this); }; const keepAuto = P.autoSay; P.autoSay = ''; const cur1 = () => [...document.querySelectorAll('#trs .sec.tr:not(.stale) .txt')].map(x => x.textContent).join('|'); async function tm(t, doPre) { if (doPre) { MT.pre(t); await sl(1500); } const b = cur1(); let t0; const done = new Promise(r => { const mo = new MutationObserver(() => { const c = cur1(); if (c && c !== b && !/번역 중/.test(c)) { mo.disconnect(); r(performance.now() - t0); } }); mo.observe(document.getElementById('body'), {childList: true, subtree: true, characterData: true}); setTimeout(() => { mo.disconnect(); r(-1); }, 8000); }); t0 = performance.now(); MT.show(t); return Math.round(await done); } const n = Date.now() % 100000; const cold = await tm('Speed test ' + n + ' about the weather today.', false); const warmT = await tm('Prefetched sentence ' + n + ' about a quiet garden.', true); const again = await tm('Speed test ' + n + ' about the weather today.', false); await sl(2500); const silent = plays; P.autoSay = 'tr'; await tm('Auto voice check ' + n + ' sentence.', false); await sl(1500); const autoPlays = plays - silent; MT.stop(); P.autoSay = keepAuto; HTMLMediaElement.prototype.play = op; const speed = 'SPEED cold=' + cold + 'ms pre=' + warmT + 'ms again=' + again + 'ms autoOff-plays=' + silent + ' autoOn-plays=' + autoPlays; const he = 'בְּרֵאשִׁ֖ית בָּרָ֣א אֱלֹהִ֑ים אֵ֥ת הַשָּׁמַ֖יִם וְאֵ֥ת הָאָֽרֶץ׃', gr = 'Ἐν ἀρχῇ ἦν ὁ λόγος, καὶ ὁ λόγος ἦν πρὸς τὸν θεόν.'; const a = await Promise.all([MT.ttsTest('ko'), MT.ttsTest('en'), MT.ttsTest('ru'), MT.ttsTest('iw', he), MT.ttsTest('el', gr)]); a.push(await MT.sayTest(he)); a.push(await MT.sayTest(gr)); a.unshift(speed); const t0b = performance.now(); const bb = await translate('יְהוָ֥ה רֹ֝עִ֗י לֹ֣א אֶחְסָֽר׃ בִּנְא֣וֹת דֶּ֭שֶׁא יַרְבִּיצֵ֑נִי עַל־מֵ֖י מְנֻח֣וֹת יְנַהֲלֵֽנִי׃', 'auto', 'ko'); a.unshift('BIBLE ' + bb.bible + ' src=' + bb.src + ' ' + Math.round(performance.now() - t0b) + 'ms ' + bb.text.slice(0, 40)); return a", arguments: [:], in: nil, in: .page) { r in
                                                log += "DUE n=\(self.due.n) menu=\(self.due.menu) MAIN loaded=\(self.main.loaded)\n"
                                                log += "TTS \((try? r.get()) ?? "fail")\nUI \(curUI()) MENU \(self.status.menu?.items.map { $0.title }.filter { !$0.isEmpty }.joined(separator: " | ") ?? "")\n---\n\(body ?? "")"
                                                for (k, v) in keep { if let v = v { D.set(v, forKey: k) } else { D.removeObject(forKey: k) } }
                                                try? log.write(toFile: out, atomically: true, encoding: .utf8)
                                                NSApp.terminate(nil)
                                            }
                                        }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    @objc func translateClipboard() { popup.show(clipText() ?? "") }
    @objc func openMain() { main.open(text: nil) }
    @objc func openSettings() { settings.open() }
    @objc func welcomeAction() { welcome() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func toggleSelMenu() { D.set(!D.bool(forKey: "selButton"), forKey: "selButton"); if !D.bool(forKey: "selButton") { selButton.hide() }; settings.refresh() }
    @objc func themeMenu(_ it: NSMenuItem) { if let k = it.representedObject as? String { popup.setTheme(k); settings.refresh() } }
    @objc func resetSizeMenu() { popup.resetSize() }
    @objc func uiMenu(_ it: NSMenuItem) { if let k = it.representedObject as? String, k.hasPrefix("ui:") { changeUI(String(k.dropFirst(3)), from: "menu") } }
    func changeUI(_ l: String, from: String) {
        guard UI_LANGS.contains(l), D.string(forKey: "uiLang") != l else { return }
        D.set(l, forKey: "uiLang")
        buildMenu(); settings.relocalize(); selButton.relocalize()
        if from != "popup" { popup.setUI(l) }
        if from != "main" { main.setUI(l) }
    }
    // 메뉴를 열 때마다 체크 표시를 지금 값에 맞춘다
    func menuNeedsUpdate(_ m: NSMenu) {
        selItem?.state = D.bool(forKey: "selButton") ? .on : .off
        let t = D.string(forKey: "popupTheme") ?? "auto", u = "ui:" + curUI()
        for sm in m.items.compactMap({ $0.submenu }) { sm.items.forEach { let r = $0.representedObject as? String; $0.state = (r == t || r == u) ? .on : .off } }
    }
    @objc func openLog() { if !FileManager.default.fileExists(atPath: LOG_URL.path) { mtLog("기록 시작") }; NSWorkspace.shared.open(LOG_URL) }
    func welcome() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = T("m_welTitle")
        a.informativeText = T("m_welBody", comboName(D.integer(forKey: "hotKeyCode"), D.integer(forKey: "hotKeyMods")))
        a.addButton(withTitle: T("n_ok")); a.addButton(withTitle: T("m_openSet"))
        if a.runModal() == .alertSecondButtonReturn { settings.open() }
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var sig: DispatchSourceSignal?
    func applicationDidFinishLaunching(_ n: Notification) {
        if Model.preview { snapshot(); return }
        let e = NSAppleEventManager.shared().currentAppleEvent   // stay in the menu bar when started by login
        let openedAtLogin = e?.eventID == kAEOpenApplication && e?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        signal(SIGTERM, SIG_IGN)
        sig = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sig?.setEventHandler { NSApp.terminate(nil) }
        sig?.resume()
        let ud = UserDefaults.standard, here = Bundle.main.bundlePath
        if here.hasPrefix("/Applications/") && ud.string(forKey: "loginItemPath") != here {
            // Only carries an earlier choice over to a moved or renamed app. New users turn it on themselves.
            if ud.string(forKey: "loginItemPath") == nil { ud.set(true, forKey: "loginOff") }
            else if !ud.bool(forKey: "loginOff") { Model.shared.launchAtLogin = true }
            ud.set(here, forKey: "loginItemPath")
        }
        if openedAtLogin { DispatchQueue.main.async { NSApp.windows.filter { $0.canBecomeMain }.forEach { $0.close() } } }
    }
    /// `--snapshot out.png [all]`: draws the window to a file using saved settings and made-up meter levels.
    private func snapshot() {
        let m = Model.shared, a = CommandLine.arguments
        m.meters.feed(input: [0, 0, 0.3, 0.26, 0, 0], mix: [0.33, 0.3, 0.32, 0.3, 0, 0, 0, 0], daw: [0.12, 0.15] + Array(repeating: 0, count: 10))
        if a.contains("eq") { m.s.eqOn = true; m.comparing = a.contains("compare") }
        if a.contains("noeq") { m.s.eqOn = false }
        if a.contains("plug") {
            m.s.inserts[2] = [("Archetype Nolly X", false), ("Blackhole", true), ("Morgan Amps Suite", false)].map { Insert(type: 0, sub: 0, man: 0, name: $0.0, off: $0.1) }
            m.plugins.problem[m.s.inserts[2][2].id] = "Plug-in couldn't open (error -1)"
            m.live = [2, 3]
        }
        if a.contains("split") { m.setLink(1, false); m.live = [2]; m.plugins.problem = [:]; m.s.route[3] = 6 }
        if a.contains("mono") { m.setLink(1, false); m.setStereo(6, false) }
        let root = a.contains("panel") ? AnyView(PluginPanel(ch: 2).padding(30).background(desk)) : AnyView(ContentView())
        let v = NSHostingView(rootView: root.environmentObject(m).environmentObject(m.meters).preferredColorScheme(.dark))
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: a.contains("small") ? 980 : 1370, height: a.contains("small") ? 775 : 800), styleMask: [.titled], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: .darkAqua); w.contentView = v; w.orderBack(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[a.firstIndex(of: "--snapshot")! + 1]))
            exit(0)
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ n: Notification) { Model.shared.shutdown() }
}

@main enum Entry { static func main() { if CommandLine.arguments.contains("--guard") { Guardian.run() } else { CatControlApp.main() } } }

struct CatControlApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var model = Model.shared
    var body: some Scene {
        Window("Cat Control", id: "main") {
            ContentView().environmentObject(model).environmentObject(model.meters).preferredColorScheme(.dark)
        }.defaultSize(width: 1370, height: 800)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Cat Control") {
                    NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: "C.A.T.: Controlled Audio Terminal\nFor the 1st-generation Scarlett 6i6\n\nIcon modeled by Sherlock, the Amp Cat",
                        attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])])
                }
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }.keyboardShortcut("z").disabled(!model.canUndo)
                Button("Redo") { model.redo() }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!model.canRedo)
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Preset File…") { model.importPreset() }.keyboardShortcut("o")
                Button("Export Preset File…") { model.exportPreset() }.keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }
        MenuBarExtra("Cat Control", systemImage: "headphones") { MenuContent().environmentObject(model) }
    }
}

struct MenuContent: View {
    @EnvironmentObject var m: Model
    @Environment(\.openWindow) var openWindow
    var body: some View {
        Toggle("Headphone mode (Amp Cat)", isOn: Binding(get: { m.s.eqOn }, set: { m.setEQ($0) })).disabled(!m.s.synced || !m.connected)
        Toggle("Mute monitor outputs", isOn: Binding(get: { m.s.mon.mute }, set: { v in m.edit { $0.mon.mute = v } })).disabled(!m.s.synced)
        Toggle("Dim", isOn: Binding(get: { m.s.mon.dim }, set: { v in m.edit { $0.mon.dim = v } })).disabled(!m.s.synced)
        if !m.presets.isEmpty { Menu("Presets") { ForEach(m.presets, id: \.self) { n in Button(n) { m.openPreset(named: n) } } } }
        Divider()
        Toggle("Open at login", isOn: Binding(get: { m.launchAtLogin }, set: { m.launchAtLogin = $0 }))
        Button("Open Cat Control") { openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true) }
        Button("Quit") { NSApp.terminate(nil) }
    }
}

import AppKit
import CoreAudio

/// Other apps can control TrackpadBass through these distributed notifications (see README).
/// The notification's object is the text "<strength 0…1>|<on 0/1>".
let controlNote = Notification.Name("io.github.trackpad-bass.set")
let stateNote = Notification.Name("io.github.trackpad-bass.state")

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var engine: Engine?
    private var problem: String?
    private var activity: NSObjectProtocol?
    private let slider = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let percent = NSTextField(labelWithString: "")
    private lazy var sliderItem = makeSliderItem()

    private var gain: Double { UserDefaults.standard.object(forKey: "gain") as? Double ?? 1 }
    private var on: Bool { UserDefaults.standard.object(forKey: "on") as? Bool ?? true }

    func applicationDidFinishLaunching(_: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu

        // Reopen the motor and the tap after sleep, or when the sound output changes.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
            [weak self] _ in self?.restart()
        }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in self?.restart() }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(control(_:)), name: controlNote, object: nil,
                                                            suspensionBehavior: .deliverImmediately)
        if on && gain > 0 { start() }
        refresh()
    }

    // MARK: State

    /// Saves the setting, applies it right away and announces it.
    private func set(gain g: Double, on o: Bool) {
        UserDefaults.standard.set(min(1, max(0, g)), forKey: "gain")
        UserDefaults.standard.set(o, forKey: "on")
        let want = on && gain > 0
        if want, engine == nil { start() } else if !want { stop() } else { engine?.gain = gain }
        refresh()
        DistributedNotificationCenter.default().postNotificationName(stateNote, object: "\(gain)|\(on ? 1 : 0)", userInfo: nil,
                                                                     deliverImmediately: true)
    }

    private func start() {
        problem = nil
        if let motor = Motor() {
            do { engine = try Engine(motor: motor, gain: gain) }
            catch let e as TapError { problem = "Can't capture system audio (\(e.what): \(e.code))" }
            catch { problem = "\(error)" }
        } else { problem = "No Force Touch trackpad found" }
        if engine != nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Playing bass")
        }
    }

    private func stop() {
        engine?.stop()
        engine = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func restart() {
        guard engine != nil else { return }
        stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self else { return }
            if engine == nil, on, gain > 0 { start() }
            refresh()
        }
    }

    private func refresh() {
        slider.doubleValue = gain
        percent.stringValue = "\(Int((gain * 100).rounded()))%"
        item.button?.image = NSImage(systemSymbolName: engine == nil ? "speaker.slash" : "hifispeaker.fill",
                                     accessibilityDescription: "TrackpadBass")
    }

    // MARK: Menu

    private func makeSliderItem() -> NSMenuItem {
        slider.target = self
        slider.action = #selector(slid)
        slider.setAccessibilityLabel("Bass strength")
        slider.frame = NSRect(x: 14, y: 4, width: 180, height: 22)
        percent.alignment = .right
        percent.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        percent.frame = NSRect(x: 198, y: 6, width: 44, height: 17)
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 256, height: 30))
        view.addSubview(slider)
        view.addSubview(percent)
        let i = NSMenuItem()
        i.view = view
        return i
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.target = self
            i.state = on ? .on : .off
            menu.addItem(i)
        }
        add("Bass", #selector(toggle), on: engine != nil)
        menu.addItem(sliderItem)
        if let problem {
            add(problem, nil)
        } else if let engine, !engine.audio.status.heard {
            add("No sound yet: play some music or allow access", nil)
            add("Open Privacy Settings…", #selector(privacy))
        }
        menu.addItem(.separator())
        add("Quit TrackpadBass", #selector(quit))
    }

    @objc private func slid() { set(gain: slider.doubleValue, on: true) }
    @objc private func toggle() { engine == nil ? set(gain: gain > 0 ? gain : 0.7, on: true) : set(gain: gain, on: false) }
    @objc private func control(_ n: Notification) {
        let p = (n.object as? String ?? "").split(separator: "|")
        guard p.count == 2, let g = Double(p[0]), g.isFinite else { return }
        set(gain: g, on: p[1] == "1")
    }
    @objc private func privacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
    @objc private func quit() { stop(); NSApp.terminate(nil) }
}

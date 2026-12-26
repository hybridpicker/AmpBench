import AmpText
import AppKit
import SparkMetronomeUI
import SparkPresetsUI
import SparkRecorderUI
import SparkTunerUI
import SwiftUI

struct StudioApp: App {
    @NSApplicationDelegateAdaptor(StudioDelegate.self) private var delegate
    @StateObject private var studio = Studio.shared

    var body: some Scene {
        // The window comes from Studio. This scene only carries the menus.
        Settings { EmptyView() }
            .commands { StudioCommands(studio: studio) }
    }
}

/// Observes the area itself: menus are rebuilt when an observed object of a `Commands` changes. Keys both apps use
/// (⌘E, ⌘⌫, ⇧⌘R, ⌘Z) act in the area in front; Presets' own keys rest while Record shows.
struct StudioCommands: Commands {
    @ObservedObject var studio: Studio

    var body: some Commands {
        RecorderMenus(studio.recorder, isActive: studio.area == .recording)
        PresetMenus(studio.presets, isActive: studio.area == .presets)
        TunerMenus(studio.tuner, isActive: studio.area == .tuner)
        MetronomeMenus(studio.metronome, isActive: studio.area == .metronome)
        TimingMenus(studio.recorder, isActive: studio.area == .timing)
        CommandGroup(after: .appInfo) {
            Menu(tr("Language")) {
                languageItem(tr("System"), nil)
                // Each language under its own name, whatever the app speaks now.
                languageItem("English", .english)
                languageItem("Deutsch", .german)
            }
        }
        CommandGroup(before: .toolbar) {
            ForEach(StudioArea.allCases) { area in
                Button(area.title) { studio.show(area) }
                    .keyboardShortcut(KeyEquivalent(Character("\(area.digit)")), modifiers: [.command, .shift])
            }
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button(tr("Keyboard shortcuts")) {
                studio.showWindow()
                studio.showsShortcuts = true
            }
            .keyboardShortcut("/", modifiers: .command)
        }
    }

    /// A menu item with a checkmark at the current choice.
    private func languageItem(_ title: String, _ choice: AppLanguage?) -> some View {
        Toggle(title, isOn: Binding(get: { studio.languageChoice == choice },
                                    set: { if $0 { studio.chooseLanguage(choice) } }))
    }
}

@MainActor
final class StudioDelegate: NSObject, NSApplicationDelegate {
    private var studio: Studio { Studio.shared }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Always dark, at the user's wish (2026-11-07): the desk too, not only the device. Tests may still draw light
        // pictures with --appearance light, and the recorder's pictures self-test switches by itself.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        studio.makeWindow()
        // A test that asks for the presets gets them at once. Otherwise Bluetooth starts with the app once a device
        // was connected here before, so the amp is found whichever area shows; on a first launch it waits for
        // Presets or the tuner, where the permission question makes sense. Test libraries keep to the old way, so
        // pictures never reach for a real amp. "Disconnect" still holds until the next launch.
        if PresetsHost.isRequestedAtLaunch {
            studio.area = .presets
        } else if !StudioLaunch.isTestLibrary, studio.presets.startsLinkAtLaunch {
            studio.presets.startLinkOnce()
        }
        // First, so that a message of the recorder's start, such as a repaired take, replaces it and is not hidden.
        if let message = StudioLaunch.takeoverMessage { studio.recorder.inform(message) }
        // As in Spark Recorder: recovery of an interrupted take, then the window, then the self-test.
        studio.recorder.applicationDidFinishLaunching(notification)
        MenuDump.startIfRequested(studio)
        LevelRun.startIfRequested(studio)
    }

    /// A click on the Dock icon brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { studio.showWindow() }
        return true
    }

    /// As in Spark Recorder: a running recording continues after the window closed, and the Dock shows REC.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !studio.recorder.isRecording
    }

    /// The amp's own tuner mutes the amp: it is switched off before the app ends.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard studio.presets.ampTunerMayBeOn else { return .terminateNow }
        // ⌘Q must always end the app: whatever the amp does, the reply comes after 2 seconds at the latest.
        isQuitting = true
        Task { @MainActor in
            await studio.presets.switchAmpTunerOff()
            replyToQuit()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            replyToQuit()
        }
        return .terminateLater
    }

    private var isQuitting = false

    private func replyToQuit() {
        guard isQuitting else { return }
        isQuitting = false
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        studio.recorder.applicationWillTerminate(notification)
    }
}

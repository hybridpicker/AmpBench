import AmpText
import SparkDesign
import SparkMetronomeUI
import SparkPresetsUI
import SparkRecorderUI
import SparkTunerUI
import SwiftUI

/// The deck on top, fixed, and the area chosen in the toolbar below it.
struct StudioWindowView: View {
    /// The recorder's width with its deck; the presets' 900 fit inside.
    static let minimumWidth: CGFloat = 1120
    /// Deck 122 plus the presets' 598 (they asked for 600 and fit 598), the recorder's library gets 31 more than before.
    static let minimumHeight: CGFloat = 720

    @ObservedObject var studio: Studio
    @ObservedObject var presets: PresetsHost

    var body: some View {
        studio.recorder.presentations(on: AnyView(layout))
            .sheet(isPresented: $studio.showsShortcuts) {
                StudioShortcutsSheet { studio.showsShortcuts = false }
            }
    }

    private var layout: some View {
        VStack(spacing: 0) {
            studio.recorder.deck
                .environment(\.deckBluetooth, bluetooth)
            Group {
                switch studio.area {
                case .recording:
                    studio.recorder.workspace
                        .overlay(alignment: .top) { messages(bluetooth: true, recorder: false) }
                case .presets:
                    presets.content
                        // The recorder's messages, such as "No Spark" after R, are seen here too. Bluetooth's hint
                        // is the presets' own, over their editor.
                        .overlay(alignment: .top) { messages(bluetooth: false, recorder: true) }
                case .tuner:
                    studio.tuner.content
                        .overlay(alignment: .top) { messages(bluetooth: true, recorder: true) }
                case .metronome:
                    studio.metronome.content
                        .overlay(alignment: .top) { messages(bluetooth: false, recorder: true) }
                case .timing:
                    studio.recorder.timing
                        .overlay(alignment: .top) { messages(bluetooth: false, recorder: true) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: Self.minimumWidth, maxWidth: .infinity, minHeight: Self.minimumHeight, maxHeight: .infinity)
        .toolbar {
            // macOS 26 puts a glass capsule of its own around toolbar items; the tabs bring their own bar.
            if #available(macOS 26, *) {
                ToolbarItem(placement: .principal) { areaTabs }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .principal) { areaTabs }
            }
        }
    }

    private var areaTabs: some View {
        SegmentTabs(tr("Area"), selection: Binding(get: { studio.area }, set: { studio.show($0) }),
                    options: StudioArea.allCases.map { ($0, $0.title) })
            .fixedSize()
            .help(StudioArea.allCases.map { "\($0.title) ⇧⌘\($0.digit)" }.joined(separator: ", "))
    }

    /// Bluetooth's hint on top, then the recorder's messages where the recorder does not show them itself.
    private func messages(bluetooth: Bool, recorder: Bool) -> some View {
        VStack(spacing: 6) {
            if bluetooth { presets.bluetoothHint }
            if recorder { studio.recorder.banner }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private var bluetooth: DeckBluetooth {
        let state: DeckBluetooth.State = switch presets.connection {
        case .connected: .connected
        case .busy: .busy
        case .off: .off
        case .unavailable: .unavailable
        }
        return DeckBluetooth(state: state, detail: presets.connectionText) { [presets] in presets.toggleConnection() }
    }
}

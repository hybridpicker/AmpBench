import AmpText
import SparkCore
import SparkDesign
import SwiftUI

/// The area "Timing": one dark front, like the tuner and the metronome. On top the last note on a scale from ahead to
/// behind the click and the mean of the last notes, below them every note in turn, at the bottom everything that is
/// set for it: tempo, grid, click and calibration. Placement is shown, never judged: behind the click may be meant.
struct LiveTimingView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var timing: LiveTimingModel
    @EnvironmentObject private var calibration: CalibrationModel

    var body: some View {
        VStack(spacing: 12) {
            Faceplate(radius: Theme.Radius.panel) {
                VStack(spacing: 0) {
                    VStack(spacing: 10) {
                        HStack(alignment: .top, spacing: 12) {
                            lastNote
                            average
                        }
                        .frame(height: 176)
                        NoteTrail(notes: timing.reading.notes)
                        HStack(spacing: 14) {
                            CountLamps(beatsPerBar: model.metronome.beatsPerBar, isRunning: timing.isActive)
                            Text(status)
                                .font(Theme.Fonts.mono(12, weight: .semibold))
                                .foregroundStyle(Theme.device.amber)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 32)
                    }
                    .padding(16)
                    EngravedDivider(.horizontal, inset: 0)
                    controls
                        .padding(.vertical, 12)
                        .padding(.horizontal, 14)
                }
            }
            .frame(maxWidth: 1060)
            Text(caption)
                .font(.callout)
                .foregroundStyle(timing.problem == nil ? .secondary : Theme.device.amberHot.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 820)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Displays

    private var lastNote: some View {
        let note = timing.reading.notes.last
        return Display(padding: EdgeInsets(top: 10, leading: 16, bottom: 8, trailing: 16)) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    PanelLabel(tr("Last note"), color: Theme.device.amberDim.color)
                    Spacer()
                    Text(note.map { TimingWords.side($0.offset) } ?? "")
                        .font(Theme.Fonts.mono(15, weight: .semibold))
                        .foregroundStyle(Theme.device.amberDim)
                    Text(note.map { TimingWords.whole($0.offset) } ?? "–")
                        .font(Theme.Fonts.mono(40, weight: .semibold))
                        .foregroundStyle(Theme.device.amber)
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(minWidth: 170, alignment: .trailing)
                }
                OffsetScale(notes: timing.reading.notes, placement: timing.reading.placement)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Last note"))
        .accessibilityValue(note.map { "\(TimingWords.whole($0.offset)), \(TimingWords.side($0.offset))" } ?? tr("none yet"))
    }

    private var averaged: Int {
        let count = timing.reading.notes.count
        return count == 0 ? LiveTiming.averaged : min(count, LiveTiming.averaged)
    }

    /// The last notes together while playing, all of them after the stop.
    private var average: some View {
        let review = timing.outcome?.review
        let placement = review?.placement ?? timing.reading.placement
        let spread = review?.spread ?? timing.reading.spread
        let swing = review.map(\.swing) ?? timing.reading.swing
        return Display(padding: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)) {
            VStack(alignment: .leading, spacing: 3) {
                PanelLabel(review.map { tr("All %d notes", $0.counted) } ?? tr("Last %d notes", averaged),
                           color: Theme.device.amberDim.color)
                Text(placement.map(TimingWords.exact) ?? "–")
                    .font(Theme.Fonts.mono(30, weight: .semibold))
                    .foregroundStyle(Theme.device.amber)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(placement.map(TimingWords.side) ?? tr("Placement"))
                    .font(Theme.Fonts.mono(12))
                    .foregroundStyle(Theme.device.amberDim)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("Spread"))
                        .foregroundStyle(Theme.device.amberDim)
                    Spacer()
                    Text(spread.map { tr("%.1f ms", $0 * 1000) } ?? "–")
                        .foregroundStyle(Theme.device.amber)
                        .monospacedDigit()
                }
                if timing.resolution == .swing {
                    HStack(alignment: .firstTextBaseline) {
                        Text(tr("Swing"))
                            .foregroundStyle(Theme.device.amberDim)
                        Spacer()
                        Text(swing.map { "\(Int(($0 * 100).rounded())) %" } ?? "–")
                            .foregroundStyle(Theme.device.amber)
                            .monospacedDigit()
                    }
                }
            }
            .font(Theme.Fonts.mono(13, weight: .semibold))
            .frame(width: 210, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .combine)
        .help(tr("Placement is where you sit against the click, spread how evenly you play. A small spread is good timing, also behind the click."))
    }

    // MARK: Words

    private var status: String {
        if calibration.isRunning { return tr("Listening to the clicks. Keep still for a moment …") }
        switch timing.phase {
        case .starting: return tr("Opening the amp and the click …")
        case .running: return playing
        case .idle:
            if timing.isReviewing { return tr("Reviewing the timing …") }
            switch timing.outcome {
            case .review(let review):
                return ([TimingReview.accuracyText(review.accuracy), review.resolution.notes(review.counted)]
                    + [review.details].compactMap { $0 }).joined(separator: " · ")
            case .noReview(let reason): return reason.text
            case nil: return ready
            }
        }
    }

    private var playing: String {
        let reading = timing.reading
        if reading.silence < 0, reading.notes.isEmpty { return tr("Count-in: play from the next “1” on.") }
        if reading.isOffTheGrid {
            return tr("Many notes lie between the grid points. Is “%@” what you play?", timing.resolution.name)
        }
        if reading.silence >= 4 {
            return reading.notes.isEmpty ? tr("No note heard yet. Is the guitar's volume up?") : tr("Play on, or stop for the result.")
        }
        if timing.resolution == .swing, reading.swing == nil, !reading.notes.isEmpty {
            return tr("Finding your swing: so far the beats count.")
        }
        return tr("Left is ahead of the click, right is behind it.")
    }

    private var ready: String {
        switch model.practiceReadiness {
        case .ready(let accuracy): return tr("Ready. %@.", TimingReview.accuracyText(accuracy))
        case .toCalibrate: return tr("First eight clicks for the microphone, then a bar of count-in.")
        case .toSetUp: return tr("The click has to be set up once for this amp and these speakers.")
        case .blocked(let reason): return reason
        }
    }

    private var caption: String {
        if let problem = timing.problem { return problem }
        return tr("Every note shows a moment after you played it: a single note by its start, a chord by the middle of its strum. Nothing is recorded; R records a take as everywhere.")
    }

    // MARK: Controls

    private var controls: some View {
        HStack(alignment: .top, spacing: 16) {
            module(tr("Tempo")) {
                HStack(spacing: 6) {
                    DisplayStepper(tr("Tempo"), value: Binding(get: { model.metronome.bpm },
                                                           set: { value in model.updateMetronome { $0.bpm = value } }),
                                   in: MetronomeSettings.bpmRange, step: 1, text: "\(Int(model.metronome.bpm))", unit: "BPM", size: 20,
                                   spokenValue: tr("%d beats per minute", Int(model.metronome.bpm)))
                    Button(tr("Tap"), action: model.tap)
                        .buttonStyle(.hardwareKey(keycap: "⌘T", size: .small))
                        .fixedSize()
                        .help(tr("Tap in the tempo (⌘T)"))
                }
                HStack(spacing: 6) {
                    mainKey
                    if !timing.isActive, !calibration.isRunning, case .toCalibrate(let cable?) = model.practiceReadiness {
                        Button(tr("Without")) { timing.start() }
                            .buttonStyle(.hardwareKey())
                            .fixedSize()
                            .help(tr("Start without calibrating, by the measurement with the cable (±%.1f ms). The way from the speakers to you is not counted then.", cable * 1000))
                            .accessibilityLabel(tr("Start without calibrating"))
                    }
                }
            }
            EngravedDivider()
            module(tr("What you play")) {
                SegmentTabs(tr("Grid"), selection: Binding(get: { timing.resolution }, set: { timing.choose($0) }),
                            options: [(.quarters, "♩"), (.eighths, "♪♪"), (.swing, tr("Swing")), (.triplets, "3"), (.sixteenths, "16")])
                    .fixedSize()
                    .help(tr("Quarters, eighths, swing eighths, triplets or sixteenths: the notes are matched to these"))
                HStack(spacing: 8) {
                    DevicePopup(tr("Time signature"), selection: Binding(get: { model.metronome.beatsPerBar },
                                                                         set: { value in model.updateMetronome { $0.beatsPerBar = value } }),
                                options: [2, 3, 4, 5, 6, 7, 9, 12].map { ($0, "\($0)/4") })
                        .frame(width: 64)
                    PanelLabel(timing.resolution.name, isAccessible: true).fixedSize()
                }
            }
            EngravedDivider()
            module(tr("Click")) {
                HStack(spacing: 8) {
                    DeviceToggle(tr("Click only on 2 and 4"), isOn: Binding(get: { model.metronome.backbeatOnly },
                                                                            set: { on in model.updateMetronome { $0.backbeatOnly = on } }))
                        .disabled(!MetronomeSettings.hasBackbeat(beatsPerBar: model.metronome.beatsPerBar))
                    PanelLabel(tr("Only on 2 and 4"))
                }
                .frame(height: 24)
                HStack(spacing: 6) {
                    PanelLabel(tr("Volume"), size: 8.5)
                    DeviceSlider(tr("Volume"), value: Binding(get: { Double(model.metronome.volume) },
                                                              set: { value in model.updateMetronome { $0.volume = Float(value) } }),
                                 in: 0...1, step: 0.05, valueText: "\(Int(model.metronome.volume * 100)) %")
                        .frame(width: 120)
                }
                .frame(height: 24)
            }
            EngravedDivider()
            module(tr("Calibration")) {
                HStack(spacing: 6) {
                    CalibrationKey()
                    Button(tr("Set up …"), action: timing.setUp)
                        .buttonStyle(.hardwareKey(size: .small))
                        .fixedSize()
                        .disabled(!model.canCalibrate || timing.isActive)
                        .help(tr("Distances, clicks and strums: once per amp and speakers"))
                }
                Text(CalibrationText.state(model.calibrationState))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.device.labelDim)
                    .monospacedDigit()
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 230, alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .disabled(model.phase != .idle)
    }

    private var mainKey: some View {
        let readiness = model.practiceReadiness
        let title: String
        if timing.isActive {
            title = tr("Stop")
        } else if calibration.isRunning {
            title = tr("Cancel")
        } else {
            switch readiness {
            case .ready, .blocked: title = tr("Start")
            case .toCalibrate: title = tr("Calibrate and start")
            case .toSetUp: title = tr("Set up …")
            }
        }
        var isBlocked = false
        if case .blocked = readiness, !timing.isActive, !calibration.isRunning { isBlocked = true }
        return Button(title, action: timing.toggle)
            .buttonStyle(.hardwareKey(timing.isActive ? .on : .primary, keycap: tr("Space")))
            .fixedSize()
            .disabled(isBlocked)
            .help(tr("Start or stop the click and the listening (Space)"))
    }

    private func module<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelLabel(title)
            content()
        }
    }
}

/// Offsets in words and numbers.
enum TimingWords {
    /// Up to this far from the click a note is on it, for the word beside the number.
    static let onTheClick = 0.010

    static func side(_ offset: Double) -> String {
        abs(offset) <= onTheClick ? tr("on the click") : offset < 0 ? tr("ahead") : tr("behind")
    }

    static func whole(_ offset: Double) -> String {
        let rounded = Int((offset * 1000).rounded())
        return rounded == 0 ? tr("0 ms") : tr("%+d ms", rounded)
    }

    static func exact(_ offset: Double) -> String { tr("%+.1f ms", offset * 1000) }
}

/// From 60 ms ahead of the click to 60 ms behind it: the last note as a needle, the ones before it fading, and a mark
/// for the placement.
private struct OffsetScale: View {
    let notes: [LiveTiming.Note]
    let placement: Double?

    static let range = 0.060

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 20, baseline = size.height - 20
            func x(_ offset: Double) -> CGFloat {
                let clamped = min(max(offset, -Self.range), Self.range)
                return inset + CGFloat((clamped + Self.range) / (2 * Self.range)) * (size.width - 2 * inset)
            }
            // What counts as on the click.
            let zone = CGRect(x: x(-TimingWords.onTheClick), y: 4, width: x(TimingWords.onTheClick) - x(-TimingWords.onTheClick),
                              height: baseline - 4)
            context.fill(Path(roundedRect: zone, cornerRadius: 2), with: .color(Theme.device.on.color.opacity(0.13)))
            for step in -6...6 {
                let place = x(Double(step) * 0.010)
                let height: CGFloat = step == 0 ? baseline - 4 : step % 2 == 0 ? 14 : 8
                context.stroke(line(place, from: baseline - height, to: baseline),
                               with: .color((step == 0 ? Theme.device.amber : Theme.device.amberDim).color.opacity(step == 0 ? 0.8 : 0.7)),
                               lineWidth: step == 0 ? 1.5 : 1)
                if step % 2 == 0 {
                    context.draw(Text(step == 0 ? "0" : step < 0 ? "−\(-step * 10)" : "+\(step * 10)").font(Theme.Fonts.mono(9.5))
                        .foregroundStyle(Theme.device.amberDim), at: CGPoint(x: place, y: baseline + 11))
                }
            }
            if let placement {
                let place = x(placement)
                let mark = Path { path in
                    path.move(to: CGPoint(x: place, y: 13))
                    path.addLine(to: CGPoint(x: place - 7, y: 3))
                    path.addLine(to: CGPoint(x: place + 7, y: 3))
                    path.closeSubpath()
                }
                context.fill(mark, with: .color(Theme.device.amberHot.color))
            }
            for (age, note) in notes.suffix(9).dropLast().reversed().enumerated() {
                context.stroke(line(x(note.offset), from: 22, to: baseline - 4),
                               with: .color(Theme.device.amber.color.opacity(0.42 - Double(age) * 0.045)), lineWidth: 2)
            }
            if let last = notes.last {
                var glow = context
                glow.addFilter(.shadow(color: Theme.device.amber.color.opacity(0.8), radius: 4))
                glow.stroke(line(x(last.offset), from: 18, to: baseline), with: .color(Theme.device.amber.color),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                if abs(last.offset) > Self.range {
                    let way: CGFloat = last.offset > 0 ? 1 : -1
                    let arrow = Path { path in
                        path.move(to: CGPoint(x: x(last.offset) + way * 6, y: 24))
                        path.addLine(to: CGPoint(x: x(last.offset) + way * 14, y: 30))
                        path.addLine(to: CGPoint(x: x(last.offset) + way * 6, y: 36))
                    }
                    context.stroke(arrow, with: .color(Theme.device.amber.color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            context.draw(Text(tr("ahead")).font(Theme.Fonts.mono(11, weight: .semibold)).foregroundStyle(Theme.device.amberDim),
                         at: CGPoint(x: 4, y: 8), anchor: .leading)
            context.draw(Text(tr("behind")).font(Theme.Fonts.mono(11, weight: .semibold)).foregroundStyle(Theme.device.amberDim),
                         at: CGPoint(x: size.width - 4, y: 8), anchor: .trailing)
        }
        .frame(maxHeight: .infinity)
    }

    private func line(_ x: CGFloat, from: CGFloat, to: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: x, y: from))
            path.addLine(to: CGPoint(x: x, y: to))
        }
    }
}

/// The last notes in turn from left to right, the click as the line in the middle: above it ahead, below it behind.
private struct NoteTrail: View {
    let notes: [LiveTiming.Note]

    var body: some View {
        Canvas { context, size in
            let range = OffsetScale.range, left: CGFloat = 74, right: CGFloat = 14
            func y(_ offset: Double) -> CGFloat {
                size.height / 2 + CGFloat(min(max(offset, -range), range) / range) * (size.height / 2 - 9)
            }
            let zone = CGRect(x: left, y: y(-TimingWords.onTheClick), width: size.width - left - right,
                              height: y(TimingWords.onTheClick) - y(-TimingWords.onTheClick))
            context.fill(Path(zone), with: .color(Theme.device.on.color.opacity(0.10)))
            var click = Path()
            click.move(to: CGPoint(x: left, y: size.height / 2))
            click.addLine(to: CGPoint(x: size.width - right, y: size.height / 2))
            context.stroke(click, with: .color(Theme.device.amber.color.opacity(0.6)), lineWidth: 1)
            for (word, place) in [(tr("ahead"), y(-0.040)), (tr("Click"), size.height / 2), (tr("behind"), y(0.040))] {
                context.draw(Text(word).font(Theme.Fonts.mono(10, weight: .semibold)).foregroundStyle(Theme.device.amberDim),
                             at: CGPoint(x: 12, y: place), anchor: .leading)
            }
            let step = (size.width - left - right) / CGFloat(LiveTiming.shown)
            for (index, note) in notes.enumerated() {
                let place = left + step * (CGFloat(index) + 0.5)
                var stem = Path()
                stem.move(to: CGPoint(x: place, y: size.height / 2))
                stem.addLine(to: CGPoint(x: place, y: y(note.offset)))
                context.stroke(stem, with: .color(Theme.device.amberDim.color.opacity(0.7)), lineWidth: 1.5)
                let isLast = index == notes.count - 1, radius: CGFloat = isLast ? 5 : 3.5
                let dot = Path(ellipseIn: CGRect(x: place - radius, y: y(note.offset) - radius, width: 2 * radius, height: 2 * radius))
                // Off the scale: only its ring, at the edge.
                if abs(note.offset) > range {
                    context.stroke(dot, with: .color(Theme.device.amber.color), lineWidth: 1.5)
                } else {
                    context.fill(dot, with: .color((isLast ? Theme.device.amberHot : Theme.device.amber).color))
                }
            }
        }
        .frame(height: 104)
        .background(DisplayGlass())
        .accessibilityElement()
        .accessibilityLabel(tr("The last notes"))
        .accessibilityValue(notes.suffix(4).map { TimingWords.whole($0.offset) }.joined(separator: ", "))
    }
}

/// The beats of the bar as the click plays them.
private struct CountLamps: View {
    @EnvironmentObject private var meter: MeterState
    let beatsPerBar: Int
    let isRunning: Bool

    var body: some View {
        let current = isRunning && meter.beat > 0 ? Int((meter.beat - 1) % UInt64(max(beatsPerBar, 1))) : -1
        HStack(spacing: 7) {
            ForEach(0..<max(beatsPerBar, 1), id: \.self) { beat in
                LampDot(tone: beat == 0 ? .hot : .amber, isOn: beat == current, size: 12)
            }
        }
        .accessibilityHidden(true)
    }
}

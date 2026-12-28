import AmpText
import SparkCore
import SparkDesign
import SwiftUI

/// The area "Timing": one dark front, like the tuner and the metronome. On top where the player tends to lie, on a scale
/// from behind to ahead of the click, and how much that varies; below them how the tendency went; at the bottom everything
/// that is set for it: tempo, grid, click and calibration. Single notes do not show: they jump about, and what counts for
/// practising is where they tend to. Placement is shown, never judged: behind the click may be meant.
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
                            tendencyDisplay
                            variationDisplay
                        }
                        .frame(height: 176)
                        TendencyTrail(tendencies: timing.reading.tendencies)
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

    /// Of the last notes while playing, of all of them after the stop.
    private var tendency: LiveTiming.Tendency? {
        guard let review = timing.outcome?.review else { return timing.reading.tendency }
        return LiveTiming.Tendency(review.onsets.filter(\.isCounted).compactMap(\.offset))
    }

    private var counted: String {
        if let review = timing.outcome?.review { return tr("All %d notes", review.counted) }
        let count = timing.reading.notes.count
        return tr("Last %d notes", count < LiveTiming.fewest ? LiveTiming.averaged : min(count, LiveTiming.averaged))
    }

    private var tendencyDisplay: some View {
        let tendency = tendency
        return Display(padding: EdgeInsets(top: 10, leading: 16, bottom: 8, trailing: 16)) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    PanelLabel(tr("Your tendency"), color: Theme.device.amberDim.color)
                    Spacer()
                    Text(tendency.map { TimingWords.distance($0.offset) } ?? "–")
                        .font(Theme.Fonts.mono(40, weight: .semibold))
                        .foregroundStyle(Theme.device.amber)
                        .monospacedDigit()
                        .lineLimit(1)
                    if let tendency {
                        // As wide as the longer side, so the number stays in place when the side changes.
                        Text(TimingWords.side(tendency.offset))
                            .font(Theme.Fonts.mono(22, weight: .semibold))
                            .foregroundStyle(Theme.device.amber)
                            .lineLimit(1)
                            .frame(minWidth: 108, alignment: .leading)
                    }
                }
                TendencyScale(tendency: tendency)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Your tendency"))
        .accessibilityValue(tendency.map { TimingWords.whole($0.offset) } ?? tr("none yet"))
        .help(tr("The middle one of your notes: as many lie before it as after it. Single slips hardly move it."))
    }

    private var variationDisplay: some View {
        let tendency = tendency
        let swing = timing.outcome?.review.map(\.swing) ?? timing.reading.swing
        return Display(padding: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)) {
            VStack(alignment: .leading, spacing: 3) {
                PanelLabel(tr("Variation"), color: Theme.device.amberDim.color)
                Text(tendency.map { tr("±%d ms", Int(($0.variation * 1000).rounded())) } ?? "–")
                    .font(Theme.Fonts.mono(30, weight: .semibold))
                    .foregroundStyle(Theme.device.amber)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(tendency.map { tr("Half of your notes: %@ to %@", TimingWords.whole($0.half.upperBound), TimingWords.whole($0.half.lowerBound)) } ?? "")
                    .font(Theme.Fonts.mono(11))
                    .foregroundStyle(Theme.device.amberDim)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if timing.resolution == .swing || timing.resolution == .mixed && swing != nil {
                    HStack(alignment: .firstTextBaseline) {
                        Text(tr("Swing"))
                            .foregroundStyle(Theme.device.amberDim)
                        Spacer()
                        Text(swing.map { "\(Int(($0 * 100).rounded())) %" } ?? "–")
                            .foregroundStyle(Theme.device.amber)
                            .monospacedDigit()
                    }
                }
                Text(counted)
                    .foregroundStyle(Theme.device.amberDim)
                    .monospacedDigit()
            }
            .font(Theme.Fonts.mono(12, weight: .semibold))
            .frame(width: 210, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .combine)
        .help(tr("The tendency is where you sit against the click, the variation how evenly you play. A small variation is good timing, also behind the click."))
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
        if reading.areFeelsTooClose {
            return tr("Too fast or too uneven to tell shuffle from sixteenths: only the beats count.")
        }
        if reading.isOffTheGrid {
            return tr("Many notes lie between the grid points. Is “%@” what you play?", timing.resolution.name)
        }
        if reading.silence >= 4 {
            return reading.notes.isEmpty ? tr("No note heard yet. Is the guitar's volume up?") : tr("Play on, or stop for the result.")
        }
        if reading.tendency == nil { return tr("Your tendency shows after %d notes.", LiveTiming.fewest) }
        if reading.isFindingSwing {
            return tr("Finding your swing: so far the beats count.")
        }
        return tr("Left is behind the click, right is ahead of it, green is on it.")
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
        return tr("The tendency of your last notes, not every single one: a single note counts by its start, a chord by the middle of its strum. Nothing is recorded; R records a take as everywhere.")
    }

    // MARK: Controls

    private var controls: some View {
        // Just narrow enough for the widest keys, in German before the calibration.
        HStack(alignment: .top, spacing: 12) {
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
                            options: [(.quarters, "♩"), (.eighths, "♪♪"), (.swing, tr("Swing")), (.triplets, "3"), (.sixteenths, "16"),
                                      (.mixed, tr("Mix"))])
                    .fixedSize()
                    .help(tr("Quarters, eighths, swing eighths, triplets or sixteenths: the notes are matched to these. Mix takes them all in turn, straight and shuffle, and finds out beat by beat what you play."))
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
                        .frame(width: 100)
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

/// Offsets as this area says them: how far and to which side, never with a sign. Behind lies on the left here, so a plus
/// for behind would point against the needle.
enum TimingWords {
    /// Up to this far from the click a note is on it: the green field.
    static let onTheClick = 0.010

    private static func milliseconds(_ offset: Double) -> Int { Int((offset * 1000).rounded()) }

    static func distance(_ offset: Double) -> String { tr("%d ms", abs(milliseconds(offset))) }

    /// The side the number is on, so the two never disagree.
    static func side(_ offset: Double) -> String {
        let rounded = milliseconds(offset)
        return rounded == 0 ? tr("on the click") : rounded < 0 ? tr("ahead") : tr("behind")
    }

    static func whole(_ offset: Double) -> String { "\(distance(offset)) \(side(offset))" }
}

/// From 60 ms behind the click on the left to 60 ms ahead of it on the right (the owner's choice): the tendency as a needle, and half of the notes as the field around it.
private struct TendencyScale: View {
    let tendency: LiveTiming.Tendency?

    static let range = 0.060

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 20, baseline = size.height - 20
            func x(_ offset: Double) -> CGFloat {
                let clamped = min(max(offset, -Self.range), Self.range)
                return inset + CGFloat((Self.range - clamped) / (2 * Self.range)) * (size.width - 2 * inset)
            }
            // What counts as on the click.
            let zone = CGRect(x: x(TimingWords.onTheClick), y: 4, width: x(-TimingWords.onTheClick) - x(TimingWords.onTheClick),
                              height: baseline - 4)
            context.fill(Path(roundedRect: zone, cornerRadius: 2), with: .color(Theme.device.on.color.opacity(0.13)))
            for step in -6...6 {
                let place = x(Double(step) * 0.010)
                let height: CGFloat = step == 0 ? baseline - 4 : step % 2 == 0 ? 14 : 8
                context.stroke(line(place, from: baseline - height, to: baseline),
                               with: .color((step == 0 ? Theme.device.amber : Theme.device.amberDim).color.opacity(step == 0 ? 0.8 : 0.7)),
                               lineWidth: step == 0 ? 1.5 : 1)
                if step % 2 == 0 {
                    context.draw(Text("\(abs(step) * 10)").font(Theme.Fonts.mono(9.5))
                        .foregroundStyle(Theme.device.amberDim), at: CGPoint(x: place, y: baseline + 11))
                }
            }
            if let tendency {
                let from = x(tendency.half.upperBound), to = x(tendency.half.lowerBound)
                let half = CGRect(x: from, y: baseline * 0.45, width: max(to - from, 4), height: baseline * 0.4)
                context.fill(Path(roundedRect: half, cornerRadius: 4), with: .color(Theme.device.amber.color.opacity(0.28)))
                let place = x(tendency.offset)
                var glow = context
                glow.addFilter(.shadow(color: Theme.device.amber.color.opacity(0.8), radius: 4))
                glow.stroke(line(place, from: 18, to: baseline), with: .color(Theme.device.amber.color),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                if abs(tendency.offset) > Self.range {
                    let way: CGFloat = tendency.offset > 0 ? -1 : 1
                    let arrow = Path { path in
                        path.move(to: CGPoint(x: place + way * 6, y: 24))
                        path.addLine(to: CGPoint(x: place + way * 14, y: 30))
                        path.addLine(to: CGPoint(x: place + way * 6, y: 36))
                    }
                    context.stroke(arrow, with: .color(Theme.device.amber.color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            context.draw(Text(tr("behind")).font(Theme.Fonts.mono(11, weight: .semibold)).foregroundStyle(Theme.device.amberDim),
                         at: CGPoint(x: 4, y: 8), anchor: .leading)
            context.draw(Text(tr("ahead")).font(Theme.Fonts.mono(11, weight: .semibold)).foregroundStyle(Theme.device.amberDim),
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

/// How the tendency went over the last notes, from left to right, the click as the line in the middle: above it ahead,
/// below it behind. The field around the line is half of the notes.
private struct TendencyTrail: View {
    let tendencies: [LiveTiming.Tendency]

    /// Narrower than the scale above, so a drift of a few milliseconds shows.
    private static let range = 0.040

    var body: some View {
        Canvas { context, size in
            let range = Self.range, left: CGFloat = 74, right: CGFloat = 14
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
            for (word, place) in [(tr("ahead"), y(-range * 2 / 3)), (tr("Click"), size.height / 2), (tr("behind"), y(range * 2 / 3))] {
                context.draw(Text(word).font(Theme.Fonts.mono(10, weight: .semibold)).foregroundStyle(Theme.device.amberDim),
                             at: CGPoint(x: 12, y: place), anchor: .leading)
            }
            guard let last = tendencies.last else { return }
            let step = (size.width - left - right) / CGFloat(LiveTiming.shown)
            func x(_ index: Int) -> CGFloat { left + step * (CGFloat(index) + 0.5) }
            func points(_ value: (LiveTiming.Tendency) -> Double) -> [CGPoint] {
                tendencies.enumerated().map { CGPoint(x: x($0.offset), y: y(value($0.element))) }
            }
            var half = Path()
            half.addLines(points(\.half.lowerBound) + points(\.half.upperBound).reversed())
            half.closeSubpath()
            context.fill(half, with: .color(Theme.device.amber.color.opacity(0.18)))
            var way = Path()
            way.addLines(points(\.offset))
            context.stroke(way, with: .color(Theme.device.amber.color),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            let end = CGPoint(x: x(tendencies.count - 1), y: y(last.offset))
            context.fill(Path(ellipseIn: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10)),
                         with: .color(Theme.device.amberHot.color))
        }
        .frame(height: 104)
        .background(DisplayGlass())
        .accessibilityElement()
        .accessibilityLabel(tr("How your tendency went"))
        .accessibilityValue(tendencies.suffix(4).map { TimingWords.whole($0.offset) }.joined(separator: ", "))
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

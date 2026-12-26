import AmpText
import SparkCore
import SparkDesign
import SwiftUI

/// The key for the calibration before a session, lit while the calibration fits what is connected.
struct CalibrationKey: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var calibration: CalibrationModel

    private var isCalibrated: Bool {
        if case .calibrated? = model.calibrationState { return true }
        return false
    }

    var body: some View {
        Button {
            if calibration.isRunning { calibration.cancel() } else { model.calibrate() }
        } label: {
            HStack(spacing: 4) {
                LampDot(isOn: isCalibrated || calibration.isRunning, size: 6)
                Text(calibration.isRunning ? tr("Listening …") : tr("Calibrate"))
            }
        }
        .buttonStyle(.hardwareKey(size: .small))
        .fixedSize()
        .disabled(!calibration.isRunning && !model.canCalibrate)
        .help(calibration.isRunning ? tr("Stops listening") : CalibrationText.state(model.calibrationState))
        .accessibilityLabel(calibration.isRunning ? tr("Stop the calibration") : tr("Calibrate the click through the microphone"))
        .accessibilityValue(isCalibrated ? tr("calibrated") : tr("not calibrated"))
    }
}

enum CalibrationText {
    /// One line on whether takes rest on the calibration, and what to do if not.
    static func state(_ state: ClickCalibrations.State?) -> String {
        switch state {
        case nil:
            return tr("For the calibration a Spark has to be on USB, and the click has to go to wired speakers.")
        case .notSetUp:
            return tr("Not set up for these devices yet: once, about two minutes.")
        case .notCalibrated:
            return tr("Set up. Calibrate before a session: a few seconds, without a cable.")
        case .calibrated(let result):
            let time = result.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Texts.locale))
            return tr("Calibrated at %@, good to ±%.1f ms. New takes rest on it.", time, result.accuracy * 1000)
        case .refused(let refusal):
            return refusal.text
        }
    }
}

/// The calibration in the metronome's settings: its state, and the way to its set-up.
struct CalibrationDetails: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var calibration: CalibrationModel

    var body: some View {
        Text(CalibrationText.state(model.calibrationState))
            .font(.callout)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
        Button(tr("Set up the calibration …")) {
            calibration.problem = nil
            calibration.showSetup = true
        }
        .disabled(!model.canCalibrate)
    }
}

/// Distances, clicks and strums: once per amp, microphone and speakers.
struct CalibrationSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var calibration: CalibrationModel
    @State private var distances = MicCalibration.Distances()
    @State private var stringsToMic = MicCalibration.Strums.closeToMic
    @State private var strumAgain = false

    private var storedStrums: MicCalibration.Strums? {
        model.calibrationDevices.flatMap { calibration.stored.strums(amp: $0.amp.uid, mic: $0.mic.uid) }
    }

    private var needsStrums: Bool { storedStrums == nil || strumAgain }

    var body: some View {
        SheetPanel(tr("Set up the click calibration")) {
            Text(tr("AmpBench plays eight clicks through “%@” and hears in the Mac's microphone how late they come. Then it hears your strums in the microphone and in “%@”. From both it knows where a note played on the click belongs, without a cable.",
                    model.clickOutput?.name ?? "–", model.selectedInput?.name ?? "–"))
                .fixedSize(horizontal: false, vertical: true)
            Text(tr("The microphone is open only meanwhile. Nothing it hears is saved."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Group {
                distance(tr("Speakers to the Mac"), $distances.speakerToMic)
                distance(tr("Your head to the speakers"), $distances.playerToSpeaker)
                if needsStrums { distance(tr("Strings to the Mac while strumming"), $stringsToMic) }
                Text(tr("Measure with a tape to within 5 cm: sound takes 1.5 ms for half a meter."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let storedStrums {
                    Toggle(tr("Measure the strums again (%d are stored)", storedStrums.count), isOn: $strumAgain)
                }
            }
            .disabled(calibration.isRunning)
            progress
            HStack {
                Spacer()
                Button(tr("Cancel"), role: .cancel) {
                    calibration.cancel()
                    calibration.showSetup = false
                }
                .keyboardShortcut(.cancelAction)
                Button(tr("Start")) {
                    model.setUpCalibration(distances: distances, stringsToMic: stringsToMic, keepingStrums: !needsStrums)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(needsStrums ? !model.canSetUpCalibration : !model.canCalibrate)
            }
        }
        .frame(width: 480)
        .onAppear {
            guard let devices = model.calibrationDevices else { return }
            distances = calibration.stored.distances(mic: devices.mic.uid, output: devices.output.uid) ?? distances
            stringsToMic = storedStrums?.stringsToMic ?? stringsToMic
        }
        .onDisappear { calibration.cancel() }
    }

    private func distance(_ title: String, _ meters: Binding<Double>) -> some View {
        Stepper(value: meters, in: MicCalibration.Distances.range, step: 0.05) {
            HStack {
                Text(title)
                Spacer()
                Text(tr("%d cm", Int((meters.wrappedValue * 100).rounded()))).monospacedDigit()
            }
        }
    }

    @ViewBuilder private var progress: some View {
        switch calibration.step {
        case .clicks:
            Label(tr("Listening to the clicks. Keep still for a moment …"), systemImage: "ear")
        case .strums(let progress):
            VStack(alignment: .leading, spacing: 6) {
                Label(tr("Now mute the strings with your left hand, hold the guitar close to the Mac and strum single hard strokes."),
                      systemImage: "guitars")
                    .fixedSize(horizontal: false, vertical: true)
                if progress.ampIsSilent {
                    Text(tr("Nothing comes from the amp. Is the guitar's volume up?"))
                        .foregroundStyle(.secondary)
                } else {
                    Text(strumText(progress))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        case nil:
            if let problem = calibration.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func strumText(_ progress: MicCalibrator.StrumProgress) -> String {
        guard let uncertainty = progress.uncertainty else {
            return tr("%d strums agree, at least %d are needed.", progress.agreeing, MicCalibration.Strums.fewest)
        }
        return tr("%d strums agree, good to ±%.1f ms. ±%.1f ms are needed.", progress.agreeing, uncertainty * 1000,
                  MicCalibration.Strums.goodEnough * 1000)
    }
}

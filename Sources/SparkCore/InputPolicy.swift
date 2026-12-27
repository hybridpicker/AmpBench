import Foundation
#if os(macOS)
import CoreAudio
#endif

/// Decides which devices may be opened as an input at all.
///
/// The capture engine checks this before it touches a device, so no feature can record from anything else. The app
/// only records from a Spark amp on USB. Without one, it records nothing and never falls back to the microphone.
public struct InputPolicy: Sendable {
    /// The private device the tests create and destroy to simulate a pulled cable.
    public static let testDeviceName = "SparkRecorder Test Device"

    private let rule: @Sendable (_ name: String, _ transport: UInt32, _ source: UInt32?) -> Bool
    /// False for a listener: the capture engine then refuses to write a file, whatever asks for one.
    public let mayRecord: Bool

    private init(mayRecord: Bool = true, rule: @escaping @Sendable (_ name: String, _ transport: UInt32, _ source: UInt32?) -> Bool) {
        self.mayRecord = mayRecord
        self.rule = rule
    }

    /// The same devices, but only to listen to.
    public var listening: InputPolicy { InputPolicy(mayRecord: false, rule: rule) }

    public func allows(name: String, transport: UInt32, source: UInt32? = nil) -> Bool {
        rule(name, transport, source)
    }

    public func allows(_ device: InputDevice) -> Bool {
        allows(name: device.name, transport: device.transport, source: device.dataSource)
    }

    /// A USB device with "Spark" in its name. The manufacturer cannot be used, because the Spark Mini reports its USB
    /// chip's maker instead of Positive Grid.
    public static let sparkOnly = usbDevices(named: ["spark"])

    /// A USB device whose name contains one of `parts`, ignoring case. AmpBench passes the USB audio names of its
    /// device profiles (SparkControl's `DeviceProfile.usbAudioNames`), each read from the device, never guessed.
    public static func usbDevices(named parts: [String]) -> InputPolicy {
        let parts = parts.filter { !$0.isEmpty }
        return InputPolicy { name, transport, _ in
            transport == kAudioDeviceTransportTypeUSB
                && parts.contains { name.range(of: $0, options: .caseInsensitive) != nil }
        }
    }

    /// Virtual test devices only, so tests can never hear a real input, not even the amp.
    public static let testDevices = InputPolicy { name, transport, _ in
        (transport == kAudioDeviceTransportTypeVirtual && name.contains("BlackHole")) || isTestAggregate(name, transport)
    }

    /// Only the test device that can come and go, standing in for a single amp.
    public static let testAggregateOnly = InputPolicy { name, transport, _ in
        isTestAggregate(name, transport)
    }

    /// Any device, for a listener that only reads, such as the tuner on an input that is not a Spark. Never used for
    /// recording: the recorder's engine always has `sparkOnly` or a test policy.
    public static let listenOnly = InputPolicy(mayRecord: false) { _, _, _ in true }

    /// The Mac's own microphone, for the click calibration. It hears the clicks and a few strums, and nothing of it is
    /// ever written. Speakers in the headphone socket can bring a second built-in input, the socket's microphone
    /// contact, which hears no room.
    public static let calibrationMicrophone = InputPolicy(mayRecord: false) { _, transport, source in
        transport == kAudioDeviceTransportTypeBuiltIn && (source == nil || source == InputDevice.internalMicrophone)
    }

    /// No device at all, standing in for "no amp connected".
    public static let nothing = InputPolicy { _, _, _ in false }

    private static func isTestAggregate(_ name: String, _ transport: UInt32) -> Bool {
        transport == kAudioDeviceTransportTypeAggregate && name == testDeviceName
    }
}

//
//  MotionSettingsPage.swift
//  3ds2apple
//
//  0.6.5 Settings -> Motion: the 2-axis tilt switch, source (CoreMotion device
//  motion or the app-only touch tilt pad), shaping (sensitivity, tilt limit,
//  deadzone, invert X/Y), recenter, and a read-only status / current tilt row.
//
//  The page lives inside SettingsView's NavigationStack and reuses the shared
//  Settings helpers/cards. The status and tilt rows refresh twice a second;
//  motion only samples while a game runs, so opening this page from the
//  in-game menu pauses play (tilt zero, status Waiting for game) - the live
//  values while playing are in AppLog at most once a second.
//
//  Enable/source changes call ROMSession.motionSettingsChanged() so the old
//  source stops, the tilt clears and the new source starts; shaping changes
//  only persist (the runtime reads AppSettings.motionTiltSettings on every
//  sample, so they apply on the next frame without restarting the sensor).
//  Reset All Settings removes the whole defaults domain and restores the
//  defaults on the next launch.
//
//  Two-axis tilt only: no yaw/heading, and no claim of in-game motion support.
//
import Combine
import SwiftUI

struct MotionSettingsPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var model: ROMSession

    @State private var snapshot = MotionStatusSnapshot()

    private let refreshTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        SettingsPageScaffold(title: "Motion") {
            Section {
                SettingsToggleRow(
                    title: "Enable motion tilt",
                    description: "Adds two-axis tilt (no yaw). Off by default; samples only while a game runs.",
                    isOn: enabledBinding
                )
                .accessibilityIdentifier("motion-enable")

                SettingsSegmentedRow(
                    title: "Tilt source",
                    description: "Device motion uses the device's motion sensors; Touch pad shows an app-only pad while a game runs.",
                    choices: MotionSource.allCases,
                    selection: sourceBinding,
                    label: { sourceLabel($0) }
                )
                .accessibilityIdentifier("motion-source")

                SettingsInfoRow(
                    title: "Status",
                    value: statusText,
                    description: statusDescription
                )
                .accessibilityIdentifier("motion-status")

                SettingsInfoRow(
                    title: "Current tilt",
                    value: tiltText,
                    description: "Read-only: x / y in degrees. Opening this page pauses play, so it reads 0 while the page is open; live values are in the AppLog once a second while a game runs."
                )
                .accessibilityIdentifier("motion-tilt")

                if settings.motionSource == .coreMotion {
                    SettingsActionRow(
                        title: "Recenter",
                        description: "Captures the current device pose as level. Available while a game runs with Device motion.",
                        systemImage: "scope",
                        identifier: "motion-recenter",
                        isEnabled: snapshot.recenterAvailable
                    ) {
                        model.recenterMotionTilt()
                        snapshot = model.motionStatusSnapshot()
                    }
                }
            } header: {
                Text("Motion tilt")
            } footer: {
                Text("Two-axis tilt only: tilts and shakes, no yaw or turning. Raw sensor values are never recorded or uploaded; the log shows only tilt degrees, source and status. Menus, the keyboard, control editing, the privacy cover and background pause tilt and recenter when play resumes.")
            }

            Section {
                SettingsSliderRow(
                    title: "Sensitivity",
                    description: "Gain after the deadzone; 1.0× leaves the tilt unchanged.",
                    valueText: String(format: "%.1f×", settings.motionSensitivity),
                    value: shapingBinding(\.motionSensitivity),
                    range: MotionTiltDefaults.sensitivityRange,
                    step: MotionTiltDefaults.sensitivityStep
                )
                .accessibilityIdentifier("motion-sensitivity")

                SettingsSliderRow(
                    title: "Tilt limit",
                    description: "Largest tilt sent to the console, in degrees.",
                    valueText: String(format: "%.0f°", settings.motionTiltClamp),
                    value: shapingBinding(\.motionTiltClamp),
                    range: MotionTiltDefaults.tiltClampRange,
                    step: MotionTiltDefaults.tiltClampStep
                )
                .accessibilityIdentifier("motion-tilt-clamp")

                SettingsSliderRow(
                    title: "Deadzone",
                    description: "Tilts smaller than this count as level, in degrees.",
                    valueText: String(format: "%.0f°", settings.motionDeadzone),
                    value: shapingBinding(\.motionDeadzone),
                    range: MotionTiltDefaults.deadzoneRange,
                    step: MotionTiltDefaults.deadzoneStep
                )
                .accessibilityIdentifier("motion-deadzone")

                SettingsToggleRow(
                    title: "Invert X axis",
                    description: "Flip the sign of the X tilt. Applies to every source, including the touch pad.",
                    isOn: shapingBinding(\.motionInvertX)
                )
                .accessibilityIdentifier("motion-invert-x")

                SettingsToggleRow(
                    title: "Invert Y axis",
                    description: "Flip the sign of the Y tilt. Applies to every source, including the touch pad.",
                    isOn: shapingBinding(\.motionInvertY)
                )
                .accessibilityIdentifier("motion-invert-y")
            } header: {
                Text("Tilt shaping")
            } footer: {
                Text("Applies to every source, including the touch pad.")
            }

            Section {
                SettingsInfoRow(
                    title: "Touch pad",
                    value: touchPadLocation,
                    description: "Shown only while a game runs with Touch pad as the source: drag to tilt and release to recenter. App-only: it is not part of the control layout or control editing."
                )
                .accessibilityIdentifier("motion-pad-note")

                SettingsInfoRow(
                    title: "Device motion",
                    value: L10n.tr("Motion sensors"),
                    description: "Used only while a game runs. If access is denied or no data arrives, tilt stays at zero and the source does not switch by itself; pick Touch pad instead. Unavailable on the simulator."
                )
                .accessibilityIdentifier("motion-permission-note")
            } header: {
                Text("Sources and privacy")
            } footer: {
                Text("No game with tilt controls is verified on this build; use the status row and logs to check the simulated tilt. Three-axis motion with turning is planned for a later version.")
            }
        }
        .onAppear { snapshot = model.motionStatusSnapshot() }
        .onReceive(refreshTimer) { _ in snapshot = model.motionStatusSnapshot() }
    }

    // MARK: - Bindings

    /// Enable/disable restarts the source so turning it off clears the tilt
    /// immediately and turning it on starts sampling (or reports why not).
    private var enabledBinding: Binding<Bool> {
        Binding(get: { settings.motionEnabled }, set: { value in
            settings.motionEnabled = value
            settings.persist()
            model.motionSettingsChanged()
            snapshot = model.motionStatusSnapshot()
        })
    }

    /// Switching source stops the old source, clears the tilt and starts the
    /// new one (CoreMotion recenters on its next sample; the pad starts centred).
    private var sourceBinding: Binding<MotionSource> {
        Binding(get: { settings.motionSource }, set: { value in
            guard settings.motionSource != value else { return }
            settings.motionSource = value
            settings.persist()
            model.motionSettingsChanged()
            snapshot = model.motionStatusSnapshot()
        })
    }

    /// Shaping values are read by the runtime on every sample, so they only
    /// need persisting — no sensor restart (sliders would otherwise restart
    /// CoreMotion and recenter on every tick).
    private func shapingBinding<T>(_ keyPath: ReferenceWritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { settings[keyPath: keyPath] }, set: { value in
            settings[keyPath: keyPath] = value
            settings.persist()
            snapshot = model.motionStatusSnapshot()
        })
    }

    // MARK: - Text

    private func sourceLabel(_ source: MotionSource) -> String {
        switch source {
        case .coreMotion: return L10n.tr("Device motion")
        case .touchPad: return L10n.tr("Touch pad")
        }
    }

    private var statusText: String {
        switch snapshot.status {
        case .off: return L10n.tr("Off")
        case .waiting: return L10n.tr("Waiting for game")
        case .active:
            return snapshot.source == .touchPad
                ? L10n.tr("Active: Touch pad")
                : L10n.tr("Active: Device motion")
        case .noData:
            return L10n.tr("Permission denied or no data")
        case .unavailable:
            return L10n.tr("Unavailable on this device")
        }
    }

    /// A short hint under the status value; nil when the value is self-evident.
    private var statusDescription: LocalizedStringKey? {
        switch snapshot.status {
        case .noData:
            return "Tilt stays at zero. Switch the source to Touch pad to tilt without the sensor."
        case .unavailable:
            return "This device has no device-motion sensor. Switch the source to Touch pad."
        case .off, .waiting, .active:
            return nil
        }
    }

    private var tiltText: String {
        let x = snapshot.tilt.x * 180 / .pi
        let y = snapshot.tilt.y * 180 / .pi
        return String(format: "%+.1f° / %+.1f°", x, y)
    }

    private var touchPadLocation: String {
        L10n.tr("Top centre")
    }
}
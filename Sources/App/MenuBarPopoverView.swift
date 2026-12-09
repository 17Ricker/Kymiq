import AppKit
import AudioCore
import EQModel
import SwiftUI

struct MenuBarPopoverView: View {
    @Bindable var controller: AppController
    @Environment(\.openWindow) private var openWindow

    @State private var showingSaveSheet = false
    @State private var newProfileName = ""

    private var activeSampleRate: Double {
        controller.activeOutputDevice?.sampleRate ?? 44_100
    }

    private var displayedBands: [EQBand] {
        Array(controller.workingProfile.bands.prefix(10))
    }

    var body: some View {
        VStack(spacing: 0) {
            headerSection
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

            if hasAlertBanner {
                hairlineDivider
                statusBanner
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }

            hairlineDivider

            VStack(spacing: 12) {
                profileSelectorSection
                eqDeckContent
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            hairlineDivider

            preampAndSafetySection
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            hairlineDivider

            footerSection
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .frame(width: 432)
        .animation(.snappy(duration: 0.2), value: controller.isEQEnabled)
        .popover(isPresented: $showingSaveSheet, arrowEdge: .top) {
            SaveProfilePopover(
                title: "Salva nuovo profilo",
                profileName: $newProfileName,
                onCancel: { showingSaveSheet = false },
                onSave: {
                    controller.saveAsNewProfile(name: newProfileName)
                    showingSaveSheet = false
                }
            )
        }
    }

    private var hasAlertBanner: Bool {
        if case .permissionDenied = controller.engineState {
            return true
        }
        return controller.lastErrorMessage != nil
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(height: 0.75)
    }

    // MARK: - Sections

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(controller.isEQEnabled ? Color.accentColor : Color.primary.opacity(0.14))

                Image(nsImage: MenuBarIcon.statusBarImage(isEnabled: controller.isEQEnabled))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .foregroundStyle(controller.isEQEnabled ? Color.white : Color.primary)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("Kymiq")
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary)

                if let dev = controller.activeOutputDevice {
                    HStack(spacing: 4) {
                        Image(systemName: dev.systemIconName)
                            .font(.caption2)
                        Text("\(dev.name) · \(String(format: "%.1f", dev.sampleRate / 1_000)) kHz")
                            .font(.caption)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color.primary.opacity(0.8))
                } else {
                    Text("Nessuna uscita audio")
                        .font(.caption)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(controller.isEQEnabled ? Color.green : Color.primary.opacity(0.4))
                        .frame(width: 7, height: 7)
                    Text(controller.isEQEnabled ? "EQ attivato" : "EQ disattivato")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(controller.isEQEnabled ? Color.primary : Color.primary.opacity(0.75))
                }
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Capsule().fill(Color.primary.opacity(0.10)))
                .help("Elaborazione 100% locale in RAM: nessun audio viene registrato o inviato in rete.")

                Toggle(
                    isOn: Binding(
                        get: { controller.isEQEnabled },
                        set: { controller.toggleEQEnabled($0) }
                    )
                ) {
                    Text(controller.isEQEnabled ? "EQ attivato" : "EQ disattivato")
                }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        if case .permissionDenied = controller.engineState {
            VStack(alignment: .leading, spacing: 8) {
                Label(
                    "Serve il permesso 'Registrazione audio di sistema' per equalizzare l'audio del Mac.",
                    systemImage: "exclamationmark.shield"
                )
                .font(.caption)
                .foregroundStyle(.orange)

                HStack(spacing: 8) {
                    Button("Apri Impostazioni Privacy") {
                        controller.openAudioCapturePrivacySettings()
                    }
                    .popoverCapsuleButton(prominent: true)
                    .controlSize(.small)

                    Button("Riprova") {
                        controller.startOrRestartEngine()
                    }
                    .popoverCapsuleButton(prominent: false)
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let err = controller.lastErrorMessage {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(err)
                    .font(.caption)
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                Spacer()
                Button("Riprova") {
                    controller.startOrRestartEngine()
                }
                .popoverCapsuleButton(prominent: false)
                .controlSize(.small)
            }
        }
    }

    private var isFlat: Bool {
        controller.workingProfile.isIdentityPassThrough(sampleRate: activeSampleRate)
    }

    private var profileSelectorSection: some View {
        HStack(spacing: 8) {
            Menu {
                Section("Profili Standard") {
                    ForEach(controller.builtInProfiles) { profile in
                        Button {
                            controller.selectProfile(id: profile.id)
                        } label: {
                            HStack {
                                Text(profile.name)
                                if controller.selectedProfileID == profile.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                if !controller.customProfiles.isEmpty {
                    Section("I miei Profili") {
                        ForEach(controller.customProfiles) { profile in
                            Button {
                                controller.selectProfile(id: profile.id)
                            } label: {
                                HStack {
                                    Text(profile.name)
                                    if controller.selectedProfileID == profile.id {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption)
                        .foregroundStyle(Color.primary.opacity(0.82))
                    Text(controller.workingProfile.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    if controller.hasUnsavedChanges {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 6, height: 6)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(Color.primary.opacity(0.10)))
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)

            if controller.selectedProfile?.isBuiltIn == false {
                Button {
                    guard controller.hasUnsavedChanges else { return }
                    controller.saveCurrentProfile()
                } label: {
                    Label("Salva", systemImage: "checkmark")
                        .font(.caption.weight(.medium))
                }
                .popoverCapsuleButton(prominent: controller.hasUnsavedChanges)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
                .inertWhen(!controller.hasUnsavedChanges)
                .help("Salva le modifiche nel profilo corrente")
            }

            Button {
                newProfileName = "\(controller.workingProfile.name) Custom"
                showingSaveSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
            }
            .popoverCapsuleButton(prominent: false)
            .controlSize(.small)
            .accessibilityLabel("Salva come nuovo profilo")
            .help("Salva come nuovo profilo…")

            Button {
                guard !isFlat else { return }
                controller.resetToFlat()
            } label: {
                Label("Flat", systemImage: "arrow.counterclockwise")
                    .font(.caption.weight(.medium))
            }
            .popoverCapsuleButton(prominent: false)
            .controlSize(.small)
            .fixedSize(horizontal: true, vertical: false)
            .inertWhen(isFlat)
            .help("Ripristina risposta lineare (Flat)")
        }
    }

    private var eqDeckContent: some View {
        VStack(spacing: 10) {
            FrequencyCurveView(
                bands: controller.workingProfile.bands,
                preampDB: controller.workingProfile.effectivePreampDB(sampleRate: activeSampleRate),
                sampleRate: activeSampleRate,
                interactive: false,
                isEnabled: controller.isEQEnabled,
                showContainerChrome: false
            )
            .frame(height: 60)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            if controller.workingProfile.bands.count > 10 {
                Text("Prime 10 bande su \(controller.workingProfile.bands.count) (usa Avanzate per tutte)")
                    .font(.caption2)
                    .foregroundStyle(Color.primary.opacity(0.75))
            }

            HStack(alignment: .center, spacing: 5) {
                ForEach(displayedBands) { band in
                    VerticalBandSlider(
                        band: band,
                        range: -12.0...12.0,
                        isEQEnabled: controller.isEQEnabled,
                        onChange: { newGain in
                            var updated = band
                            updated.gainDB = newGain
                            updated.isEnabled = true
                            controller.updateBand(updated)
                        },
                        onReset: {
                            var updated = band
                            updated.gainDB = 0.0
                            controller.updateBand(updated)
                        }
                    )
                }
            }
            .frame(height: 146)
        }
        .opacity(controller.isEQEnabled ? 1.0 : 0.60)
    }

    private var preampAndSafetySection: some View {
        let effectivePreamp = controller.workingProfile.effectivePreampDB(sampleRate: activeSampleRate)

        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Label("Preamp", systemImage: "speaker.wave.2")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.primary)
                    .labelStyle(.titleAndIcon)
                    .frame(width: 72, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { effectivePreamp },
                        set: { newValue in
                            let snapped = (newValue * 2.0).rounded() / 2.0
                            controller.setPreamp(snapped)
                        }
                    ),
                    in: EQProfile.minPreampDB...EQProfile.maxPreampDB
                )
                .controlSize(.small)
                .disabled(controller.workingProfile.autoPreamp)

                Text(String(format: "%+.1f dB", effectivePreamp))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(controller.workingProfile.autoPreamp ? Color.primary.opacity(0.72) : Color.primary)
                    .frame(width: 62, alignment: .center)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.10)))
            }

            HStack(spacing: 8) {
                VibrantToggleChip(
                    title: "Auto-Preamp",
                    systemImage: "wand.and.stars",
                    isOn: controller.workingProfile.autoPreamp
                ) {
                    controller.setAutoPreamp(!controller.workingProfile.autoPreamp)
                }
                .help("Calcola automaticamente l'attenuazione anti-clipping in base ai boost")

                VibrantToggleChip(
                    title: "Peak Limiter",
                    systemImage: "shield.lefthalf.filled",
                    isOn: controller.workingProfile.limiterEnabled
                ) {
                    controller.setLimiter(!controller.workingProfile.limiterEnabled)
                }
                .help("Protezione picchi a -0.3 dBFS contro distorsioni digitali")

                Spacer()
            }
        }
    }

    private var footerSection: some View {
        HStack(spacing: 8) {
            Button {
                NSApp.setActivationPolicy(.regular)
                openWindow(id: "advanced-eq")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label("Avanzate…", systemImage: "slider.vertical.3")
                    .font(.system(size: 12, weight: .medium))
            }
            .popoverCapsuleButton(prominent: true)
            .controlSize(.regular)
            .fixedSize(horizontal: true, vertical: false)
            .help("Apri equalizzatore parametrico a 16 bande e gestione profili")

            Spacer()

            Button {
                controller.setLaunchAtLogin(!controller.launchAtLogin)
            } label: {
                Label(
                    "Al login",
                    systemImage: controller.launchAtLogin ? "sunrise.fill" : "sunrise"
                )
                .font(.system(size: 12, weight: controller.launchAtLogin ? .medium : .regular))
                .foregroundStyle(controller.launchAtLogin ? Color.accentColor : Color.primary)
            }
            .popoverCapsuleButton(prominent: false)
            .controlSize(.regular)
            .fixedSize(horizontal: true, vertical: false)
            .help("Avvia Kymiq automaticamente al login")

            Button {
                controller.shutdown()
                NSApplication.shared.terminate(nil)
            } label: {
                Label("Esci", systemImage: "power")
                    .font(.system(size: 12, weight: .medium))
            }
            .popoverCapsuleButton(prominent: false)
            .controlSize(.regular)
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}

// MARK: - Vertical Band Slider

private struct VerticalBandSlider: View {
    let band: EQBand
    let range: ClosedRange<Double>
    let isEQEnabled: Bool
    let onChange: (Double) -> Void
    let onReset: () -> Void

    @State private var isHovering = false
    @State private var isDragging = false

    private var clampedGain: Double {
        min(max(band.gainDB, range.lowerBound), range.upperBound)
    }

    var body: some View {
        let isHighlighted = isHovering || isDragging

        VStack(spacing: 4) {
            Text(String(format: "%+.1f", band.gainDB))
                .font(.system(size: 9.5, weight: (isHighlighted || abs(band.gainDB) >= 0.05) ? .semibold : .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle((isHighlighted || abs(band.gainDB) >= 0.05) ? Color.primary : Color.primary.opacity(0.75))

            GeometryReader { geo in
                let trackHeight = max(geo.size.height - 16, 1)
                let norm = (range.upperBound - clampedGain) / (range.upperBound - range.lowerBound)
                let thumbY = 8 + CGFloat(norm) * trackHeight
                let centerY = 8 + CGFloat(range.upperBound / (range.upperBound - range.lowerBound)) * trackHeight
                let thumbDiameter: CGFloat = isHighlighted ? 15 : 13

                ZStack {
                    // Track groove
                    Capsule()
                        .fill(Color.primary.opacity(0.14))
                        .frame(width: 4.5, height: trackHeight)

                    // Zero reference tick
                    Rectangle()
                        .fill(Color.primary.opacity(0.28))
                        .frame(width: 9, height: 1)
                        .position(x: geo.size.width / 2, y: centerY)

                    // Active fill from 0 dB
                    let fillHeight = abs(thumbY - centerY)
                    let fillMidY = (thumbY + centerY) / 2
                    Capsule()
                        .fill((isEQEnabled && band.isEnabled) ? Color.accentColor : Color.primary.opacity(0.45))
                        .frame(width: 4.5, height: max(fillHeight, 2))
                        .position(x: geo.size.width / 2, y: fillMidY)

                    // Thumb
                    Circle()
                        .fill(Color.white)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isEQEnabled
                                        ? Color.accentColor.opacity(isDragging ? 0.9 : 0.45)
                                        : Color.primary.opacity(0.2),
                                    lineWidth: isDragging ? 2.0 : 1.25
                                )
                        )
                        .shadow(color: .black.opacity(isDragging ? 0.28 : 0.18), radius: isDragging ? 4 : 2, y: 1)
                        .frame(width: thumbDiameter, height: thumbDiameter)
                        .position(x: geo.size.width / 2, y: thumbY)
                        .animation(.spring(response: 0.2, dampingFraction: 0.78), value: isHighlighted)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDragging = true
                            let y = min(max(value.location.y - 8, 0), trackHeight)
                            let frac = 1.0 - Double(y / trackHeight)
                            let raw = range.lowerBound + frac * (range.upperBound - range.lowerBound)
                            let snapped = (raw * 2.0).rounded() / 2.0 // 0.5 dB step
                            onChange(snapped)
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
                .onTapGesture(count: 2) {
                    onReset()
                }
            }
            .onHover { isHovering = $0 }
            .help("Doppio clic per azzerare (\(band.frequencyLabel))")

            Text(compactFreqLabel)
                .font(.system(size: 9.5, weight: isHighlighted ? .semibold : .medium, design: .rounded))
                .foregroundStyle(isHighlighted ? Color.primary : Color.primary.opacity(0.75))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var compactFreqLabel: String {
        if band.frequency >= 1_000 {
            let k = band.frequency / 1_000
            return abs(k - k.rounded()) < 0.05 ? "\(Int(k.rounded()))k" : String(format: "%.1fk", k)
        }
        return "\(Int(band.frequency.rounded()))"
    }
}

// MARK: - Vibrant Internal Components

private struct VibrantToggleChip: View {
    let title: String
    let systemImage: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isOn ? Color.accentColor : Color.primary.opacity(0.78))
                Text(title)
                    .font(.system(size: 11.5, weight: isOn ? .medium : .regular))
                    .foregroundStyle(isOn ? Color.primary : Color.primary.opacity(0.80))
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(
                Capsule()
                    .fill(isOn ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.10))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isOn ? Color.accentColor.opacity(0.40) : Color.primary.opacity(0.12),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    @ViewBuilder
    func popoverCapsuleButton(prominent: Bool = false) -> some View {
        if prominent {
            self
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        } else {
            self
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
    }
}

struct SaveProfilePopover: View {
    let title: String
    @Binding var profileName: String
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primary)

            TextField("Nome profilo", text: $profileName)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
                .onSubmit(onSave)

            HStack(spacing: 8) {
                Spacer()
                Button("Annulla", action: onCancel)
                    .popoverCapsuleButton(prominent: false)
                    .controlSize(.small)
                Button("Salva", action: onSave)
                    .popoverCapsuleButton(prominent: true)
                    .controlSize(.small)
                    .disabled(profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
    }
}

#Preview {
    MenuBarPopoverView(controller: AppController(autoStartEngine: false))
}

private extension View {
    /// Dims a control instead of disabling it. In the menu bar panel, a button that becomes
    /// `.disabled` as a result of its own click leaves the panel unable to open the preset
    /// `Menu` until it is closed and reopened, so these buttons stay enabled and their
    /// actions return early when there is nothing to do.
    func inertWhen(_ inert: Bool) -> some View {
        opacity(inert ? 0.45 : 1)
    }
}

import AppKit
import AudioCore
import EQModel
import SwiftUI
import UniformTypeIdentifiers

private enum AdvancedSection: String, CaseIterable, Identifiable {
    case parametric = "Equalizer"
    case profiles = "Profiles"
    case devices = "Devices & System"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .parametric: return "Equalizer"
        case .profiles: return "Profiles"
        case .devices: return "Devices & System"
        }
    }

    var systemImage: String {
        switch self {
        case .parametric: return "slider.vertical.3"
        case .profiles: return "square.stack.3d.up"
        case .devices: return "headphones"
        }
    }
}

struct AdvancedEQWindowView: View {
    @Bindable var controller: AppController

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var selectedSection: AdvancedSection? = .parametric
    @State private var selectedBandID: UUID?
    @State private var showingSaveAsPopover = false
    @State private var saveAsName = ""

    @State private var renamingProfileID: UUID?
    @State private var renameDraft = ""

    @State private var pasteAutoEQExpanded = false
    @State private var pastedAutoEQText = ""
    @State private var pastedProfileName = "Imported AutoEQ"
    @State private var feedbackMessage: String?
    @State private var feedbackIsError = false

    private var activeSampleRate: Double {
        controller.activeOutputDevice?.sampleRate ?? 44_100
    }

    private var activeDeviceSubtitle: String {
        if let dev = controller.activeOutputDevice {
            return "\(dev.name) · \(String(format: "%.1f", dev.sampleRate / 1_000)) kHz · \(dev.transportLabel)"
        }
        return String(localized: "No audio output")
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 215, ideal: 235, max: 270)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detailContent
                .navigationTitle(controller.workingProfile.name)
                .navigationSubtitle(activeDeviceSubtitle)
                .toolbar {
                    windowToolbar
                }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 960, minHeight: 620)
        .popover(isPresented: $showingSaveAsPopover) {
            SaveProfilePopover(
                title: "Save as New Profile",
                profileName: $saveAsName,
                onCancel: { showingSaveAsPopover = false },
                onSave: {
                    controller.saveAsNewProfile(name: saveAsName)
                    showingSaveAsPopover = false
                    showFeedback(String(localized: "Profile '\(controller.workingProfile.name)' saved."), isError: false)
                }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { renamingProfileID != nil },
                set: { if !$0 { renamingProfileID = nil } }
            )
        ) {
            SaveProfilePopover(
                title: "Rename Profile",
                profileName: $renameDraft,
                onCancel: { renamingProfileID = nil },
                onSave: {
                    if let id = renamingProfileID {
                        controller.renameProfile(id: id, newName: renameDraft)
                    }
                    renamingProfileID = nil
                }
            )
        }
    }

    // MARK: - Edge-to-Edge Sidebar

    private var sidebarContent: some View {
        List(selection: $selectedSection) {
            Section("Sections") {
                ForEach(AdvancedSection.allCases) { section in
                    Label(section.title, systemImage: section.systemImage)
                        .tag(section)
                }
            }

            Section("Status") {
                HStack(spacing: 8) {
                    Circle()
                        .fill(controller.isEQEnabled ? Color.green : Color.primary.opacity(0.4))
                        .frame(width: 7, height: 7)
                    (controller.isEQEnabled ? Text("EQ On") : Text("EQ Off"))
                        .font(.callout.weight(.medium))
                }
                .selectionDisabled(true)

                if let dev = controller.activeOutputDevice {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dev.name)
                                .lineLimit(1)
                            Text("\(String(format: "%.1f", dev.sampleRate / 1_000)) kHz · \(dev.transportLabel)")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: dev.systemIconName)
                    }
                    .selectionDisabled(true)
                } else {
                    Label("No audio output", systemImage: "speaker.slash")
                        .foregroundStyle(.secondary)
                        .selectionDisabled(true)
                }

                Label {
                    HStack(spacing: 6) {
                        Text(controller.workingProfile.name)
                            .lineLimit(1)
                        if controller.hasUnsavedChanges {
                            Text("Modified")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.orange.opacity(0.18), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                    }
                } icon: {
                    Image(systemName: "waveform")
                }
                .selectionDisabled(true)
            }
        }
        .listStyle(.sidebar)
    }

    // MARK: - Native Unified Toolbar

    @ToolbarContentBuilder
    private var windowToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                withAnimation(.snappy(duration: 0.24)) {
                    columnVisibility = (columnVisibility == .detailOnly) ? .all : .detailOnly
                }
            } label: {
                Label("Show or Hide Sidebar", systemImage: "sidebar.leading")
            }
            .help("Show or hide the sidebar")
        }

        ToolbarItemGroup(placement: .automatic) {
            Button {
                controller.resetToSelectedProfile()
            } label: {
                Label("Revert", systemImage: "arrow.uturn.backward")
            }
            .disabled(!controller.hasUnsavedChanges)
            .help("Discard unsaved changes")

            Button {
                controller.resetToFlat()
            } label: {
                Label("Flat", systemImage: "arrow.counterclockwise")
            }
            .disabled(controller.cachedIsIdentityPassThrough)
            .help("Reset to a flat response")

            Button {
                saveAsName = "\(controller.workingProfile.name) Custom"
                showingSaveAsPopover = true
            } label: {
                Label("Save As…", systemImage: "plus")
            }
            .help("Save as New Profile…")
        }

        if controller.selectedProfile?.isBuiltIn == false {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    controller.saveCurrentProfile()
                    showFeedback(String(localized: "Profile updated."), isError: false)
                } label: {
                    Label("Save", systemImage: "checkmark")
                }
                .adaptivePrimaryToolbarButton(prominent: controller.hasUnsavedChanges)
                .fixedSize(horizontal: true, vertical: false)
                .disabled(!controller.hasUnsavedChanges)
                .help("Save changes to the current profile")
            }
        }

        ToolbarItem(placement: .automatic) {
            HStack(spacing: 6) {
                Circle()
                    .fill(controller.isEQEnabled ? Color.green : Color.primary.opacity(0.4))
                    .frame(width: 7, height: 7)
                (controller.isEQEnabled ? Text("EQ On") : Text("EQ Off"))
                    .font(.callout.weight(.medium))
                    .fixedSize(horizontal: true, vertical: false)

                Toggle(
                    isOn: Binding(
                        get: { controller.isEQEnabled },
                        set: { controller.toggleEQEnabled($0) }
                    )
                ) {
                    (controller.isEQEnabled ? Text("EQ On") : Text("EQ Off"))
                }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(.horizontal, 6)
            .help("Turn the system equalizer on or off")
        }
    }

    // MARK: - Detail Pane

    @ViewBuilder
    private var detailContent: some View {
        VStack(spacing: 0) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(feedbackIsError ? .orange : .green)
                    Text(feedbackMessage)
                        .font(.caption)
                    Spacer()
                    Button("Close") {
                        self.feedbackMessage = nil
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    (feedbackIsError ? Color.orange : Color.green).opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }

            switch selectedSection ?? .parametric {
            case .parametric:
                parametricSection
            case .profiles:
                profilesSection
            case .devices:
                devicesSection
            }
        }
        .adaptiveWindowContainerShape()
    }

    // MARK: - Parametric Section

    private var parametricSection: some View {
        let effectivePreamp = controller.cachedEffectivePreampDB

        return ScrollView {
            VStack(spacing: 14) {
                FrequencyCurveView(
                    bands: controller.workingProfile.bands,
                    preampDB: effectivePreamp,
                    sampleRate: activeSampleRate,
                    interactive: true,
                    isEnabled: controller.isEQEnabled,
                    showContainerChrome: true,
                    selectedBandID: $selectedBandID,
                    onBandChanged: { updated in
                        controller.updateBand(updated)
                    }
                )
                .frame(height: 215)

                // Two-zone Control Deck (avoids cramped controls)
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            controller.addBand()
                            selectedBandID = controller.workingProfile.bands.last?.id
                        } label: {
                            Label("Add Band", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.regular)
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(controller.workingProfile.bands.count >= AutoEQParser.maxSupportedBands)

                        Button {
                            controller.resetTo10BandGraphic()
                        } label: {
                            Label("10 Graphic Bands", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.regular)
                        .fixedSize(horizontal: true, vertical: false)

                        Spacer()

                        WindowToggleChip(
                            title: "Auto-Preamp",
                            systemImage: "wand.and.stars",
                            isOn: controller.workingProfile.autoPreamp
                        ) {
                            controller.setAutoPreamp(!controller.workingProfile.autoPreamp)
                        }
                        .help("Automatically lowers the level to prevent clipping from boosts")

                        WindowToggleChip(
                            title: "Peak Limiter",
                            systemImage: "shield.lefthalf.filled",
                            isOn: controller.workingProfile.limiterEnabled
                        ) {
                            controller.setLimiter(!controller.workingProfile.limiterEnabled)
                        }
                        .help("Limits peaks to -0.3 dBFS to prevent digital distortion")
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 0.75)

                    HStack(spacing: 12) {
                        Label("Preamp", systemImage: "speaker.wave.2")
                            .font(.callout.weight(.medium))
                            .fixedSize(horizontal: true, vertical: false)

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
                        .frame(minWidth: 140, maxWidth: .infinity)
                        .disabled(controller.workingProfile.autoPreamp)

                        Text(String(format: "%+.1f dB", effectivePreamp))
                            .font(.system(.caption, design: .monospaced))
                            .monospacedDigit()
                            .frame(width: 68, alignment: .center)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .contentCardSurface(cornerRadius: 12)

                LazyVStack(spacing: 6) {
                    ForEach(Array(controller.workingProfile.bands.enumerated()), id: \.element.id) { index, band in
                        ParametricBandRow(
                            index: index + 1,
                            band: band,
                            isSelected: selectedBandID == band.id,
                            canDelete: controller.workingProfile.bands.count > 1,
                            onSelect: { selectedBandID = band.id },
                            onChange: { updated in
                                selectedBandID = updated.id
                                controller.updateBand(updated)
                            },
                            onDelete: {
                                if selectedBandID == band.id { selectedBandID = nil }
                                controller.removeBand(id: band.id)
                            }
                        )
                        .equatable()
                    }
                }
            }
            .padding(16)
        }
        .adaptiveSoftTopScrollEdge()
    }

    // MARK: - Profiles & Import/Export Section

    private var profilesSection: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                // Built-in profiles
                VStack(alignment: .leading, spacing: 6) {
                    Text("Built-in Profiles")
                        .font(.headline)

                    List(controller.builtInProfiles) { profile in
                        let isActive = controller.selectedProfileID == profile.id
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.name)
                                    .fontWeight(isActive ? .semibold : .regular)
                                if let notes = profile.notes {
                                    Text(notes)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 8)

                            if isActive {
                                Text("Active")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.accentColor.opacity(0.18), in: Capsule())
                                    .foregroundStyle(Color.accentColor)
                                    .fixedSize(horizontal: true, vertical: false)
                            } else {
                                Button("Apply") {
                                    controller.selectProfile(id: profile.id)
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                                .fixedSize(horizontal: true, vertical: false)
                            }

                            Button("Duplicate") {
                                controller.duplicateProfile(profile)
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.vertical, 2)
                    }
                    .listStyle(.bordered)
                }

                // Custom profiles
                VStack(alignment: .leading, spacing: 6) {
                    Text("My Profiles (\(controller.customProfiles.count))")
                        .font(.headline)

                    if controller.customProfiles.isEmpty {
                        VStack(spacing: 8) {
                            Spacer()
                            Image(systemName: "tray")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                            Text("No custom profiles saved yet.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Text("Adjust the bands and click '+' in the toolbar, or import an AutoEQ / JSON file.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentCardSurface(cornerRadius: 10)
                    } else {
                        List(controller.customProfiles) { profile in
                            let isActive = controller.selectedProfileID == profile.id
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .fontWeight(isActive ? .semibold : .regular)
                                    Text("\(profile.bands.count) bands · Preamp \(String(format: "%+.1f dB", profile.effectivePreampDB(sampleRate: activeSampleRate)))")
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)

                                if isActive {
                                    Text("Active")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.accentColor.opacity(0.18), in: Capsule())
                                        .foregroundStyle(Color.accentColor)
                                        .fixedSize(horizontal: true, vertical: false)
                                } else {
                                    Button("Apply") {
                                        controller.selectProfile(id: profile.id)
                                    }
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.capsule)
                                    .controlSize(.small)
                                    .fixedSize(horizontal: true, vertical: false)
                                }

                                Button("Rename") {
                                    renameDraft = profile.name
                                    renamingProfileID = profile.id
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                                .fixedSize(horizontal: true, vertical: false)

                                Button(role: .destructive) {
                                    controller.deleteProfile(id: profile.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .frame(width: 26, height: 26)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.borderless)
                                .help("Delete profile")
                            }
                            .padding(.vertical, 2)
                        }
                        .listStyle(.bordered)
                    }
                }
            }

            // Clean Import / Export Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Menu {
                        Button("From AutoEQ / APO File (.txt)…") {
                            importAPOFile()
                        }
                        Button("From Kymiq JSON File (.json)…") {
                            importJSONFile()
                        }
                    } label: {
                        Label("Import…", systemImage: "square.and.arrow.down")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.regular)

                    Menu {
                        Button("As AutoEQ / APO (.txt)…") {
                            exportAPOFile()
                        }
                        Button("As Kymiq JSON (.json)…") {
                            exportJSONFile()
                        }
                    } label: {
                        Label("Export…", systemImage: "square.and.arrow.up")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.regular)

                    Spacer()

                    Button {
                        pasteAutoEQExpanded.toggle()
                    } label: {
                        Label(
                            pasteAutoEQExpanded ? LocalizedStringKey("Close Paste Panel") : LocalizedStringKey("Paste AutoEQ…"),
                            systemImage: "doc.on.clipboard"
                        )
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.regular)
                    .fixedSize(horizontal: true, vertical: false)
                }

                if pasteAutoEQExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("Profile name (e.g. Harman Headphones)", text: $pastedProfileName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 280)
                            Spacer()
                            Button("Import Text") {
                                do {
                                    try controller.importAutoEQText(pastedAutoEQText, name: pastedProfileName)
                                    pastedAutoEQText = ""
                                    pasteAutoEQExpanded = false
                                    showFeedback(String(localized: "AutoEQ profile imported and applied."), isError: false)
                                } catch {
                                    showFeedback(error.localizedDescription, isError: true)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .buttonBorderShape(.capsule)
                            .controlSize(.regular)
                            .fixedSize(horizontal: true, vertical: false)
                            .disabled(pastedAutoEQText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        TextEditor(text: $pastedAutoEQText)
                            .font(.system(.caption, design: .monospaced))
                            .frame(height: 85)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                            )
                    }
                    .padding(10)
                    .contentCardSurface(cornerRadius: 10)
                }
            }
            .padding(12)
            .contentCardSurface(cornerRadius: 12)
        }
        .padding(16)
    }

    // MARK: - Devices & System Section

    private var devicesSection: some View {
        let knownUIDs = Set(controller.availableDevices.map(\.uid))
            .union(controller.knownDeviceNames.keys)
            .union(controller.deviceProfileMap.keys)
            .sorted {
                let nameA = controller.knownDeviceNames[$0] ?? $0
                let nameB = controller.knownDeviceNames[$1] ?? $1
                return nameA.localizedCaseInsensitiveCompare(nameB) == .orderedAscending
            }

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupBox("Automatic Rules per Output Device") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Switch EQ profile automatically when the output device changes")
                            Spacer()
                            Toggle(
                                "Switch EQ profile automatically when the output device changes",
                                isOn: Binding(
                                    get: { controller.autoSwitchPerDevice },
                                    set: { controller.setAutoSwitchPerDevice($0) }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }

                        if knownUIDs.isEmpty {
                            Text("No audio devices found.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            LazyVStack(spacing: 6) {
                                ForEach(knownUIDs, id: \.self) { uid in
                                    let connectedDev = controller.availableDevices.first { $0.uid == uid }
                                    let displayName = connectedDev?.name ?? controller.knownDeviceNames[uid] ?? uid
                                    let isActive = controller.activeOutputDevice?.uid == uid

                                    HStack(spacing: 10) {
                                        Image(systemName: connectedDev?.systemIconName ?? "headphones")
                                            .foregroundStyle(isActive ? Color.accentColor : Color.secondary)

                                        VStack(alignment: .leading, spacing: 1) {
                                            HStack(spacing: 6) {
                                                Text(displayName)
                                                    .fontWeight(isActive ? .semibold : .regular)
                                                    .lineLimit(1)
                                                if isActive {
                                                    Text("Active")
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 1.5)
                                                        .background(Color.accentColor.opacity(0.18), in: Capsule())
                                                } else if connectedDev == nil {
                                                    Text("Not connected")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            Text(uid)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 8)

                                        Picker(
                                            "Profile",
                                            selection: Binding<UUID?>(
                                                get: { controller.deviceProfileMap[uid] },
                                                set: { controller.assignProfile($0, toDeviceUID: uid) }
                                            )
                                        ) {
                                            Text("Keep current profile").tag(UUID?.none)
                                            Divider()
                                            ForEach(controller.allProfiles) { profile in
                                                Text(profile.name).tag(Optional(profile.id))
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(width: 210)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .contentCardSurface(cornerRadius: 8)
                                }
                            }
                        }
                    }
                    .padding(10)
                }

                GroupBox("Balance, Protection & System") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            Text("L/R Balance")
                                .frame(width: 130, alignment: .leading)
                            Text("L")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Slider(
                                value: Binding(
                                    get: { controller.workingProfile.balance },
                                    set: { newValue in
                                        let snapped = (newValue * 20.0).rounded() / 20.0
                                        controller.setBalance(snapped)
                                    }
                                ),
                                in: -1.0...1.0
                            )
                            Text("R")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(balanceLabel(controller.workingProfile.balance))
                                .font(.system(.caption, design: .monospaced))
                                .monospacedDigit()
                                .frame(width: 72, alignment: .trailing)
                            Button("Center") {
                                controller.setBalance(0.0)
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.regular)
                            .fixedSize(horizontal: true, vertical: false)
                            .disabled(abs(controller.workingProfile.balance) < 0.01)
                        }

                        Divider()

                        HStack {
                            Text("Automatic standby (turns the tap off when there is no audio or on Flat)")
                            Spacer()
                            Toggle(
                                "Automatic standby (turns the tap off when there is no audio or on Flat)",
                                isOn: Binding(
                                    get: { controller.smartAutoSleep },
                                    set: { controller.setSmartAutoSleep($0) }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }

                        HStack {
                            Text("Launch Kymiq automatically at login")
                            Spacer()
                            Toggle(
                                "Launch Kymiq automatically at login",
                                isOn: Binding(
                                    get: { controller.launchAtLogin },
                                    set: { controller.setLaunchAtLogin($0) }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }

                        Divider()

                        HStack(spacing: 12) {
                            HStack(spacing: 6) {
                                Image(systemName: "lock.shield")
                                    .foregroundStyle(.secondary)
                                Text("100% local processing in memory: no audio is saved to disk or sent over the network.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button("Restart Audio Engine") {
                                controller.startOrRestartEngine()
                                showFeedback(String(localized: "Audio engine restarted."), isError: false)
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.regular)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(10)
                }
            }
            .padding(16)
        }
        .adaptiveSoftTopScrollEdge()
    }

    // MARK: - Helpers & File Panels

    private func balanceLabel(_ value: Double) -> String {
        if abs(value) < 0.02 { return String(localized: "Center") }
        let pct = Int((abs(value) * 100).rounded())
        return value < 0 ? "L -\(pct)%" : "R +\(pct)%"
    }

    private func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
    }

    private func importAPOFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let name = url.deletingPathExtension().lastPathComponent
            try controller.importAutoEQText(text, name: name)
            showFeedback(String(localized: "AutoEQ profile '\(name)' imported."), isError: false)
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    private func importJSONFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            try controller.importJSONData(data)
            showFeedback(String(localized: "JSON profile '\(controller.workingProfile.name)' imported."), isError: false)
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    private func exportAPOFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "\(controller.workingProfile.name).txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let text = controller.exportActiveProfileAPO()
            try text.write(to: url, atomically: true, encoding: .utf8)
            showFeedback(String(localized: "Exported to '\(url.lastPathComponent)'."), isError: false)
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    private func exportJSONFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(controller.workingProfile.name).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try controller.exportActiveProfileJSON()
            try data.write(to: url, options: [.atomic])
            showFeedback(String(localized: "Exported to '\(url.lastPathComponent)'."), isError: false)
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }
}

// MARK: - Window Controls & Compatibility Helpers

private struct WindowToggleChip: View {
    let title: LocalizedStringKey
    let systemImage: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isOn ? Color.accentColor : Color.primary.opacity(0.78))
                Text(title)
                    .font(.system(size: 12, weight: isOn ? .medium : .regular))
                    .foregroundStyle(isOn ? Color.primary : Color.primary.opacity(0.82))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                Capsule()
                    .fill(isOn ? Color.accentColor.opacity(0.20) : Color.primary.opacity(0.08))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isOn ? Color.accentColor.opacity(0.38) : Color.primary.opacity(0.12),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    @ViewBuilder
    func adaptiveWindowContainerShape() -> some View {
        if #available(macOS 26.0, *) {
            self.containerShape(.rect(cornerRadius: 28))
        } else {
            self
        }
    }

    @ViewBuilder
    func adaptiveSoftTopScrollEdge() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }

    @ViewBuilder
    func adaptivePrimaryToolbarButton(prominent: Bool) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }

    func contentCardSurface(cornerRadius: CGFloat = 10) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(Color.primary.opacity(0.035), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75))
    }
}

// MARK: - Parametric Band Row

private struct ParametricBandRow: View, Equatable {
    let index: Int
    let band: EQBand
    let isSelected: Bool
    let canDelete: Bool
    let onSelect: () -> Void
    let onChange: (EQBand) -> Void
    let onDelete: () -> Void

    static func == (lhs: ParametricBandRow, rhs: ParametricBandRow) -> Bool {
        lhs.index == rhs.index &&
        lhs.band == rhs.band &&
        lhs.isSelected == rhs.isSelected &&
        lhs.canDelete == rhs.canDelete
    }

    var body: some View {
        HStack(spacing: 10) {
            Toggle(
                "",
                isOn: Binding(
                    get: { band.isEnabled },
                    set: {
                        var copy = band
                        copy.isEnabled = $0
                        onChange(copy)
                    }
                )
            )
            .labelsHidden()
            .controlSize(.small)

            Text("\(index)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(isSelected ? Color.orange : Color.accentColor, in: Circle())
                .onTapGesture(perform: onSelect)

            Picker(
                "",
                selection: Binding(
                    get: { band.filterType },
                    set: {
                        var copy = band
                        copy.filterType = $0
                        onChange(copy)
                    }
                )
            ) {
                ForEach(FilterType.allCases) { type in
                    Text(type.displayName).tag(type)
                }
            }
            .labelsHidden()
            .controlSize(.regular)
            .frame(width: 100)

            // Log Frequency Slider
            HStack(spacing: 6) {
                Text("Freq")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { log10(band.frequency) },
                        set: {
                            var copy = band
                            copy.frequency = min(max(pow(10.0, $0), EQBand.minFrequency), EQBand.maxFrequency)
                            onChange(copy)
                        }
                    ),
                    in: log10(EQBand.minFrequency)...log10(EQBand.maxFrequency)
                )
                .frame(minWidth: 68, maxWidth: .infinity)

                TextField(
                    "Hz",
                    value: Binding(
                        get: { band.frequency },
                        set: {
                            var copy = band
                            copy.frequency = min(max($0, EQBand.minFrequency), EQBand.maxFrequency)
                            onChange(copy)
                        }
                    ),
                    format: .number.precision(.fractionLength(0))
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(.caption, design: .monospaced))
                .monospacedDigit()
                .frame(width: 54)
            }

            // Gain Slider
            HStack(spacing: 6) {
                Text("Gain")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { band.gainDB },
                        set: { newValue in
                            var copy = band
                            copy.gainDB = (newValue * 10.0).rounded() / 10.0
                            onChange(copy)
                        }
                    ),
                    in: EQBand.minGainDB...EQBand.maxGainDB
                )
                .frame(minWidth: 64, maxWidth: .infinity)
                .disabled(!band.filterType.usesGain)

                Text(band.filterType.usesGain ? String(format: "%+.1f dB", band.gainDB) : "—")
                    .font(.system(.caption, design: .monospaced))
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
            }

            // Q Slider
            HStack(spacing: 6) {
                Text("Q")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { band.q },
                        set: { newValue in
                            var copy = band
                            copy.q = (newValue * 20.0).rounded() / 20.0
                            onChange(copy)
                        }
                    ),
                    in: EQBand.minQ...EQBand.maxQ
                )
                .frame(minWidth: 50, maxWidth: 96)

                Text(String(format: "%.2f", band.q))
                    .font(.system(.caption, design: .monospaced))
                    .monospacedDigit()
                    .frame(width: 36, alignment: .trailing)
            }

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.borderless)
            .help("Remove band")
            .disabled(!canDelete)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .rowSurface(isSelected: isSelected)
        .onTapGesture(perform: onSelect)
    }
}

private extension View {
    func rowSurface(isSelected: Bool) -> some View {
        let fillColor = isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(0.035)
        let strokeColor = isSelected ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return self
            .background(fillColor, in: shape)
            .overlay(shape.strokeBorder(strokeColor, lineWidth: 1))
    }
}

#Preview {
    AdvancedEQWindowView(controller: AppController(autoStartEngine: false))
}

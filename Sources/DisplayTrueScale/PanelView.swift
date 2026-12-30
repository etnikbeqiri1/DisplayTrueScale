import SwiftUI

private enum Metrics {
    static let panelWidth: CGFloat = 340
    static let panelPadding: CGFloat = 14
    static let cardPadding: CGFloat = 14
    static let cardSpacing: CGFloat = 10
    static let rowSpacing: CGFloat = 12
    static let cardRadius: CGFloat = 12
    static let extraHeading = "Extra modes hidden by macOS"
}

struct PanelView: View {
    @ObservedObject var store: DisplayStore
    var expandsAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.cardSpacing) {
            if store.displays.isEmpty {
                Text("No displays found")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
            }
            ForEach(store.displays, id: \.key) { display in
                DisplayCard(store: store, display: display, expandsAdvanced: expandsAdvanced)
            }
            footer
        }
        .padding(Metrics.panelPadding)
        .frame(width: Metrics.panelWidth)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let update = store.update {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.tint)
                    Text("Version \(update.version) is available")
                        .font(.callout)
                    Spacer(minLength: 0)
                    Button("Download") { NSWorkspace.shared.open(update.page) }
                        .controlSize(.small)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.16))
                )
            }
            footerControls
            Text("Version \(UpdateChecker.currentVersion)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            if let failure = store.loginFailure {
                Text(failure)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private var footerControls: some View {
        HStack(spacing: 14) {
            Toggle("Open at login", isOn: Binding(
                get: { store.opensAtLogin },
                set: { store.setOpensAtLogin($0) }
            ))
            .toggleStyle(.checkbox)
            Spacer(minLength: 0)
            Button("Display Settings…") {
                guard let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") else { return }
                NSWorkspace.shared.open(url)
            }
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.borderless)
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

private struct DisplayCard: View {
    @ObservedObject var store: DisplayStore
    let display: Display
    @State private var showsAdvanced: Bool

    init(store: DisplayStore, display: Display, expandsAdvanced: Bool) {
        self.store = store
        self.display = display
        _showsAdvanced = State(initialValue: expandsAdvanced)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            title
            if let kind = store.kinds[display.key] {
                BrightnessRow(
                    level: Binding(
                        get: { store.levels[display.key] ?? 1 },
                        set: { store.setBrightness($0, on: display) }
                    ),
                    kind: kind
                )
            }
            if display.modes.isEmpty {
                Text("This display offers no selectable modes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Divider()
                SettingRow(label: "Resolution") { ResolutionMenu(store: store, display: display) }
                if let current = display.currentMode, display.modes(for: current.resolution).count > 1 {
                    SettingRow(label: "Refresh rate") { RefreshMenu(store: store, display: display, current: current) }
                }
                SettingRow(label: "Restore this mode on reconnect") {
                    Toggle("", isOn: Binding(
                        get: { store.restores[display.key] ?? true },
                        set: { store.setRestores($0, on: display) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }
                if display.colorFormats.count > 1 || display.modeUnlock != nil {
                    advanced
                }
            }
            if let confirmation = store.pending[display.key] {
                ConfirmationBanner(
                    confirmation: confirmation,
                    keep: { store.keep(display) },
                    revert: { store.revert(display) }
                )
            }
            if let failure = store.failures[display.key] {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Metrics.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { showsAdvanced.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .rotationEffect(.degrees(showsAdvanced ? 90 : 0))
                    Text("Advanced")
                        .font(.callout)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showsAdvanced, let unlock = display.modeUnlock {
                let unlocked = unlock.isInstalled
                SettingRow(label: "Unlock 2x modes") {
                    if unlocked && unlock.canRemove {
                        Button("Remove") { store.setModesUnlocked(false, on: display) }
                    } else if unlocked {
                        Text("Unlocked")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Unlock…") { store.setModesUnlocked(true, on: display) }
                    }
                }
                .controlSize(.small)
                Text(store.awaitingReconnect.contains(display.key)
                    ? "Saved. Unplug this display and plug it back in, or restart the Mac, for the change to take effect."
                    : "Asks macOS to create true 2x HiDPI modes for this display, up to its full native resolution. Needs an administrator password once, then a reconnect.")
                    .font(.caption)
                    .foregroundStyle(store.awaitingReconnect.contains(display.key) ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if showsAdvanced, display.colorFormats.count > 1 {
                SettingRow(label: "Color format") {
                    Menu {
                        ForEach(display.colorFormats, id: \.self) { format in
                            Button {
                                store.choose(format, on: display)
                            } label: {
                                if format == display.currentColorFormat {
                                    Label(format.title, systemImage: "checkmark")
                                } else {
                                    Text(format.title)
                                }
                            }
                        }
                    } label: {
                        Text(display.currentColorFormat?.title ?? "Unknown")
                    }
                    .fixedSize()
                }
                Text("How the picture is sent over the cable. RGB with full range is the sharpest choice for a computer monitor; YCbCr and limited range are meant for TVs. The list depends on the current resolution and refresh rate.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var title: some View {
        HStack(spacing: 8) {
            Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(display.name)
                .font(.headline)
                .lineLimit(1)
            if display.isMain {
                Text("Main")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
            Spacer(minLength: 0)
        }
    }
}

private struct SettingRow<Control: View>: View {
    let label: String
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.callout)
            Spacer(minLength: 0)
            control()
        }
    }
}

private struct BrightnessRow: View {
    @Binding var level: Double
    let kind: BrightnessKind

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "sun.min.fill")
                    .foregroundStyle(.secondary)
                Slider(value: $level, in: 0...1)
                    .accessibilityLabel("Brightness")
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(.secondary)
                Text("\(Int((level * 100).rounded()))%")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
            }
            if kind == .software {
                Text("This display doesn't accept brightness commands, so the picture is dimmed instead of the backlight.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ResolutionMenu: View {
    @ObservedObject var store: DisplayStore
    let display: Display

    var body: some View {
        let resolutions = display.resolutions
        let fitting = resolutions.filter { display.matchesPanelShape($0) }
        let sharp = fitting.filter(\.isHiDPI)
        let plain = fitting.filter { !$0.isHiDPI }
        let other = resolutions.filter { !display.matchesPanelShape($0) }

        Menu {
            group(sharp.isEmpty ? plain : sharp, heading: sharp.isEmpty ? "Resolution" : "Sharp (HiDPI)", showsKind: false)
            if !sharp.isEmpty && !plain.isEmpty {
                Menu("Low resolution") { group(plain, heading: "Low resolution", showsKind: false) }
            }
            if !other.isEmpty {
                Menu("Other shapes") { group(other, heading: "Other shapes", showsKind: true) }
            }
        } label: {
            Text(display.currentMode?.resolution.summary ?? "Unknown")
        }
        .fixedSize()
    }

    private func isExtra(_ resolution: Resolution) -> Bool {
        display.modes(for: resolution).allSatisfy(\.isUnlisted)
    }

    @ViewBuilder
    private func group(_ resolutions: [Resolution], heading: String, showsKind: Bool) -> some View {
        let standard = resolutions.filter { !isExtra($0) }
        let extra = resolutions.filter(isExtra)
        if !standard.isEmpty {
            Section(heading) {
                ForEach(standard, id: \.self) { item($0, showsKind: showsKind) }
            }
        }
        if !extra.isEmpty {
            Section(Metrics.extraHeading) {
                ForEach(extra, id: \.self) { item($0, showsKind: showsKind) }
            }
        }
    }

    @ViewBuilder
    private func item(_ resolution: Resolution, showsKind: Bool) -> some View {
        let current = display.currentMode
        let title = showsKind ? resolution.summary : resolution.title
        Button {
            guard let mode = display.bestMode(for: resolution, preferredRefresh: current?.signature.refreshRate ?? 0) else { return }
            store.choose(mode, on: display)
        } label: {
            if resolution == current?.resolution {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}

private struct RefreshMenu: View {
    @ObservedObject var store: DisplayStore
    let display: Display
    let current: DisplayMode

    var body: some View {
        let rates = display.modes(for: current.resolution)
        let standard = rates.filter { !$0.isUnlisted }
        let extra = rates.filter(\.isUnlisted)
        Menu {
            if standard.isEmpty || extra.isEmpty {
                ForEach(rates, id: \.number) { item($0) }
            } else {
                Section("Refresh rate") {
                    ForEach(standard, id: \.number) { item($0) }
                }
                Section(Metrics.extraHeading) {
                    ForEach(extra, id: \.number) { item($0) }
                }
            }
        } label: {
            Text(current.refreshTitle)
        }
        .fixedSize()
    }

    @ViewBuilder
    private func item(_ mode: DisplayMode) -> some View {
        Button {
            store.choose(mode, on: display)
        } label: {
            if mode.number == display.currentModeNumber {
                Label(mode.refreshTitle, systemImage: "checkmark")
            } else {
                Text(mode.refreshTitle)
            }
        }
    }
}

private struct ConfirmationBanner: View {
    let confirmation: PendingConfirmation
    let keep: () -> Void
    let revert: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keep \(confirmation.title)?")
                .font(.callout.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text("If the picture looks wrong or goes black, do nothing: it reverts in \(confirmation.remaining) s.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Revert", action: revert)
                Button("Keep", action: keep)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.yellow.opacity(0.16))
        )
    }
}

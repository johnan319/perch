import SwiftUI
import AppKit

// MARK: - Settings

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var updates: UpdateController
    let onChooseDocument: () -> Void
    let onRevealDocument: () -> Void

    var body: some View {
        Form {
            Section {
                HStack(spacing: 13) {
                    BrandMark(size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Perch")
                            .font(.system(size: 19, weight: .semibold))
                        Text("A live surface for your notch")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.secondary)
                    }
                    Spacer()
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.3")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }

            Section("Document") {
                LabeledContent("File") {
                    Text(model.document.fileURL?.lastPathComponent ?? "No document")
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Text(model.document.fileURL?.path ?? "No document selected")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)

                HStack(spacing: 8) {
                    Button("Choose File…") { onChooseDocument() }
                    Button("Reveal") { onRevealDocument() }
                    Spacer()
                    Button("Open File") { model.openDocumentInDefaultApp() }
                }
                .controlSize(.small)

                Text("Perch reads and writes this Markdown file directly. Changes made in another editor appear automatically.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Shortcut") {
                Picker("Quick capture", selection: $settings.hotKeyChoice) {
                    ForEach(HotKeyChoice.allCases) { choice in
                        Text(choice.displayName).tag(choice)
                    }
                }
                if settings.hotKeyRegistrationFailed {
                    Text("That shortcut is already in use by another app. Choose a different one.")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Works from any app. Opens Perch with the add-task field ready.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Focus timer") {
                Stepper(value: Binding(
                    get: { model.timer.focusMinutes },
                    set: { model.timer.focusMinutes = $0 }
                ), in: FocusTimer.minimumFocusMinutes...FocusTimer.maximumFocusMinutes, step: 5) {
                    HStack {
                        Text("Session length")
                        Spacer()
                        Text("\(model.timer.focusMinutes) min")
                            .monospacedDigit()
                            .foregroundStyle(Color.secondary)
                    }
                }
                Text("Used the next time you start a focus session. Breaks stay 5 minutes.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Calendar") {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "calendar")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.calendar.statusText)
                            .font(.system(size: 13))
                        if let event = model.calendar.nextEvent {
                            Text("\(event.title) · \(event.dayLineText)")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    if let action = model.calendar.actionTitle {
                        Button(action) { model.calendar.performPrimaryAction() }
                            .controlSize(.small)
                    }
                }
                if let error = model.calendar.errorMessage {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Shows the next event in the next 24 hours on Today. Read-only and on-device.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("General") {
                Toggle("Open at login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                ))
                if let message = settings.loginItemMessage {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Updates") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Perch \(updates.currentVersion)")
                            .font(.system(size: 13, weight: .semibold))
                        Text(updates.statusText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(updateStatusColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if case .checking = updates.phase {
                        ProgressView().controlSize(.small)
                    } else if updates.isInstalling {
                        ProgressView().controlSize(.small)
                    } else if let release = updates.availableRelease {
                        Button("Install \(release.version)") { updates.installUpdate() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
                HStack(spacing: 8) {
                    Button("Check Now") { updates.check(manual: true) }
                        .controlSize(.small)
                        .disabled(updates.isBusy)
                    Spacer()
                    if let release = updates.availableRelease, let page = release.pageURL {
                        Button("Release Notes") { NSWorkspace.shared.open(page) }
                            .controlSize(.small)
                    }
                }
                Text("Perch checks GitHub Releases on launch and every 6 hours. Updates download, verify, install, and relaunch inside the app.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Lock Screen") {
                Toggle("Now Playing on the Lock Screen", isOn: $settings.lockScreenMusic)
                Text("Shows a music card above the macOS Lock Screen while a track is active. This uses a private window layer and may break after a macOS update.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                HStack {
                    Text("Hover the notch to open. Esc or clicking away closes it.")
                    Spacer()
                }
                .font(.system(size: 11))
                .foregroundStyle(Color.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var updateStatusColor: Color {
        if case .failed = updates.phase { return .orange }
        return .secondary
    }
}

// MARK: - First-run welcome

struct WelcomeView: View {
    let hotKeyName: String
    let onUseDemo: () -> Void
    let onChooseFile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)

            BrandMark(size: 64)
                .shadow(color: Palette.accent.opacity(0.28), radius: 14, y: 5)

            Text("A live island\nfor your Mac.")
                .font(.system(size: 28, weight: .bold))
                .tracking(-0.4)
                .padding(.top, 20)

            Text("Perch turns the notch into a living surface for what’s happening now — music, your next event, a focus timer and quick notes.")
                .font(.system(size: 14))
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 14) {
                feature("cursorarrow.motionlines", "Hover or click the notch", "Your live activities appear. Click away and they slip back.")
                feature("keyboard", "\(hotKeyName) from anywhere", "Quick capture drops a task straight into the file.")
                feature("doc.text", "Your file stays yours", "Plain Markdown. Edit it in any app you like.")
            }
            .padding(.top, 22)

            Spacer(minLength: 20)

            HStack(spacing: 10) {
                Button("Choose a Markdown File…") { onChooseFile() }
                    .controlSize(.large)
                Spacer()
                Button("Use the Demo Document") { onUseDemo() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }

            Text("You can change the document and shortcut later in Settings.")
                .font(.system(size: 11))
                .foregroundStyle(Color.secondary)
                .padding(.top, 10)
        }
        .padding(.horizontal, 30)
        .padding(.bottom, 22)
        .frame(width: 520, height: 500, alignment: .leading)
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 22, height: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
            }
        }
    }
}

/// The compiled app icon is the brand mark in Settings and on the welcome screen.
private struct BrandMark: View {
    let size: CGFloat

    @ViewBuilder var body: some View {
        if let icon = NSApp.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityLabel("Perch")
        } else {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(Palette.accent.gradient)
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
        }
    }
}

// MARK: - A small utility window owned by the accessory app

final class CompanionWindowController: NSWindowController, NSWindowDelegate {
    var onClose: (() -> Void)?

    init(title: String, size: NSSize, content: AnyView, welcomeStyle: Bool = false) {
        var style: NSWindow.StyleMask = welcomeStyle
            ? [.titled, .closable, .fullSizeContentView]
            : [.titled, .closable, .miniaturizable, .resizable]
        if welcomeStyle { style.remove(.resizable) }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: style,
                              backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.center()
        window.minSize = NSSize(width: min(size.width, 420), height: min(size.height, 440))
        if welcomeStyle {
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
        }
        window.contentView = NSHostingView(rootView: content)
        window.setContentSize(size)
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}

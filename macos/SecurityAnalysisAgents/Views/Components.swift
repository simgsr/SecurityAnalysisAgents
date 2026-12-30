import SwiftUI

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
        }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 1))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(text)
    }
}

struct StatView: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.readingSecondary)
        }
        .frame(minWidth: 82, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A status line whose text stays in the primary label colour: the coloured
/// symbol carries the tone, so caption-sized status text never drops below
/// 4.5:1 on a tinted background.
struct InlineStatusLabel: View {
    let text: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct AnnouncementBanner: View {
    let announcements: [String]

    var body: some View {
        if !announcements.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "megaphone")
                    .foregroundStyle(.teal)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Announcements")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.readingSecondary)
                    ForEach(announcements, id: \.self) { announcement in
                        Text(announcement)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct EngineProblemView: View {
    @EnvironmentObject private var model: AppModel
    let message: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 38))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text("Python engine not ready")
                .font(.title2.weight(.semibold))
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.readingSecondary)
                .frame(maxWidth: 560)
            Text("In the project folder run:  make install")
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                .textSelection(.enabled)
            if let root = model.engineRoot, Platform.protectedFolderName(for: root) != nil {
                EngineAccessHint()
            }
            HStack {
                Button("Choose Project Folder…") { model.chooseEngineFolder() }
                    .buttonStyle(.borderedProminent)
                Button("Auto-detect") { model.autoDetectEngine() }
                Button("Refresh") {
                    Task { await model.refreshEngineAndCatalog() }
                }
            }
            if let root = model.engineRoot {
                Text("Current checkout: \(root.path)")
                    .font(.caption)
                    .foregroundStyle(Color.readingSecondary)
                    .textSelection(.enabled)
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shown when the Python bridge has been silent for a few seconds, or when
/// the engine path is in Documents/Desktop/Downloads. An unanswered macOS
/// folder-permission prompt blocks the bridge in `open()` and, without this
/// hint, looks exactly like a hung app.
struct EngineAccessHint: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let folder = model.engineRoot.flatMap { Platform.protectedFolderName(for: $0) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(folder.map { "Allow access to your \($0) folder?" } ?? "Still waiting for the Python engine")
                    .font(.headline)
            }
            Text(hint(folder: folder))
                .font(.callout)
                .foregroundStyle(Color.readingSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Open Files & Folders Settings") { Platform.openFilesAndFoldersSettings() }
                    .buttonStyle(.borderedProminent)
                    .help("System Settings → Privacy & Security → Files & Folders")
                Button("Refresh") {
                    Task { await model.refreshEngineAndCatalog() }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: 520, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func hint(folder: String?) -> String {
        if let folder {
            return "The Python engine reads the checkout that lives in your \(folder) folder. macOS may be showing a permission prompt — click Allow. If you already dismissed it, open Files & Folders settings, enable SecurityAnalysisAgents, then press Refresh."
        }
        return "The engine is taking longer than expected. If macOS is showing a permission prompt, answer it and press Refresh."
    }
}

struct EngineStatusLine: View {
    @EnvironmentObject private var model: AppModel

    private var ready: Bool {
        model.engineRoot != nil && EngineLocator.pythonURL(in: model.engineRoot!) != nil && model.catalog != nil
    }

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(ready ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(ready ? "Engine ready" : "Engine not ready")
                    .font(.caption.weight(.medium))
                if let root = model.engineRoot {
                    Text(root.lastPathComponent)
                        .font(.caption2)
                        .foregroundStyle(Color.readingSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SettingsCard<Content: View>: View {
    let title: String
    let icon: String?
    private let content: Content

    init(_ title: String, icon: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(Color.readingSecondary)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.headline)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        )
    }
}

struct ReasoningControlsView: View {
    @EnvironmentObject private var model: AppModel
    let provider: ProviderInfo

    var body: some View {
        switch provider.id {
        case "google":
            Picker("Thinking mode", selection: $model.googleThinkingLevel) {
                Text("High (recommended)").tag("high")
                Text("Minimal / disabled").tag("minimal")
            }
        case "openai":
            Picker("Reasoning effort", selection: $model.openaiReasoningEffort) {
                Text("Medium (default)").tag("medium")
                Text("High (more thorough)").tag("high")
                Text("Low (faster)").tag("low")
            }
        case "anthropic":
            Picker("Effort level", selection: $model.anthropicEffort) {
                Text("High (recommended)").tag("high")
                Text("Medium (balanced)").tag("medium")
                Text("Low (faster, cheaper)").tag("low")
            }
        default:
            EmptyView()
        }
    }
}

import SwiftUI

struct MarkdownText: View {
    let content: String

    var body: some View {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            EmptyView()
        } else {
            Text(attributed)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var attributed: AttributedString {
        (try? AttributedString(markdown: content)) ?? AttributedString(content)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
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
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 82, alignment: .leading)
        .accessibilityElement(children: .combine)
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
                        .foregroundStyle(.secondary)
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
                .foregroundStyle(.secondary)
                .frame(maxWidth: 560)
            Text("In the project folder run:  make install")
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                .textSelection(.enabled)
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
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                        .foregroundStyle(.secondary)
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
                        .foregroundStyle(.secondary)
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

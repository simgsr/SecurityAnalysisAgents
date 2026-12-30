import SwiftUI

/// Editable provider-specific fields (base URL, Azure endpoint, AWS region, ...).
struct ProviderFieldsEditor: View {
    @EnvironmentObject private var model: AppModel
    let provider: ProviderInfo

    var body: some View {
        ForEach(provider.fields) { field in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(field.label)
                    .frame(width: 170, alignment: .leading)
                    .accessibilityHidden(true)
                TextField(field.placeholder.isEmpty ? field.label : field.placeholder, text: binding(for: field))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
                    .accessibilityLabel(field.label)
                if field.required {
                    Text("Required")
                        .font(.caption2)
                        .foregroundStyle(Color.readingSecondary)
                }
            }
        }
    }

    private func binding(for field: ProviderField) -> Binding<String> {
        if field.id == "base_url" && field.isRequestField {
            return Binding(
                get: {
                    model.providerPreference(for: provider).backendURL
                        ?? provider.defaultBaseURL
                        ?? ""
                },
                set: { value in
                    model.updateProviderPreference(for: provider) { preference in
                        preference.backendURL = value
                    }
                }
            )
        }
        return Binding(
            get: {
                model.providerPreference(for: provider).fieldValues[field.id]
                    ?? field.defaultValue
                    ?? ""
            },
            set: { value in
                model.updateProviderPreference(for: provider) { preference in
                    var values = preference.fieldValues
                    if value.isEmpty {
                        values.removeValue(forKey: field.id)
                    } else {
                        values[field.id] = value
                    }
                    preference.fieldValues = values
                }
            }
        )
    }
}

struct ModelFieldRow: View {
    @EnvironmentObject private var model: AppModel
    let title: String
    let provider: ProviderInfo
    let mode: String

    private var binding: Binding<String> {
        Binding(
            get: {
                mode == "deep"
                    ? model.providerPreference(for: provider).deepModel
                    : model.providerPreference(for: provider).quickModel
            },
            set: { value in
                model.updateProviderPreference(for: provider) { preference in
                    if mode == "deep" {
                        preference.deepModel = value
                    } else {
                        preference.quickModel = value
                    }
                }
            }
        )
    }

    private var options: [ModelOption] {
        if provider.id == "ollama" {
            return model.localOllamaModels.map {
                ModelOption(label: $0, value: $0)
            }
        }
        if provider.id == "ollama_cloud", !model.ollamaCloudModels.isEmpty {
            return model.ollamaCloudModels
        }
        var options = provider.modelOptions(for: mode)
        if provider.id == "openrouter", !model.openRouterModels.isEmpty {
            options = model.openRouterModels
        }
        return options
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .frame(width: 170, alignment: .leading)
            TextField("Model ID", text: binding)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
            if !options.isEmpty {
                Menu {
                    ForEach(options) { option in
                        Button(option.label) { binding.wrappedValue = option.value }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Choose a suggested model")
                .accessibilityLabel("Choose \(title.lowercased())")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

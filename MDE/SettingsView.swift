import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.fontFamily) private var fontFamily = SettingsDefault.fontFamily
    @AppStorage(SettingsKey.fontSize) private var fontSize = SettingsDefault.fontSize
    @AppStorage(SettingsKey.codeFontFamily) private var codeFontFamily = SettingsDefault.codeFontFamily
    @AppStorage(SettingsKey.codeFontSize) private var codeFontSize = SettingsDefault.codeFontSize
    @AppStorage(SettingsKey.theme) private var theme = SettingsDefault.theme

    @State private var families: [String] = []
    @State private var monospacedFamilies: [String] = []

    var body: some View {
        Form {
            Section("本文") {
                FontFamilyPicker(title: "フォント", systemLabel: "システム", families: families, selection: $fontFamily)
                FontSizeField(title: "フォントサイズ", value: $fontSize)
            }

            Section("コードブロック") {
                FontFamilyPicker(title: "フォント", systemLabel: "システム（等幅）", families: monospacedFamilies, selection: $codeFontFamily)
                FontSizeField(title: "フォントサイズ", value: $codeFontSize)
            }

            Section("外観") {
                Picker("テーマ", selection: $theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.label).tag(theme.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            families = FontCatalog.allFamilies()
            monospacedFamilies = FontCatalog.monospacedFamilies()
        }
        .onChange(of: theme) { _, newValue in
            AppTheme.apply(newValue)
        }
    }
}

private struct FontFamilyPicker: View {
    let title: String
    let systemLabel: String
    let families: [String]
    @Binding var selection: String

    var body: some View {
        Picker(title, selection: $selection) {
            Text(systemLabel).tag("")
            Divider()
            ForEach(families, id: \.self) { family in
                Text(family).tag(family)
            }
            // Keep a stored family selectable even if it is no longer installed.
            if !selection.isEmpty, !families.contains(selection) {
                Text(selection).tag(selection)
            }
        }
    }
}

private struct FontSizeField: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField("", value: clamped, format: .number.precision(.fractionLength(0)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 48)
                Text("pt")
                    .foregroundStyle(.secondary)
                Stepper("", value: clamped, in: SettingsDefault.fontSizeRange, step: 1)
                    .labelsHidden()
            }
        }
    }

    private var clamped: Binding<Double> {
        Binding(
            get: { value },
            set: { value = min(max($0.rounded(), SettingsDefault.fontSizeRange.lowerBound), SettingsDefault.fontSizeRange.upperBound) }
        )
    }
}

import AppKit
import MarkdownEngineCodeBlocks

/// UserDefaults keys shared by `@AppStorage` across the editor and the settings window.
enum SettingsKey {
    static let fontFamily = "editorFontFamily"
    static let fontSize = "editorFontSize"
    static let codeFontFamily = "codeFontFamily"
    static let codeFontSize = "codeFontSize"
    static let theme = "appTheme"
    static let showOutline = "showOutline"
}

enum SettingsDefault {
    /// Empty family = system font.
    static let fontFamily = ""
    static let fontSize: Double = 16
    /// Empty family = system monospaced font.
    static let codeFontFamily = ""
    static let codeFontSize: Double = 14
    static let theme = AppTheme.system.rawValue
    static let showOutline = false

    static let fontSizeRange: ClosedRange<Double> = 9...48
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "システム"
        case .light: return "ライト"
        case .dark: return "ダーク"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    @MainActor
    static func apply(_ rawValue: String) {
        NSApp.appearance = (AppTheme(rawValue: rawValue) ?? .system).appearance
    }
}

enum FontCatalog {
    static func allFamilies() -> [String] {
        NSFontManager.shared.availableFontFamilies
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func monospacedFamilies() -> [String] {
        let manager = NSFontManager.shared
        let fixedPitchNames = Set(manager.availableFontNames(with: .fixedPitchFontMask) ?? [])
        return allFamilies().filter { family in
            (manager.availableMembers(ofFontFamily: family) ?? []).contains { member in
                guard let name = member.first as? String else { return false }
                return fixedPitchNames.contains(name)
            }
        }
    }

    /// PostScript name of the regular member of `family`, or nil for the system font.
    static func postScriptName(forFamily family: String) -> String? {
        guard !family.isEmpty else { return nil }
        return NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 12)?.fontName
    }
}

/// `HighlighterSwiftBridge` boots a JavaScriptCore context, so one instance is
/// kept per code font instead of being rebuilt on every SwiftUI update.
@MainActor
enum HighlighterCache {
    private static var bridges: [String: HighlighterSwiftBridge] = [:]

    static func bridge(forCodeFontFamily family: String) -> HighlighterSwiftBridge {
        if let bridge = bridges[family] {
            return bridge
        }
        let fontNames = FontCatalog.postScriptName(forFamily: family).map { [$0] } ?? ["SF Mono", "Menlo"]
        let bridge = HighlighterSwiftBridge(preferredFontNames: fontNames)
        bridges[family] = bridge
        return bridge
    }
}

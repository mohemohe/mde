import SwiftUI
import MarkdownEngine

struct ContentView: View {
    @Binding var document: MarkdownDocument

    @AppStorage(SettingsKey.fontFamily) private var fontFamily = SettingsDefault.fontFamily
    @AppStorage(SettingsKey.fontSize) private var fontSize = SettingsDefault.fontSize
    @AppStorage(SettingsKey.codeFontFamily) private var codeFontFamily = SettingsDefault.codeFontFamily
    @AppStorage(SettingsKey.codeFontSize) private var codeFontSize = SettingsDefault.codeFontSize
    @AppStorage(SettingsKey.theme) private var theme = SettingsDefault.theme
    @AppStorage(SettingsKey.showOutline) private var showOutline = SettingsDefault.showOutline

    @State private var editorController = EditorController()

    /// Width of the centered writing column.
    private let columnWidth: CGFloat = 720
    private let outlineWidth: CGFloat = 220

    var body: some View {
        HStack(spacing: 0) {
            if showOutline {
                OutlineView(headings: HeadingParser.parse(document.text)) { heading in
                    editorController.jump(toHeadingAt: heading.id)
                }
                .frame(width: outlineWidth)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            GeometryReader { proxy in
                editor(width: proxy.size.width)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .background(EditorControllerAnchor(controller: editorController))
        .toolbar {
            OutlineToggle(isOn: $showOutline)
        }
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .onChange(of: theme, initial: true) { _, newValue in
            AppTheme.apply(newValue)
        }
    }

    private func editor(width: CGFloat) -> some View {
        NativeTextViewWrapper(
            text: $document.text,
            configuration: configuration(width: width),
            fontName: FontCatalog.postScriptName(forFamily: fontFamily) ?? "",
            fontSize: CGFloat(fontSize)
        )
        // The engine reads code-block metrics and services only when the view
        // is built, so changing them rebuilds the editor. The text binding survives.
        .id(EditorIdentity(codeFontFamily: codeFontFamily, codeFontSize: codeFontSize, fontSize: fontSize))
    }

    private func configuration(width: CGFloat) -> MarkdownEditorConfiguration {
        var config = MarkdownEditorConfiguration.default
        config.services.syntaxHighlighter = HighlighterCache.bridge(forCodeFontFamily: codeFontFamily)
        let codeScale = CGFloat(codeFontSize / max(fontSize, 1))
        config.codeBlock.fontSizeScale = codeScale
        config.inlineCode.fontSizeScale = codeScale
        // Centered column that still shrinks with narrow windows.
        // Vertical breathing room goes in the text inset, which the engine counts
        // in the content height. A scroll-view content inset would not be, and
        // would make even an empty document scrollable.
        config.textInsets = TextInsets(horizontal: max(32, floor((width - columnWidth) / 2)), vertical: 24)
        // Bottom overscroll only once the text overflows the viewport, so short
        // documents never become scrollable.
        config.overscroll.activationStartFraction = 1.0
        config.overscroll.activationRangeFraction = 0.25
        return config
    }
}

private struct EditorIdentity: Hashable {
    let codeFontFamily: String
    let codeFontSize: Double
    let fontSize: Double
}

/// Subtle gray toggle for the heading list, placed next to the traffic lights.
private struct OutlineToggle: ToolbarContent {
    @Binding var isOn: Bool

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            item.sharedBackgroundVisibility(.hidden)
        } else {
            item
        }
    }

    private var item: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isOn.toggle()
                }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isOn ? "見出しリストを隠す" : "見出しリストを表示")
        }
    }
}

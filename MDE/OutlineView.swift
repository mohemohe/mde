import SwiftUI

/// Heading list shown on the left edge of the window.
struct OutlineView: View {
    let headings: [HeadingItem]
    let onSelect: (HeadingItem) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if headings.isEmpty {
                    Text("見出しがありません")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                } else {
                    ForEach(headings) { heading in
                        OutlineRow(heading: heading) {
                            onSelect(heading)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.never)
    }
}

private struct OutlineRow: View {
    let heading: HeadingItem
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(heading.title)
                .font(.system(size: 12, weight: heading.level == 1 ? .semibold : .regular))
                .foregroundStyle(heading.level <= 2 ? .secondary : .tertiary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, CGFloat(heading.level - 1) * 12 + 8)
                .padding(.trailing, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.primary.opacity(isHovering ? 0.06 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(heading.title)
    }
}

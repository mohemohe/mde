import Foundation

struct HeadingItem: Identifiable, Equatable {
    /// Position in document order; used to find the same heading again in the
    /// editor's display text, whose offsets can differ from the stored text.
    let id: Int
    let level: Int
    let title: String
    /// UTF-16 offset of the heading line.
    let location: Int
}

enum HeadingParser {
    /// Collects ATX headings (`# Title`), skipping fenced code blocks.
    static func parse(_ text: String) -> [HeadingItem] {
        let ns = text as NSString
        var items: [HeadingItem] = []
        var fence: (marker: Character, count: Int)?

        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines]) { line, range, _, _ in
            guard let line else { return }
            let indent = line.prefix(while: { $0 == " " }).count
            guard indent <= 3 else { return }
            let body = line.dropFirst(indent)

            if let marker = body.first, marker == "`" || marker == "~" {
                let count = body.prefix(while: { $0 == marker }).count
                if count >= 3 {
                    if let open = fence {
                        if open.marker == marker, count >= open.count,
                           body.dropFirst(count).allSatisfy({ $0 == " " || $0 == "\t" }) {
                            fence = nil
                        }
                    } else {
                        fence = (marker, count)
                    }
                    return
                }
            }
            guard fence == nil else { return }

            let level = body.prefix(while: { $0 == "#" }).count
            guard (1...6).contains(level) else { return }
            let rest = body.dropFirst(level)
            guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return }

            let title = cleanTitle(String(rest))
            guard !title.isEmpty else { return }
            items.append(HeadingItem(id: items.count, level: level, title: title, location: range.location))
        }
        return items
    }

    private static func cleanTitle(_ raw: String) -> String {
        var title = raw.trimmingCharacters(in: .whitespaces)
        // Optional closing sequence: `## Title ##`
        if let closing = title.range(of: #"(^|[ \t])#+$"#, options: .regularExpression) {
            title = String(title[..<closing.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        title = title.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
        return title
    }
}

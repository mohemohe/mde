import AppKit
import SwiftUI
import MarkdownEngine

/// Drives the engine's text view from outside: jumping to headings and
/// keeping the caret on screen.
///
/// `NativeTextViewWrapper` exposes no scrolling API, so the text view is looked
/// up in the hosting window: it is the `NSTextView` whose delegate is the
/// engine's public `NativeTextViewCoordinator`.
///
/// The engine places the text view inside its own container document view.
/// AppKit's native `scrollRangeToVisible` cannot scroll through that container,
/// and the engine only reveals the caret itself in reading-column mode, so
/// without the caret following here typing past the bottom edge never scrolls.
@MainActor
final class EditorController {
    fileprivate weak var anchorView: NSView?

    private var observers: [NSObjectProtocol] = []
    private var lastSelection: NSRange?
    private var isRevealScheduled = false
    /// Set while a heading jump moves the caret, so its own animated scroll is not
    /// cut short by an immediate reveal.
    private var isJumping = false

    /// Space kept between the caret and the viewport edge when scrolling to it.
    private let revealMargin: CGFloat = 24

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSText.didChangeNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated { self?.textViewDidChange(note, isEdit: true) }
        })
        observers.append(center.addObserver(forName: NSTextView.didChangeSelectionNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated { self?.textViewDidChange(note, isEdit: false) }
        })
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver(_:))
    }

    // MARK: - Heading jump

    func jump(toHeadingAt index: Int) {
        guard let textView = findTextView() else { return }
        // Resolve offsets against the editor's own (display) text.
        let headings = HeadingParser.parse(textView.string)
        guard headings.indices.contains(index) else { return }
        scroll(textView, toLocation: headings[index].location)
    }

    private func findTextView() -> NSTextView? {
        guard let root = anchorView?.window?.contentView else { return nil }
        return Self.search(root)
    }

    private static func search(_ view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView, textView.delegate is NativeTextViewCoordinator {
            return textView
        }
        for subview in view.subviews {
            if let found = search(subview) {
                return found
            }
        }
        return nil
    }

    private func scroll(_ textView: NSTextView, toLocation location: Int) {
        let ns = textView.string as NSString
        let location = min(location, ns.length)
        var lineEnd = 0
        ns.getLineStart(nil, end: nil, contentsEnd: &lineEnd, for: NSRange(location: location, length: 0))

        isJumping = true
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: lineEnd, length: 0))
        isJumping = false

        guard let scrollView = textView.enclosingScrollView,
              let documentView = scrollView.documentView,
              let y = fragmentMinY(in: textView, at: location) else {
            textView.scrollRangeToVisible(NSRange(location: location, length: 0))
            return
        }

        let clipView = scrollView.contentView
        let pointInDocument = textView.convert(NSPoint(x: 0, y: y + textView.textContainerOrigin.y), to: documentView)
        let insets = scrollView.contentInsets
        let targetY = clampedScrollY(pointInDocument.y - insets.top - revealMargin, in: scrollView)
        let target = NSPoint(x: clipView.bounds.origin.x, y: targetY)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.allowsImplicitAnimation = true
            clipView.animator().setBoundsOrigin(target)
        } completionHandler: {
            scrollView.reflectScrolledClipView(clipView)
        }
    }

    /// Top of the layout fragment containing `location`, in text-container coordinates.
    private func fragmentMinY(in textView: NSTextView, at location: Int) -> CGFloat? {
        guard let layoutManager = textView.textLayoutManager,
              let contentManager = layoutManager.textContentManager,
              let textLocation = contentManager.location(contentManager.documentRange.location, offsetBy: location),
              let precedingRange = NSTextRange(location: contentManager.documentRange.location, end: textLocation) else {
            return nil
        }
        // Lay out everything above the heading so its position is exact.
        layoutManager.ensureLayout(for: precedingRange)
        var minY: CGFloat?
        layoutManager.enumerateTextLayoutFragments(from: textLocation, options: [.ensuresLayout]) { fragment in
            minY = fragment.layoutFragmentFrame.minY
            return false
        }
        return minY
    }

    // MARK: - Caret following

    private func textViewDidChange(_ note: Notification, isEdit: Bool) {
        guard let textView = note.object as? NSTextView,
              textView.delegate is NativeTextViewCoordinator,
              let window = anchorView?.window,
              textView.window === window else { return }

        let previous = lastSelection
        lastSelection = textView.selectedRange()

        // Follow edits and any caret movement not made with the mouse (keys,
        // menu commands). Mouse selection is left alone: the clicked point is
        // already visible and drag-selection has its own autoscroll in the engine.
        guard !isJumping, isEdit || NSEvent.pressedMouseButtons == 0 else { return }

        let selection = textView.selectedRange()
        // When a keyboard selection grows, follow the end that moved.
        let caret = (selection.length > 0 && previous?.location == selection.location)
            ? NSMaxRange(selection)
            : selection.location
        scheduleReveal(textView, location: caret)
    }

    /// Reveals on the next run-loop turn, after the engine has restyled the
    /// edit and grown its document view to the new content height.
    private func scheduleReveal(_ textView: NSTextView, location: Int) {
        guard !isRevealScheduled else { return }
        isRevealScheduled = true
        DispatchQueue.main.async { [weak self, weak textView] in
            guard let self else { return }
            self.isRevealScheduled = false
            guard let textView else { return }
            self.reveal(textView, location: location)
        }
    }

    private func reveal(_ textView: NSTextView, location: Int) {
        guard let scrollView = textView.enclosingScrollView,
              let documentView = scrollView.documentView,
              var caretRect = caretRectInDocument(textView, location: location, documentView: documentView) else {
            return
        }
        let clipView = scrollView.contentView
        let insets = scrollView.contentInsets
        let visibleTop = clipView.bounds.minY + insets.top
        let visibleBottom = clipView.bounds.maxY - insets.bottom
        guard caretRect.minY < visibleTop || caretRect.maxY > visibleBottom else { return }

        // Positions above the caret may still be estimates; settle layout up to
        // the caret before trusting the out-of-view verdict.
        settleLayout(in: textView, upTo: location)
        guard let settledRect = caretRectInDocument(textView, location: location, documentView: documentView) else { return }
        caretRect = settledRect

        let targetY: CGFloat
        if caretRect.minY < visibleTop {
            targetY = caretRect.minY - insets.top - revealMargin
        } else if caretRect.maxY > visibleBottom {
            targetY = caretRect.maxY - clipView.bounds.height + insets.bottom + revealMargin
        } else {
            return
        }
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: clampedScrollY(targetY, in: scrollView)))
        scrollView.reflectScrolledClipView(clipView)
    }

    /// The caret's line rect in document-view coordinates.
    private func caretRectInDocument(_ textView: NSTextView, location: Int, documentView: NSView) -> NSRect? {
        guard let layoutManager = textView.textLayoutManager,
              let contentManager = layoutManager.textContentManager else { return nil }
        let length = (textView.string as NSString).length
        // The document end may have no segment of its own; fall back to the
        // character before it.
        for offset in [min(location, length), max(0, min(location, length) - 1)] {
            guard let textLocation = contentManager.location(contentManager.documentRange.location, offsetBy: offset) else { continue }
            var segmentRect: NSRect?
            layoutManager.enumerateTextSegments(in: NSTextRange(location: textLocation), type: .standard, options: []) { _, frame, _, _ in
                if frame.height > 0 {
                    segmentRect = frame
                }
                return false
            }
            if let segmentRect {
                let origin = textView.textContainerOrigin
                return textView.convert(segmentRect.offsetBy(dx: origin.x, dy: origin.y), to: documentView)
            }
        }
        return nil
    }

    private func settleLayout(in textView: NSTextView, upTo location: Int) {
        guard let layoutManager = textView.textLayoutManager,
              let contentManager = layoutManager.textContentManager else { return }
        let length = (textView.string as NSString).length
        guard let end = contentManager.location(contentManager.documentRange.location, offsetBy: min(location + 1, length)),
              let range = NSTextRange(location: contentManager.documentRange.location, end: end) else { return }
        layoutManager.ensureLayout(for: range)
    }

    private func clampedScrollY(_ y: CGFloat, in scrollView: NSScrollView) -> CGFloat {
        let insets = scrollView.contentInsets
        let documentHeight = scrollView.documentView?.frame.height ?? 0
        let minY = -insets.top
        let maxY = max(minY, documentHeight - scrollView.contentView.bounds.height + insets.bottom)
        return min(max(y, minY), maxY)
    }
}

/// Invisible view that gives `EditorController` a handle on the hosting window.
struct EditorControllerAnchor: NSViewRepresentable {
    let controller: EditorController

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        controller.anchorView = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        controller.anchorView = nsView
    }
}

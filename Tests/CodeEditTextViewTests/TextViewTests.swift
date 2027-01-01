import Testing
import AppKit
@testable import CodeEditTextView

@Suite
@MainActor
struct TextViewTests {
    class MockDelegate: TextViewDelegate {
        var shouldReplaceContents: ((_ textView: TextView, _ range: NSRange, _ string: String) -> Bool)?

        func textView(_ textView: TextView, shouldReplaceContentsIn range: NSRange, with string: String) -> Bool {
            shouldReplaceContents?(textView, range, string) ?? true
        }
    }

    let textView: TextView
    let delegate: MockDelegate

    init() {
        textView = TextView(string: "Lorem Ipsum")
        delegate = MockDelegate()
        textView.delegate = delegate
    }

    @Test
    func delegateChangesText() {
        var hasReplaced = false
        delegate.shouldReplaceContents = { textView, _, _ -> Bool in
            if !hasReplaced {
                hasReplaced.toggle()
                textView.replaceCharacters(in: NSRange(location: 0, length: 0), with: " World ")
            }

            return true
        }

        textView.replaceCharacters(in: NSRange(location: 0, length: 0), with: "Hello")

        #expect(textView.string == "Hello World Lorem Ipsum")
        // available in test module
        textView.layoutManager.lineStorage.validateInternalState()
    }

    @Test
    func sharedTextStorage() {
        let storage = NSTextStorage(string: "Hello world")

        let textView1 = TextView(string: "")
        textView1.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        textView1.layoutSubtreeIfNeeded()
        textView1.setTextStorage(storage)

        let textView2 = TextView(string: "")
        textView2.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        textView2.layoutSubtreeIfNeeded()
        textView2.setTextStorage(storage)

        // Expect both text views to receive edited events from the storage
        #expect(textView1.layoutManager.lineCount == 1)
        #expect(textView2.layoutManager.lineCount == 1)

        storage.replaceCharacters(in: NSRange(location: 11, length: 0), with: "\nMore Lines\n")

        #expect(textView1.layoutManager.lineCount == 3)
        #expect(textView2.layoutManager.lineCount == 3)
    }

    @Test("Custom UndoManager class receives events")
    func customUndoManagerReceivesEvents() {
        let textView = TextView(string: "")

        textView.replaceCharacters(in: .zero, with: "Hello World")
        textView.undo(nil)

        #expect(textView.string == "")

        textView.redo(nil)

        #expect(textView.string == "Hello World")
    }

    @Test
    func typingPastTheRightEdgeScrollsAlong() throws {
        let frame = NSRect(x: 0, y: 0, width: 200, height: 100)
        let window = NSWindow(contentRect: frame, styleMask: [], backing: .buffered, defer: true)
        let scrollView = NSScrollView(frame: frame)
        let textView = TextView(string: "", wrapLines: false)
        textView.edgeInsets = HorizontalEdgeInsets(left: 8, right: 8)
        scrollView.documentView = textView
        window.contentView = scrollView
        textView.updateFrameIfNeeded()
        textView.selectionManager.setSelectedRange(.zero)
        for edit in [String(repeating: "0123456789", count: 10), "a", "b"] {
            textView.insertText(edit)
            let caret = try #require(textView.layoutManager.rectForOffset(textView.textStorage.length))
            #expect(caret.minX > 200)
            // Leaves room for the caret itself.
            #expect(textView.visibleRect.insetBy(dx: 2, dy: 0).contains(caret.origin), "\(edit)")
        }
    }
}

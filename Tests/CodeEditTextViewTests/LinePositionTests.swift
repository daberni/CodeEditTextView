import AppKit
import Testing
@testable import CodeEditTextView

@Suite
struct LinePositionTests {
    private func line(_ string: String, colored: Bool = false) -> CTLine {
        let text = NSMutableAttributedString(
            string: string,
            attributes: [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)]
        )
        if colored {
            for start in stride(from: 0, to: text.length - 3, by: 6) {
                let range = (string as NSString).rangeOfComposedCharacterSequences(for: NSRange(location: start, length: 3))
                text.addAttribute(.foregroundColor, value: NSColor.red, range: range)
            }
        }
        return CTLineCreateWithAttributedString(text)
    }

    /// Carets and clicks land where Core Text puts them.
    @Test(arguments: [
        "minified(a,b);x=y+z;",
        "\tlet a\t= 1",
        "很长,的行 ü é",
        "a e\u{0301}o\u{0308} b",
        "x 👩‍💻👍🏽 y 🇦🇹 z",
        "abc שלום def",
        "a\r\n"
    ], [false, true])
    func matchesCoreText(string: String, colored: Bool) {
        let line = line(string, colored: colored)
        let text = string as NSString
        var index = 0
        while index < text.length {
            #expect(abs(line.xPosition(forStringIndex: index) - CTLineGetOffsetForStringIndex(line, index, nil)) < 0.01, "\(index)")
            index = NSMaxRange(text.rangeOfComposedCharacterSequence(at: index))
        }
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        for xPos in stride(from: 0.3, to: width, by: 1.7) {
            let expected = CTLineGetStringIndexForPosition(line, CGPoint(x: xPos, y: 0))
            #expect(line.stringIndex(atX: xPos) == expected, "\(xPos)")
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func longLineIsSearchedAtOnce() {
        let line = line(String(repeating: "minified(a,b);", count: 30_000))
        let xPos = line.xPosition(forStringIndex: 300_000)
        #expect(line.stringIndex(atX: xPos + 0.1) == 300_000)
    }
}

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

    /// A strip of 30 points of what `draw` draws, from `xPos` of the line on.
    private func pixels(at xPos: CGFloat, flipped: Bool = false, draw: (CGContext) -> Void) throws -> Data {
        let image = try #require(CGContext(
            data: nil,
            width: 30,
            height: 24,
            bitsPerComponent: 8,
            bytesPerRow: 120,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if flipped {
            image.translateBy(x: 0, y: 24)
            image.scaleBy(x: 1, y: -1)
            image.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        }
        image.textPosition = CGPoint(x: -xPos, y: flipped ? 18 : 6)
        draw(image)
        return Data(bytes: try #require(image.data), count: 120 * 24)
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

    /// A strip of the line looks the same as when Core Text draws all of it.
    @Test(arguments: ["minified(a,b);x=y+z;", "a e\u{0301} 很长 👩‍💻 x y", "abc שלום def"], [false, true])
    func drawsTheVisiblePartLikeCoreText(string: String, colored: Bool) throws {
        let line = line(string, colored: colored)
        for xPos in stride(from: CGFloat(0), to: 160, by: 13) {
            let expected = try pixels(at: xPos) { CTLineDraw(line, $0) }
            let drawn = try pixels(at: xPos) { line.drawVisiblePart(in: $0, margin: 20, documentOffset: 0) { _ in [] } }
            #expect(drawn == expected, "\(xPos)")
        }
    }

    /// Colors asked for while drawing look the same as colors in the text, also in a part of the line and upside down.
    @Test(arguments: ["minified(a,b);x=y+z;", "\tlet a\t= 1", "a e\u{0301} 很长 👩‍💻 x y", "abc שלום def"], [false, true])
    func drawsColorsLikeCoreText(string: String, flipped: Bool) throws {
        let parts: [(range: NSRange, color: NSColor)] = [
            (NSRange(location: 0, length: 3), .red),
            (NSRange(location: 2, length: 4), .blue),
            (NSRange(location: 7, length: 100), .green)
        ]
        let attributes = [NSAttributedString.Key.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)]
        let text = NSMutableAttributedString(string: string, attributes: attributes)
        let plain = CTLineCreateWithAttributedString(text)
        for (range, color) in parts {
            let drawn = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
            text.addAttribute(.foregroundColor, value: color, range: drawn)
        }
        let colored = CTLineCreateWithAttributedString(text)
        for xPos in stride(from: CGFloat(0), to: 160, by: 13) {
            let expected = try pixels(at: xPos, flipped: flipped) { CTLineDraw(colored, $0) }
            let drawn = try pixels(at: xPos, flipped: flipped) {
                plain.drawVisiblePart(in: $0, margin: 20, documentOffset: 0) { _ in parts }
            }
            #expect(drawn == expected, "\(xPos)")
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func longLineIsSearchedAtOnce() {
        let line = line(String(repeating: "minified(a,b);", count: 30_000))
        let xPos = line.xPosition(forStringIndex: 300_000)
        #expect(line.stringIndex(atX: xPos + 0.1) == 300_000)
    }
}

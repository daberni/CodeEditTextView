import Testing
import AppKit
@testable import CodeEditTextView

class MockRenderDelegate: TextLayoutManagerRenderDelegate {
    var prepareForDisplay: ((
        _ textLine: TextLine,
        _ displayData: TextLine.DisplayData,
        _ range: NSRange,
        _ stringRef: NSTextStorage,
        _ markedRanges: MarkedRanges?
    ) -> Void)?

    var estimatedLineHeightOverride: (() -> CGFloat)?
    var foregroundColors: (NSRange) -> [(range: NSRange, color: NSColor)] = { _ in [] }

    func prepareForDisplay( // swiftlint:disable:this function_parameter_count
        textLine: TextLine,
        displayData: TextLine.DisplayData,
        range: NSRange,
        stringRef: NSTextStorage,
        markedRanges: MarkedRanges?,
        attachments: [AnyTextAttachment]
    ) {
        prepareForDisplay?(
            textLine,
            displayData,
            range,
            stringRef,
            markedRanges
        ) ?? textLine.prepareForDisplay(
            displayData: displayData,
            range: range,
            stringRef: stringRef,
            markedRanges: markedRanges,
            attachments: []
        )
    }

    func estimatedLineHeight() -> CGFloat? {
        estimatedLineHeightOverride?()
    }

    func foregroundColors(in range: NSRange) -> [(range: NSRange, color: NSColor)] {
        foregroundColors(range)
    }
}

@Suite
@MainActor
struct OverridingLayoutManagerRenderingTests {
    let mockDelegate: MockRenderDelegate
    let textView: TextView
    let textStorage: NSTextStorage
    let layoutManager: TextLayoutManager

    init() throws {
        textView = TextView(string: "A\nB\nC\nD")
        textView.frame = NSRect(x: 0, y: 0, width: 1000, height: 1000)
        textStorage = textView.textStorage
        layoutManager = try #require(textView.layoutManager)
        mockDelegate = MockRenderDelegate()
        layoutManager.renderDelegate = mockDelegate
    }

    @Test
    func overriddenLineHeight() {
        mockDelegate.prepareForDisplay = { textLine, displayData, range, stringRef, markedRanges in
            textLine.prepareForDisplay(
                displayData: displayData,
                range: range,
                stringRef: stringRef,
                markedRanges: markedRanges,
                attachments: []
            )
            // Update all text fragments to be height = 2.0
            textLine.lineFragments.forEach { fragmentPosition in
                let idealHeight: CGFloat = 2.0
                textLine.lineFragments.update(
                    atOffset: fragmentPosition.index,
                    delta: 0,
                    deltaHeight: -(fragmentPosition.height - idealHeight)
                )
                fragmentPosition.data.height = 2.0
                fragmentPosition.data.scaledHeight = 2.0
            }
        }

        layoutManager.invalidateLayoutForRect(NSRect(x: 0, y: 0, width: 1000, height: 1000))
        layoutManager.layoutLines(in: NSRect(x: 0, y: 0, width: 1000, height: 1000))

        // 4 lines, each 2px tall
        #expect(layoutManager.lineStorage.height == 8.0)

        // Edit some text

        textStorage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "0\n1\r\n2\r")
        layoutManager.layoutLines(in: NSRect(x: 0, y: 0, width: 1000, height: 1000))

        #expect(layoutManager.lineCount == 7)
        #expect(layoutManager.lineStorage.height == 14.0)
        layoutManager.lineStorage.validateInternalState()
    }

    @Test
    func overriddenEstimatedLineHeight() {
        // The layout manager should use the estimation from the render delegate, not the font size.
        mockDelegate.estimatedLineHeightOverride = {
            1.0
        }

        layoutManager.renderDelegate = mockDelegate

        #expect(layoutManager.estimateLineHeight() == 1.0)
        #expect(layoutManager.estimatedHeight() == 4.0) // 4 lines, each 1 high
    }

    /// Colors of the delegate show in the drawn text, for a range of the document and not of the line.
    @Test
    func delegateColorsTheDrawnText() throws {
        func redPixels() throws -> Int {
            let line = try #require(layoutManager.textLineForIndex(1))
            let fragment = try #require(line.data.lineFragments.first)
            let image = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 40,
                pixelsHigh: 40,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ))
            let context = try #require(NSGraphicsContext(bitmapImageRep: image)).cgContext
            layoutManager.lineFragmentRenderer.draw(lineFragment: fragment.data, in: context, yPos: 0)
            return (0..<1600).count {
                guard let color = image.colorAt(x: $0 % 40, y: $0 / 40) else { return false }
                return color.alphaComponent > 0.5 && color.redComponent > color.blueComponent + 0.3
            }
        }
        layoutManager.layoutLines(in: NSRect(x: 0, y: 0, width: 1000, height: 1000))
        #expect(try redPixels() == 0)

        mockDelegate.foregroundColors = { _ in [(NSRange(location: 2, length: 1), .red)] }
        #expect(try redPixels() > 0)

        mockDelegate.foregroundColors = { _ in [(NSRange(location: 0, length: 1), .red)] }
        #expect(try redPixels() == 0)
    }
}

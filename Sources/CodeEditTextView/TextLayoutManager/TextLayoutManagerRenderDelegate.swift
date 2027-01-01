//
//  TextLayoutManagerRenderDelegate.swift
//  CodeEditTextView
//
//  Created by Khan Winter on 4/10/25.
//

import AppKit

/// Provide an instance of this class to the ``TextLayoutManager`` to override how the layout manager performs layout
/// and display for text lines and fragments.
///
/// All methods on this protocol are optional, and default to the default behavior.
public protocol TextLayoutManagerRenderDelegate: AnyObject {
    func prepareForDisplay( // swiftlint:disable:this function_parameter_count
        textLine: TextLine,
        displayData: TextLine.DisplayData,
        range: NSRange,
        stringRef: NSTextStorage,
        markedRanges: MarkedRanges?,
        attachments: [AnyTextAttachment]
    )

    func estimatedLineHeight() -> CGFloat?

    /// Build the renderer used to draw every fragment laid out by this layout manager. Called once during layout
    /// manager init; to swap renderers at runtime set `TextLayoutManager.lineFragmentRenderer` directly.
    ///
    /// Return `nil` to use the default `LineFragmentRenderer`.
    func makeLineFragmentRenderer(
        textStorage: NSTextStorage?,
        invisibleCharacterDelegate: InvisibleCharactersDelegate?
    ) -> LineFragmentRenderer?

    func characterXPosition(in lineFragment: LineFragment, for offset: Int) -> CGFloat

    /// Colors to draw parts of the text in, over those in the text storage; a later one covers an earlier one.
    ///
    /// Asked for whenever a line fragment draws, so new colors take a redraw of the text and no layout.
    /// - Parameter range: The range in the document that draws.
    /// - Returns: Ranges in the document with their colors.
    func foregroundColors(in range: NSRange) -> [(range: NSRange, color: NSColor)]
}

public extension TextLayoutManagerRenderDelegate {
    func prepareForDisplay( // swiftlint:disable:this function_parameter_count
        textLine: TextLine,
        displayData: TextLine.DisplayData,
        range: NSRange,
        stringRef: NSTextStorage,
        markedRanges: MarkedRanges?,
        attachments: [AnyTextAttachment]
    ) {
        textLine.prepareForDisplay(
            displayData: displayData,
            range: range,
            stringRef: stringRef,
            markedRanges: markedRanges,
            attachments: attachments
        )
    }

    func estimatedLineHeight() -> CGFloat? {
        nil
    }

    func makeLineFragmentRenderer(
        textStorage: NSTextStorage?,
        invisibleCharacterDelegate: InvisibleCharactersDelegate?
    ) -> LineFragmentRenderer? {
        nil
    }

    func characterXPosition(in lineFragment: LineFragment, for offset: Int) -> CGFloat {
        lineFragment._xPos(for: offset)
    }

    func foregroundColors(in range: NSRange) -> [(range: NSRange, color: NSColor)] {
        []
    }
}

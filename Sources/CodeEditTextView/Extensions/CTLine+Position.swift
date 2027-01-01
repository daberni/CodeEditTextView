//
//  CTLine+Position.swift
//  CodeEditTextView
//

import AppKit

/// Core Text works out the carets of a line from its start for each of its own lookups, which hangs in a line of several
/// hundred thousand characters, and draws all of it wherever it is clipped. These look the glyphs up in their run instead.
extension CTLine {
    /// The x position of a character, as `CTLineGetOffsetForStringIndex` gives it.
    func xPosition(forStringIndex index: Int) -> CGFloat {
        let runs = glyphRuns
        guard runs.allSatisfy(\.isLeftToRight),
              let position = runs.firstIndex(where: { $0.characters.contains(index) }) else {
            return CTLineGetOffsetForStringIndex(self, index, nil)
        }
        let cluster = runs[position].cluster(containing: index)
        let end = cluster.endX ?? endX(ofRun: position, in: runs)
        let part = CGFloat(index - cluster.range.lowerBound) / CGFloat(cluster.range.count)
        return cluster.startX + part * (end - cluster.startX)
    }

    /// The character boundary nearest to an x position, as `CTLineGetStringIndexForPosition` gives it.
    func stringIndex(atX xPos: CGFloat) -> Int {
        let runs = glyphRuns
        guard runs.allSatisfy(\.isLeftToRight), let position = runs.lastIndex(where: { $0.startX <= xPos }) else {
            return CTLineGetStringIndexForPosition(self, CGPoint(x: xPos, y: 0))
        }
        let cluster = runs[position].cluster(atX: xPos)
        let end = cluster.endX ?? endX(ofRun: position, in: runs)
        return xPos < (cluster.startX + end) / 2 ? cluster.range.lowerBound : cluster.range.upperBound
    }

    /// Draws the glyphs inside the clipping area of the context. Glyphs may reach over their own advance by up to `margin`.
    /// - Parameters:
    ///   - documentOffset: What to add to an index in the line for the one in the document.
    ///   - colors: Asked for the range in the document that draws, and answers with the parts to draw in another color
    ///     than their own; a later one covers an earlier one.
    func drawVisiblePart(
        in context: CGContext,
        margin: CGFloat,
        documentOffset: Int,
        colors: (NSRange) -> [(range: NSRange, color: NSColor)]
    ) {
        let clip = context.boundingBoxOfClipPath
        let origin = context.textPosition
        let parts = visibleParts(in: (clip.minX - origin.x - margin)...(clip.maxX - origin.x + margin))
        guard let start = parts.map(\.characters.lowerBound).min(),
              let end = parts.map(\.characters.upperBound).max() else { return }
        let drawn = NSRange(location: start + documentOffset, length: end - start)
        var characterColors = [NSColor?](repeating: nil, count: drawn.length)
        for (range, color) in colors(drawn) {
            let colored = (range.location - drawn.location)..<(range.max - drawn.location)
            for index in colored.clamped(to: characterColors.indices) { characterColors[index] = color }
        }
        for part in parts {
            context.textPosition = origin
            part.run.draw(part.glyphs, in: context) { characterColors[$0 - start] }
        }
    }

    private func visibleParts(
        in visible: ClosedRange<CGFloat>
    ) -> [(run: CTRun, glyphs: Range<Int>, characters: Range<Int>)] {
        let runs = glyphRuns
        guard runs.allSatisfy(\.isLeftToRight) else { return runs.map { ($0, $0.glyphs, $0.characters) } }
        // A line may have a run per word, so the ones left of the visible part are skipped as a whole.
        let first = max(firstIndex(below: runs.count) { runs[$0].startX >= visible.lowerBound } - 1, 0)
        return runs[first...].prefix { $0.startX <= visible.upperBound }.map { run in
            let glyphs = run.glyphs(in: visible)
            return (run, glyphs, run.characters(of: glyphs))
        }
    }

    private var glyphRuns: [CTRun] {
        CTLineGetGlyphRuns(self) as? [CTRun] ?? []
    }

    private func endX(ofRun position: Int, in runs: [CTRun]) -> CGFloat {
        position + 1 < runs.count ? runs[position + 1].startX : CGFloat(CTLineGetTypographicBounds(self, nil, nil, nil))
    }
}

/// The glyphs that draw one character, or a few that are drawn as one.
private struct GlyphCluster {
    let range: Range<Int>
    let startX: CGFloat
    /// `nil` at the end of the run.
    let endX: CGFloat?
}

private extension CTRun {
    var isLeftToRight: Bool {
        CTRunGetStatus(self).isDisjoint(with: [.rightToLeft, .nonMonotonic])
    }

    var startX: CGFloat {
        xPosition(ofGlyph: 0)
    }

    var glyphs: Range<Int> {
        0..<CTRunGetGlyphCount(self)
    }

    var characters: Range<Int> {
        let range = CTRunGetStringRange(self)
        return range.location..<(range.location + range.length)
    }

    /// The glyphs that start in a stretch of the line, with the one before it that reaches into it.
    func glyphs(in visible: ClosedRange<CGFloat>) -> Range<Int> {
        let positions = positions(of: glyphs)
        let end = firstIndex(below: positions.count) { positions[$0].x > visible.upperBound }
        return max(firstIndex(below: end) { positions[$0].x >= visible.lowerBound } - 1, 0)..<end
    }

    /// The characters that glyphs of a run from left to right stand for.
    func characters(of glyphs: Range<Int>) -> Range<Int> {
        let end = glyphs.upperBound == self.glyphs.upperBound ? characters.upperBound : stringIndex(ofGlyph: glyphs.upperBound)
        return stringIndex(ofGlyph: glyphs.lowerBound)..<end
    }

    /// Draws glyphs, each in the color of its character; `nil` stands for the color of the run.
    func draw(_ glyphs: Range<Int>, in context: CGContext, color: (Int) -> NSColor?) {
        // Core Text draws the line under marked text, and only with the run's own attributes.
        let attributes = CTRunGetAttributes(self) as NSDictionary
        let isUnderlined = attributes[NSAttributedString.Key.underlineStyle] != nil
        let font = attributes[NSAttributedString.Key.font] as? NSFont
        let colors = stringIndices(of: glyphs).map { isUnderlined ? nil : color($0) }
        let positions = positions(of: glyphs)
        var fontGlyphs = [CGGlyph](repeating: 0, count: glyphs.count)
        CTRunGetGlyphs(self, CFRange(location: glyphs.lowerBound, length: glyphs.count), &fontGlyphs)
        let origin = context.textPosition
        var start = 0
        while start < glyphs.count {
            let drawn = colors[start]
            let end = colors[start...].firstIndex { $0 != drawn } ?? glyphs.count
            context.textPosition = origin
            if let drawn, let font {
                context.setFillColor(drawn.cgColor)
                CTFontDrawGlyphs(font, Array(fontGlyphs[start..<end]), Array(positions[start..<end]), end - start, context)
            } else {
                CTRunDraw(self, context, CFRange(location: glyphs.lowerBound + start, length: end - start))
            }
            start = end
        }
    }

    func cluster(containing stringIndex: Int) -> GlyphCluster {
        let indices = stringIndices(of: glyphs)
        let end = firstIndex(below: indices.count) { indices[$0] > stringIndex }
        let character = indices[max(end - 1, 0)]
        let start = firstIndex(below: indices.count) { indices[$0] >= character }
        let isLast = end == indices.count
        return GlyphCluster(
            range: character..<(isLast ? characters.upperBound : indices[end]),
            startX: xPosition(ofGlyph: start),
            endX: isLast ? nil : xPosition(ofGlyph: end)
        )
    }

    func cluster(atX xPos: CGFloat) -> GlyphCluster {
        let positions = positions(of: glyphs)
        let next = firstIndex(below: positions.count) { positions[$0].x > xPos }
        // The next glyph may belong to the same character, such as an accent.
        return cluster(containing: stringIndex(ofGlyph: max(next - 1, 0)))
    }

    // Core Text may go through the run from its start for each call, so many glyphs are asked for at once.

    private func stringIndices(of glyphs: Range<Int>) -> [Int] {
        var indices = [CFIndex](repeating: 0, count: glyphs.count)
        CTRunGetStringIndices(self, CFRange(location: glyphs.lowerBound, length: glyphs.count), &indices)
        return indices
    }

    private func stringIndex(ofGlyph glyph: Int) -> Int {
        stringIndices(of: glyph..<(glyph + 1))[0]
    }

    private func positions(of glyphs: Range<Int>) -> [CGPoint] {
        var positions = [CGPoint](repeating: .zero, count: glyphs.count)
        CTRunGetPositions(self, CFRange(location: glyphs.lowerBound, length: glyphs.count), &positions)
        return positions
    }

    private func xPosition(ofGlyph glyph: Int) -> CGFloat {
        positions(of: glyph..<(glyph + 1))[0].x
    }
}

/// The first index below `count` that meets a condition all indices after it meet as well; `count` if none does.
private func firstIndex(below count: Int, where condition: (Int) -> Bool) -> Int {
    var lower = 0
    var upper = count
    while lower < upper {
        let middle = (lower + upper) / 2
        if condition(middle) { upper = middle } else { lower = middle + 1 }
    }
    return lower
}

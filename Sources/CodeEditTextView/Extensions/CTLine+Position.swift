//
//  CTLine+Position.swift
//  CodeEditTextView
//

import AppKit

/// Core Text works out the carets of a line from its start for each of its own lookups, which hangs in a line of several
/// hundred thousand characters. These look the glyphs up in their run instead.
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

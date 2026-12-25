import XCTest
@testable import SwiftMath

//
//  Guards the caches that every size of a font shares, and the single CTLine of a run of text.
//

final class MTFontCacheTests: XCTestCase {
    
    let formulas = [
        "x", "\\sum_{k=0}^{12} \\frac{\\sqrt{k + 12}}{k!} = \\int_0^{12} e^{-t^2} dt",
        "\\left( \\frac{\\frac{a}{b}}{\\frac{c}{d}} \\right)^2_i", "\\hat{xyz} + \\sqrt[3]{x^{y^z}}",
        "\\begin{pmatrix} a & b \\\\ c & d \\end{pmatrix}", "\\sin^2 x + \\lim_{n \\to \\infty} a_n",
    ]
    
    func testCachedNamesMatchTheFontFile() {
        for name in MathFont.allCases.map(\.rawValue) {
            let font = MTFont(fontWithName: name, size: 16)
            for _ in 0..<2 {  // the second time round comes from the cache
                for glyph in 0..<CGGlyph(font.defaultCGFont.numberOfGlyphs) where glyph % 7 == 0 {
                    let glyphName = font.defaultCGFont.name(for: glyph) as? String ?? ""
                    XCTAssertEqual(font.get(nameForGlyph: glyph), glyphName)
                    XCTAssertEqual(font.get(glyphWithName: glyphName), font.defaultCGFont.getGlyphWithGlyphName(name: glyphName as CFString))
                }
            }
            XCTAssertEqual(font.get(glyphWithName: "no such glyph"), 0)
        }
    }
    
    func testCopiesHaveTheirOwnSize() {
        let font = MTFont(fontWithName: "latinmodern-math", size: 20)
        for size in stride(from: CGFloat(6), through: 60, by: 0.5) {  // more sizes than are kept
            let copy = font.copy(withSize: size)
            XCTAssertFalse(copy === font)
            XCTAssertEqual(copy.fontSize, size)
            XCTAssertEqual(copy.mathTable!.muUnit, size/18)
            XCTAssertEqual(font.shared(withSize: size).fontSize, size)
        }
        XCTAssertTrue(font.shared(withSize: 20) === font)
        XCTAssertEqual(font.fontSize, 20)
    }
    
    func testLayoutOnManyThreadsMatchesOneThread() {
        func layout(_ index: Int, _ font: MTFont) -> [CGFloat] {
            let list = MTMathListBuilder.build(fromString: formulas[index % formulas.count])
            let display = MTTypesetter.createLineForMathList(list, font: font.copy(withSize: CGFloat(10 + index % 40)), style: .display)!
            return [display.width, display.ascent, display.descent]
        }
        let count = 600
        let serialFont = MTFont(fontWithName: "latinmodern-math", size: 20)
        let expected = (0..<count).map { layout($0, serialFont) }
        let font = MTFont(fontWithName: "latinmodern-math", size: 20)  // nothing cached yet
        let lock = NSLock()
        var actual = [Int: [CGFloat]]()
        DispatchQueue.concurrentPerform(iterations: count) { index in
            let result = layout(index, font)
            lock.lock()
            actual[index] = result
            lock.unlock()
        }
        for index in 0..<count { XCTAssertEqual(actual[index], expected[index]) }
    }
    
    func testLineHasTheTextColour() {
        let label = MTMathUILabel()
        label.latex = "x + \\square"
        label.layout()
        func colours() -> [CGColor?] {
            label.displayList!.subDisplays.compactMap { $0 as? MTCTLineDisplay }.flatMap { CTLineGetGlyphRuns($0.line) as! [CTRun] }.map {
                XCTAssertNil((CTRunGetAttributes($0) as NSDictionary)[kCTForegroundColorFromContextAttributeName])
                return (CTRunGetAttributes($0) as NSDictionary)[kCTForegroundColorAttributeName] as! CGColor?
            }
        }
        for colour in [MTColor.red, MTColor.green] {
            label.textColor = colour
            XCTAssertFalse(colours().isEmpty)
            XCTAssertTrue(colours().allSatisfy { $0 == colour.cgColor })
        }
    }
    
    func testLineReadOnManyThreads() {
        for _ in 0..<50 {
            let label = MTMathUILabel()
            label.latex = "x + 1"
            label.layout()
            let line = label.displayList!.subDisplays[0] as! MTCTLineDisplay
            DispatchQueue.concurrentPerform(iterations: 8) { _ in
                XCTAssertEqual(CTLineGetGlyphCount(line.line), 3)
            }
        }
    }
}

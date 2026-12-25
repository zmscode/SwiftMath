//
//  MTCrashTests.swift
//
//  Formulas that used to stop the app while they were laid out.
//

import XCTest
@testable import SwiftMath

final class MTCrashTests: XCTestCase {
    
    func testScriptsOnAnOverline() {
        layOut("\\overline{x}^{y^2}")
        layOut("\\overline{x}_{a_i}")
        layOut("\\overline{x+y}^{-1}_{i+j}")
    }
    
    func testTextColourAroundSomethingOtherThanText() {
        layOut("a \\textcolor{#ff0000}{}")
        layOut("a \\textcolor{#ff0000}{\\frac{1}{2}}")
        layOut("a + \\textcolor{#ff0000}{\\sqrt{2}} + b")
    }
    
    private func layOut(_ latex:String, file:StaticString = #filePath, line:UInt = #line) {
        let label = MTMathUILabel()
        label.latex = latex
        label.layout()
        XCTAssertNil(label.error, file: file, line: line)
        XCTAssertGreaterThan(label.displayList?.width ?? 0, 0, file: file, line: line)
    }
}

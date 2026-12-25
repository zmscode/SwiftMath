
import Foundation
import CoreText

//
//  Created by Mike Griebling on 2022-12-31.
//  Translated from an Objective-C implementation by Kostub Deshmukh.
//
//  This software may be modified and distributed under the terms of the
//  MIT license. See the LICENSE file for details.
//

/// What every size of one font has in common. Core Graphics finds a glyph name by searching the
/// whole font file and Core Text reads the font's tables again for every new CTFont, while a formula
/// asks for the same few names and sizes for each list nested in it.
final class MTFontCache {
    
    /// The constants of the math table, bridged once instead of at every lookup.
    let constants: [String: NSNumber]
    
    private let lock = NSLock()
    private var ctFonts = [CGFloat: CTFont]()
    private var names = [CGGlyph: String]()
    private var glyphs = [String: CGGlyph]()
    
    init(mathTable:NSDictionary) {
        constants = mathTable["constants"] as? [String: NSNumber] ?? [:]
    }
    
    func ctFont(withSize size:CGFloat, from cgFont:CGFont) -> CTFont {
        lock.lock()
        defer { lock.unlock() }
        if let font = ctFonts[size] { return font }
        // Zooming goes through many sizes, so don't keep every one of them.
        if ctFonts.count >= 32 { ctFonts.removeAll() }
        let font = CTFontCreateWithGraphicsFont(cgFont, size, nil, nil)
        ctFonts[size] = font
        return font
    }
    
    func name(forGlyph glyph:CGGlyph, in cgFont:CGFont) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let name = names[glyph] { return name }
        let name = cgFont.name(for: glyph) as? String ?? ""
        names[glyph] = name
        return name
    }
    
    func glyph(withName name:String, in cgFont:CGFont) -> CGGlyph {
        lock.lock()
        defer { lock.unlock() }
        if let glyph = glyphs[name] { return glyph }
        let glyph = cgFont.getGlyphWithGlyphName(name: name as CFString)
        glyphs[name] = glyph
        return glyph
    }
}

public class MTFont {
    
    var defaultCGFont: CGFont!
    var ctFont: CTFont!
    var mathTable: MTFontMathTable?
    var rawMathTable: NSDictionary?
    /// Shared with every copy of this font. `MTFontV2` has none, its fonts come from `BundleManager`.
    private(set) var cache: MTFontCache?
    private var styleFonts = [CGFloat: MTFont]()
    private static let styleFontsLock = NSLock()
    
    init() {}
    
    /// `MTFont(fontWithName:)` does not load the complete math font, it only has about half the glyphs of the full math font.
    /// In particular it does not have the math italic characters which breaks our variable rendering.
    /// So we first load a CGFont from the file and then convert it to a CTFont.
    convenience init(fontWithName name: String, size:CGFloat) {
        self.init()
        //print("Loading font \(name)")
        let bundle = MTFont.fontBundle
        let fontPath = bundle.path(forResource: name, ofType: "otf")
        let fontDataProvider = CGDataProvider(filename: fontPath!)
        self.defaultCGFont = CGFont(fontDataProvider!)!
        //print("Num glyphs: \(self.defaultCGFont.numberOfGlyphs)")
        
        //print("Loading associated .plist")
        let mathTablePlist = bundle.url(forResource:name, withExtension:"plist")
        self.rawMathTable = NSDictionary(contentsOf: mathTablePlist!)
        self.cache = MTFontCache(mathTable: self.rawMathTable!)
        self.ctFont = self.cache!.ctFont(withSize: size, from: self.defaultCGFont)
        self.mathTable = MTFontMathTable(withFont:self, mathTable:rawMathTable!)
    }
    
    static var fontBundle:Bundle {
        // Uses bundle for class so that this can be access by the unit tests.
        Bundle(url: Bundle.swiftMath.url(forResource: "mathFonts", withExtension: "bundle")!)!
    }
    
    /** Returns a copy of this font but with a different size. */
    public func copy(withSize size: CGFloat) -> MTFont {
        let newFont = MTFont()
        newFont.defaultCGFont = self.defaultCGFont
        newFont.cache = self.cache
        newFont.ctFont = self.cache?.ctFont(withSize: size, from: self.defaultCGFont) ?? CTFontCreateWithGraphicsFont(self.defaultCGFont, size, nil, nil)
        newFont.rawMathTable = self.rawMathTable
        newFont.mathTable = MTFontMathTable(withFont: newFont, mathTable: newFont.rawMathTable!)
        return newFont
    }
    
    /// The same as `copy(withSize:)`, except that one size always gives the same font. Every list nested
    /// in a formula asks for the font at the size of its style.
    func shared(withSize size: CGFloat) -> MTFont {
        if size == self.fontSize { return self }
        Self.styleFontsLock.lock()
        defer { Self.styleFontsLock.unlock() }
        if let font = styleFonts[size] { return font }
        let font = self.copy(withSize: size)
        styleFonts[size] = font
        return font
    }
    
    func get(nameForGlyph glyph:CGGlyph) -> String {
        if let cache = cache { return cache.name(forGlyph: glyph, in: defaultCGFont) }
        let name = defaultCGFont.name(for: glyph) as? String
        return name ?? ""
    }
    
    func get(glyphWithName name:String) -> CGGlyph {
        if let cache = cache { return cache.glyph(withName: name, in: defaultCGFont) }
        return defaultCGFont.getGlyphWithGlyphName(name: name as CFString)
    }
    
    /** The size of this font in points. */
    public var fontSize:CGFloat { CTFontGetSize(self.ctFont) }
    
    deinit {
        self.ctFont = nil
        self.defaultCGFont = nil
    }
    
}

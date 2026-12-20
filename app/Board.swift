// The Stream Deck models: everything that differs between them stands here and nowhere else.
import AppKit

final class Board {
    let id, name, detail: String, products: [Int], cols, rows: Int
    let infobar, touch: Bool                // a small screen below the keys; two touch points with lights
    let panel: CGSize, first: CGPoint       // the whole display in its own pixels, and where its first key begins (simulated deck only)
    let px: Int                             // side of a key's picture
    let mini: Bool                          // speaks the Mini's own USB language (see Link.swift)
    let dials: Int                          // each has a field of 200 x 100 px on the touch strip above it
    let dx: CGFloat                         // from one column to the next, in key units
    let turn: Int                           // how pictures are turned before they are sent, degrees counterclockwise
    init(_ id: String, _ name: String, _ detail: String, _ products: [Int], cols: Int, rows: Int, infobar: Bool = false, touch: Bool = false, px: Int = 96, mini: Bool = false, dials: Int = 0, dx: CGFloat = 126, turn: Int = 180, panel: CGSize, first: CGPoint) {
        self.dials = dials; self.dx = dx; self.turn = turn
        self.id = id; self.name = name; self.detail = detail; self.px = px; self.mini = mini; self.products = products; self.cols = cols; self.rows = rows; self.infobar = infobar; self.touch = touch; self.panel = panel; self.first = first
    }
    static let neo = Board("neo", "Stream Deck Neo", "8 keys, Infobar and touch points", [0x009a], cols: 4, rows: 2, infobar: true, touch: true, panel: CGSize(width: 480, height: 320), first: CGPoint(x: 3, y: 9))
    static let xl = Board("xl", "Stream Deck XL", "32 keys, also the 32‑key Module", [0x006c, 0x008f, 0x00ba], cols: 8, rows: 4, panel: CGSize(width: 1024, height: 600), first: CGPoint(x: 23, y: 63))
    static let classic = Board("classic", "Stream Deck Classic", "15 keys: MK.2, 2019 and the 15‑key Module", [0x006d, 0x0080, 0x00a5, 0x00b9], cols: 5, rows: 3, px: 72, panel: CGSize(width: 480, height: 272), first: CGPoint(x: 15, y: 5))
    static let small = Board("mini", "Stream Deck Mini", "6 keys, also the 6‑key Module", [0x0063, 0x0090, 0x00b3, 0x00b8], cols: 3, rows: 2, px: 80, mini: true, panel: CGSize(width: 320, height: 240), first: CGPoint(x: 15, y: 27))
    // the gaps between the keys and the size of the dials are estimated, Elgato only gives the sizes of the pictures
    static let plus = Board("plus", "Stream Deck +", "8 keys, 4 dials and a touch strip", [0x0084], cols: 4, rows: 2, px: 120, dials: 4, dx: 160, turn: 0, panel: CGSize(width: 800, height: 480), first: CGPoint(x: 3.75, y: 60))
    static let plusXL = Board("plusxl", "Stream Deck + XL", "36 keys, 6 dials and a touch strip", [0x00c6], cols: 9, rows: 4, px: 112, dials: 6, dx: 114, turn: 90, panel: CGSize(width: 1280, height: 800), first: CGPoint(x: 43.5, y: 60))
    static let all = [neo, plus, classic, xl, plusXL, small]
    static func of(_ id: String?) -> Board { all.first { $0.id == id } ?? neo }
    /// the model in use. Changed only by App.use, on the main thread
    static var now = neo

    var keys: Int { cols * rows }
    /// number of the slot of the Infobar or the touch strip, right after the keys (no key ever has it). The touch points report as `keys` and `keys + 1`
    var bar: Int { keys }
    /// everything that shows a picture
    var slots: Range<Int> { 0..<keys + (infobar || dials > 0 ? 1 : 0) }
    func col(_ i: Int) -> Int { i % cols }
    func row(_ i: Int) -> Int { i / cols }
    func besides(_ a: Int, _ b: Int) -> Bool { abs(col(a) - col(b)) + abs(row(a) - row(b)) == 1 }
    /// the volume takes two keys: rows 1 and 2, 3 and 4 ... This is the upper key of such a pair; nil in a last row without a partner
    func pair(_ i: Int) -> Int? { let r = row(i) / 2 * 2; return r + 1 < rows ? r * cols + col(i) : nil }
    var pairs: [Int] { (0..<keys).filter { pair($0) == $0 } }

    // ---------- lengths in key units: a key is 96, the next one starts 126 further ----------
    func place(_ i: Int) -> CGRect {
        if i == bar { return dials > 0 ? strip : CGRect(x: 116, y: 262, width: 248, height: 58) }
        let x0 = dials > 0 ? (strip.width - dx * CGFloat(cols - 1) - 96) / 2 : 3
        return CGRect(x: x0 + dx * CGFloat(col(i)), y: CGFloat(9 + 126 * row(i)), width: 96, height: 96)
    }
    /// the touch strip, as wide as the deck
    var strip: CGRect { let z = 96 / CGFloat(px); return CGRect(x: 0, y: CGFloat(7 + 126 * rows), width: CGFloat(200 * dials) * z, height: 100 * z) }
    var width: CGFloat { dials > 0 ? strip.width.rounded(.up) : CGFloat(126 * cols - 24) }
    var height: CGFloat { infobar ? 320 : dials > 0 ? (strip.maxY + 8).rounded(.up) : CGFloat(126 * rows + 8) }
    /// rendered case for the window (docs/render), nil: a drawn one. It lies on top of the keys and is clear where the displays are
    private(set) lazy var art: CGImage? = self === Board.neo ? Glass.load((Bundle.main.resourcePath ?? "") + "/neo.heic") : nil
    /// where the display begins inside the deck in the window. The Neo has its real proportions there: 107 x 78 mm, keys 20 mm apart
    var pad: CGPoint { self === Board.neo ? CGPoint(x: 97, y: 74) : CGPoint(x: 24, y: 24) }
    var corner: CGFloat { self === Board.neo ? 108 : 38 }
    /// the deck in the window, with its frame
    var face: CGSize { self === Board.neo ? CGSize(width: 674, height: 491.4) : CGSize(width: width + 48, height: dials > 0 ? strip.maxY + 166 : CGFloat(126 * rows + 36)) }
    /// middle of a dial in the window's deck
    func knob(_ i: Int) -> CGPoint { CGPoint(x: 24 + strip.width / CGFloat(dials) * (CGFloat(i) + 0.5), y: strip.maxY + 92) }

    // ---------- files ----------
    var file: String { self === Board.neo ? "layout.json" : "layout-\(id).json" }
    var pageKey: String { self === Board.neo ? "page" : "page-\(id)" }
}

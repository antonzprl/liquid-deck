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
    let mm: Double                          // key units per millimetre: 126 are one row
    let size: SIMD2<Double>, up: Double, round: Double          // the face in mm, how far the middle of the keys lies above its middle, and its corners
    let low: SIMD2<Double>                  // how far the middles of the touch strip and of the dials lie below the middle of the keys, mm
    let step: CGFloat                       // from one dial to the next, in key units
    init(_ id: String, _ name: String, _ detail: String, _ products: [Int], cols: Int, rows: Int, infobar: Bool = false, touch: Bool = false, px: Int = 96, mini: Bool = false, dials: Int = 0, dx: CGFloat = 126, turn: Int = 180, panel: CGSize, first: CGPoint,
         mm: Double = 126 / 19.4, size: SIMD2<Double>, up: Double = 0, round: Double, low: SIMD2<Double> = SIMD2(0, 0), step: CGFloat = 0) {
        self.dials = dials; self.dx = dx; self.turn = turn; self.mm = mm; self.size = size; self.up = up; self.round = round; self.low = low; self.step = step
        self.id = id; self.name = name; self.detail = detail; self.px = px; self.mini = mini; self.products = products; self.cols = cols; self.rows = rows; self.infobar = infobar; self.touch = touch; self.panel = panel; self.first = first
    }
    // The size of every case is Elgato's number. The Neo was measured on photos of a real one. For the others the places of keys, strip and dials were measured
    // on Elgato's product pictures with the perspective taken out (keys are 19.4 mm apart on three of them), on the + in the 3D view of Elgato's shop.
    static let neo = Board("neo", "Stream Deck Neo", "8 keys, Infobar and touch points", [0x009a], cols: 4, rows: 2, infobar: true, touch: true, panel: CGSize(width: 480, height: 320), first: CGPoint(x: 3, y: 9), mm: 6.3, size: SIMD2(674 / 6.3, 78), up: 51.7 / 6.3, round: 108 / 6.3)
    static let xl = Board("xl", "Stream Deck XL", "32 keys, also the 32‑key Module", [0x006c, 0x008f, 0x00ba], cols: 8, rows: 4, panel: CGSize(width: 1024, height: 600), first: CGPoint(x: 23, y: 63), size: SIMD2(182, 112), up: -2.4, round: 5.8)
    static let classic = Board("classic", "Stream Deck Classic", "15 keys: MK.2, 2019 and the 15‑key Module", [0x006d, 0x0080, 0x00a5, 0x00b9], cols: 5, rows: 3, px: 72, panel: CGSize(width: 480, height: 272), first: CGPoint(x: 15, y: 5), size: SIMD2(118, 84), up: -2.8, round: 5.7)
    static let small = Board("mini", "Stream Deck Mini", "6 keys, also the 6‑key Module", [0x0063, 0x0090, 0x00b3, 0x00b8], cols: 3, rows: 2, px: 80, mini: true, panel: CGSize(width: 320, height: 240), first: CGPoint(x: 15, y: 27), size: SIMD2(84, 60), round: 5)
    // the keys of the + are further apart than the fields of its strip, those of the + XL reach further out than its strip. The simulated display of the + XL is 16 pixels wider than the real one: 126 units are a little more than its row
    static let plus = Board("plus", "Stream Deck +", "8 keys, 4 dials and a touch strip", [0x0084], cols: 4, rows: 2, px: 120, dials: 4, dx: 172, turn: 0, panel: CGSize(width: 800, height: 480), first: CGPoint(x: 17.5, y: 5), mm: 5.839, size: SIMD2(140, 135), up: 34.8, round: 9, low: SIMD2(37.8, 74), step: 172)
    static let plusXL = Board("plusxl", "Stream Deck + XL", "36 keys, 6 dials and a touch strip", [0x00c6], cols: 9, rows: 4, px: 112, dials: 6, dx: 126, turn: 90, panel: CGSize(width: 1296, height: 800), first: CGPoint(x: 4, y: 20), mm: 6.478, size: SIMD2(205, 182), up: 39.8, round: 8.5, low: SIMD2(56.7, 99.2), step: 186)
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

    // ---------- lengths in key units: a key is 96, the next row starts 126 further ----------
    func place(_ i: Int) -> CGRect {
        if i == bar { return dials > 0 ? strip : CGRect(x: 116, y: 262, width: 248, height: 58) }
        return CGRect(x: left + dx * CGFloat(col(i)), y: CGFloat(9 + 126 * row(i)), width: 96, height: 96)
    }
    /// all columns together, and where the first one begins
    private var across: CGFloat { dx * CGFloat(cols - 1) + 96 }
    private var left: CGFloat { dials > 0 ? ((width - across) / 2).rounded(.down) : 3 }
    /// middle of all keys
    private var middle: CGPoint { CGPoint(x: left + across / 2, y: 57 + 63 * CGFloat(rows - 1)) }
    /// the touch strip: 200 x 100 of its pixels for each dial
    var strip: CGRect { let z = 96 / CGFloat(px), w = CGFloat(200 * dials) * z; return CGRect(x: ((width - w) / 2).rounded(.down), y: (middle.y + low.x * mm - 50 * z).rounded(), width: w, height: 100 * z) }
    var width: CGFloat { dials > 0 ? max(CGFloat(200 * dials) * 96 / CGFloat(px), across).rounded(.up) : CGFloat(126 * cols - 24) }
    var height: CGFloat { infobar ? 320 : dials > 0 ? (strip.maxY + 8).rounded(.up) : CGFloat(126 * rows + 8) }
    /// the case for the window from Render, nil: a flat one. It lies on top of the keys and is clear where the displays are
    private(set) lazy var art: CGImage? = Render.front(self, Render.finish)
    /// its solid body
    private(set) lazy var solid = Solid(self)
    /// there is a case (safe to ask from every thread)
    static var cased: Bool { Render.shared != nil }
    /// the deck in the window with its case, in the proportions of the real one
    var face: CGSize { CGSize(width: size.x * mm, height: size.y * mm) }
    var corner: CGFloat { round * mm }
    /// where the display begins inside the deck in the window
    var pad: CGPoint { CGPoint(x: face.width / 2 - middle.x, y: face.height / 2 - up * mm - middle.y) }
    /// middle of a dial in the window's deck
    func knob(_ i: Int) -> CGPoint { CGPoint(x: face.width / 2 + step * (CGFloat(i) - CGFloat(dials - 1) / 2), y: pad.y + middle.y + low.y * mm) }

    // ---------- files ----------
    var file: String { self === Board.neo ? "layout.json" : "layout-\(id).json" }
    /// where its cut wallpapers lie. The + models have new ones since 2.27: until then their keys and their strip lay somewhere else
    var cuts: String { "\(BASE)/walls-\(id)" + (dials > 0 ? "-2" : "") }
    var pageKey: String { self === Board.neo ? "page" : "page-\(id)" }
}

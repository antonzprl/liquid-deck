// The tutorial: a walk through the real window. Everything but the part it is about goes dark, and that part can be used right away.
// It happens on a page of its own, so nobody's pages change, and at the end you keep that page or throw it away.
import SwiftUI

/// where the parts of the window are
struct TourSpots: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}
extension View { func spot(_ n: String) -> some View { anchorPreference(key: TourSpots.self, value: .bounds) { [n: $0] } } }

struct TourStep: Identifiable {
    enum Side { case middle, left, right, above, below }
    /// how things were when the step began
    struct Was { var buttons = 0, wall = "", bar = "", dials: [String] = [] }
    let id, title, icon: String, text: String
    var spots: [String] = [], side = Side.middle
    var task: String?                                        // what to try. It gets a check mark, but nobody has to
    var done: (Studio, Was) -> Bool = { _, _ in false }
    var ready: (Studio) -> Void = { _ in }

    /// the ones that fit the model in use
    static var all: [TourStep] {
        let b = Board.now
        var l = [
            TourStep(id: "add", title: "Add a Button", icon: "plus.square.fill", text: "On the left is everything your Stream Deck can do. Drag a button onto an empty key, or click the + on the key. Apps, files and links from the Finder or a browser can be dropped there too.", spots: ["library", "deck"], side: .below,
                     task: "Add any button", done: { s, w in s.page.slots.compactMap { $0 }.count > w.buttons }, ready: { $0.shelf = 0 }),
            TourStep(id: "press", title: "What a Button Does", icon: "hand.tap.fill", text: "Click a button and its settings appear here. A press, a hold and a double press can each do something else: open an app or a website, press a hotkey, run a Shortcut, or several things in a row. Further down are its name and icon.", spots: ["inspector", "deck"], side: .below,
                     task: "Click a button on the Stream Deck", done: { s, _ in s.chosen != nil }, ready: { $0.tab = 0; $0.pick = .page }),
            TourStep(id: "style", title: "Make It Yours", icon: "paintpalette.fill", text: "Style is for colors, the name and the glass of this one button. Own Glass gives it another glass than the rest of the page. If a hard edge in the wallpaper curls up behind a button, turn Bending down.", spots: ["inspector"], side: .left,
                     task: "Click Style", done: { s, _ in s.tab == 1 }, ready: { s in if s.chosen == nil, let i = s.page.slots.firstIndex(where: { $0 != nil }) { s.pick = .key(i) }; s.tab = 0 }),
            TourStep(id: "wall", title: "Wallpaper and Themes", icon: "photo.fill", text: "One picture lies behind all keys. Click beside the Stream Deck to get here. The ones with a play sign move, and Add… takes your own pictures, GIFs and videos. Themes change wallpaper, glass and colors together.", spots: ["inspector", "deck"], side: .below,
                     task: "Choose another wallpaper", done: { s, w in s.page.wall != w.wall }, ready: { $0.pick = .page; $0.tab = 0 })]
        if GlassLayer.works { l.append(TourStep(id: "glass", title: "The Glass", icon: "drop.fill", text: "Glass changes how all buttons look: from nearly invisible to thick crystal. Pick a style first, then move the sliders. Here it counts only for this page. All Pages, at the top, changes every one.", spots: ["inspector", "deck"], side: .below, task: "Click Glass and pick a style", done: { s, _ in s.tab == 1 }, ready: { $0.pick = .page; $0.tab = 0 })) }
        if b.infobar { l.append(TourStep(id: "bar", title: "The Infobar", icon: "rectangle.fill", text: "The small display below the keys shows the time, the song, the battery and more. Drag one of these onto it. The two lights beside it are buttons too: at first they go to the next and the last page.", spots: ["library", "deck"], side: .below, task: "Choose another Infobar", done: { s, w in s.page.bar.show != w.bar }, ready: { $0.pick = .page; $0.shelf = 1 })) }
        if b.dials > 0 { l.append(TourStep(id: "dials", title: "Dials", icon: "dial.medium.fill", text: "Click a dial to choose what it does: volume, music, the timer or a channel of Wave Link. Below that, Look has big bars, your own colors and text that moves.", spots: ["inspector", "deck"], side: .below, task: "Click a dial", done: { s, _ in if case .dial = s.pick { return true }; return false }, ready: { $0.pick = .page; $0.tab = 0 })) }
        l += [
            TourStep(id: "pages", title: "Pages", icon: "square.on.square.fill", text: "Make as many pages as you like, one for work and one for music, for example. Drag them into another order, double-click one to rename it, and right-click New Page for ready-made ones. In its settings, a page can open by itself with an app.", spots: ["pages"], side: .above),
            TourStep(id: "try", title: "Try It Out", icon: "cursorarrow.click.2", text: "In Edit, a click chooses a button. In Try, a click presses it, and it really does what it says. You can also hold a key on your real Stream Deck in Edit to choose its button here.", spots: ["deck", "mode"], side: .below,
                     task: "Click Try", done: { s, _ in s.trying }, ready: { $0.trying = false }),
            TourStep(id: "top", title: "Undo and Settings", icon: "gearshape.fill", text: "Everything saves by itself, and ⌘Z takes back any change. Behind the gear are screensavers, brightness, connections like Spotify and Wave Link, updates and the help page.", spots: ["top"], side: .below, ready: { $0.trying = false })]
        return l
    }
}

extension Studio {
    /// the first card only asks. Nothing changes before you say yes
    func showTour() { closeIcon(keep: false); trying = false; filling = nil; naming = nil; pick = .page; query = ""; if tour == nil || tour == -1 { tour = -1 }; raise() }
    var practiceAt: Int? { store.layout.pages.firstIndex { $0.practice == true } }
    /// while a step is about the practice page, nothing leads away from it: not the deck, not an app that comes to the front
    var pinned: Bool { guard let n = tour, n >= 0 else { return false }; let l = TourStep.all; return !l.indices.contains(n) || !["pages", "try"].contains(l[n].id) }
    func beginTour() {
        endTour(keep: false)                                  // one at a time
        let id = (store.layout.pages.map(\.id).max() ?? 0) + 1, b = Board.now
        var p = Page(id: id, name: "Practice", wall: "std-dusk"); p.touch.color = "match"; p.practice = true
        p.glass = store.layout.glass ?? GlassLook()           // its own, or a style you try would change all pages
        p.slots[b.cols] = Kind.all["focus"]?.make()
        if !b.touch && b.dials == 0 { p.slots[b.keys - 1] = Kind.all["folder"]?.make() }          // a way back to the other pages
        tourFrom = page.id; widely = false; store.beginPractice(p)
        show(store.layout.pages.count - 1); step(to: 0)
    }
    func step(to i: Int) {
        guard let at = practiceAt else { endTour(keep: true); return }
        if pageIndex != at { show(at); pageIndex = deck.page }
        filling = nil; naming = nil; if trying { trying = false }
        let l = TourStep.all; if l.indices.contains(i) { l[i].ready(self) }
        tourWas = .init(buttons: page.slots.compactMap { $0 }.count, wall: page.wall, bar: page.bar.show, dials: page.knobs); tour = i
    }
    func endTour(keep: Bool) {
        guard let n = tour else { return }
        let from = tourFrom, id = page.id, at = practiceAt; tour = nil; tourFrom = nil
        guard n >= 0 else { return }
        trying = false; pick = .page; shelf = 0; filling = nil; naming = nil
        if !keep, let at, pageIndex == at, let to = store.layout.pages.firstIndex(where: { $0.id == from }) ?? store.layout.pages.indices.first(where: { $0 != at }) { show(to) }
        let stay = !keep && page.id == id ? from ?? id : page.id
        store.endPractice(keep: keep)
        if let to = store.layout.pages.firstIndex(where: { $0.id == stay }), to != pageIndex { show(to) }
    }
}

struct TourView: View {
    @ObservedObject var s: Studio
    let spots: [String: CGRect], size: CGSize
    private let blue = Color(hex: "#0a84ff"), green = Color(hex: "#30d158")
    var body: some View {
        if let n = s.tour, !s.covered, s.desk == nil {
            let l = TourStep.all, step = l.indices.contains(n) ? l[n] : nil, holes = (step?.spots ?? []).compactMap { spots[$0] }.map { $0.insetBy(dx: -4, dy: -4) }
            ZStack(alignment: .topLeading) {
                let dark = Path { p in p.addRect(CGRect(origin: .zero, size: size)); for h in holes { p.addRoundedRect(in: h, cornerSize: CGSize(width: 24, height: 24), style: .continuous) } }
                dark.fill(.black.opacity(0.62), style: FillStyle(eoFill: true)).contentShape(dark, eoFill: true).onTapGesture { if ["wall", "glass", "dials"].contains(step?.id), s.pick != .page { s.tab = 0; s.pick = .page } }          // what it is about stays bright and can be used
                    .accessibilityHidden(true)
                ForEach(Array(holes.enumerated()), id: \.offset) { _, h in RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.5), lineWidth: 1.5).frame(width: h.width, height: h.height).offset(x: h.minX, y: h.minY).allowsHitTesting(false) }
                card(n, step, l.count).fixedSize(horizontal: false, vertical: true).modifier(Put(side: step?.side ?? .middle, hole: holes.first, size: size))
            }.font(.system(size: 13)).transition(.opacity)
        }
    }
    /// beside what it is about, and never outside the window
    private struct Put: ViewModifier {
        let side: TourStep.Side, hole: CGRect?, size: CGSize
        @State private var own = CGSize(width: 440, height: 170)
        func body(content: Content) -> some View {
            let h = hole ?? CGRect(x: size.width / 2, y: size.height / 2, width: 0, height: 0); var c = CGPoint(x: size.width / 2, y: size.height / 2)
            switch hole == nil ? .middle : side {
            case .middle: break
            case .left: c = CGPoint(x: h.minX - own.width / 2 - 14, y: size.height / 2)
            case .right: c = CGPoint(x: h.maxX + own.width / 2 + 14, y: size.height / 2)
            case .above: c = CGPoint(x: h.midX, y: h.minY - own.height / 2 - 14)
            case .below: c.y = h.maxY > size.height / 2 ? size.height : h.maxY + own.height / 2 + 14; if h.maxY <= size.height / 2 { c.x = h.midX }
            }
            c.x = min(size.width - own.width / 2 - 14, max(own.width / 2 + 14, c.x)); c.y = min(size.height - own.height / 2 - 14, max(own.height / 2 + 14, c.y))
            return content.onGeometryChange(for: CGSize.self) { $0.size } action: { own = $0 }.position(c)
        }
    }
    @ViewBuilder private func card(_ n: Int, _ step: TourStep?, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let step {
                let ok = s.page.practice == true && step.done(s, s.tourWas)
                HStack(spacing: 9) { Image(systemName: step.icon).font(.system(size: 16, weight: .semibold)); Text(step.title).font(.system(size: 17, weight: .bold)); Spacer(minLength: 8); Text("\(n + 1) of \(count)").foregroundStyle(.white.opacity(0.55)).monospacedDigit() }
                Text(step.text).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                if let t = step.task { Label(ok ? "Done" : t, systemImage: ok ? "checkmark.circle.fill" : "circle").fontWeight(.medium).foregroundStyle(ok ? green : Color(hex: "#64b5ff")).accessibilityLabel(ok ? "\(t), done" : "Try it: \(t)") }
                HStack(spacing: 8) {
                    big("End", .white.opacity(0.14)) { s.endTour(keep: false) }.frame(width: 76)
                    Spacer(minLength: 0)
                    if n > 0 { big("Back", .white.opacity(0.14)) { s.step(to: n - 1) }.frame(width: 76) }
                    big(n + 1 < count ? "Next" : "Finish", blue) { s.step(to: n + 1) }.keyboardShortcut(.defaultAction).frame(width: 96)
                }
            } else if n < 0 {
                head("graduationcap.fill", "Take the Tour", "In about three minutes you learn everything important, right here in the window. You try it on a practice page, your own pages stay as they are.")
                HStack(spacing: 8) { big("Not Now", .white.opacity(0.14)) { s.endTour(keep: true) }; big("Start", blue) { s.beginTour() }.keyboardShortcut(.defaultAction) }
                Text("You find it again in the Help menu.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity)
            } else {
                head("checkmark.seal.fill", "That’s It", "Do you want to keep the practice page? If a question comes up, open Liquid Deck Help in the Help menu.")
                HStack(spacing: 8) { big("Delete Page", .white.opacity(0.14)) { s.endTour(keep: false) }; big("Keep Page", blue) { s.endTour(keep: true) }.keyboardShortcut(.defaultAction) }
            }
        }
        .padding(18).frame(width: 440).background(.black.opacity(0.55), in: .rect(cornerRadius: 24, style: .continuous))
        .glassEffect(.regular.tint(.black.opacity(0.4)), in: .rect(cornerRadius: 24, style: .continuous)).shadow(color: .black.opacity(0.4), radius: 20, y: 8)
    }
    private func head(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 34, weight: .semibold)).frame(height: 42); Text(title).font(.system(size: 22, weight: .bold))
            Text(text).font(.system(size: 14)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity).padding(.vertical, 6)
    }
    private func big(_ t: String, _ c: Color, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity).frame(height: 32).background(c, in: .rect(cornerRadius: 10, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}

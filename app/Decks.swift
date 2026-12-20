// Choosing a Stream Deck: the ones you have, and models to set up without owning them.
import SwiftUI

struct DecksPanel: View {
    @ObservedObject var s: Studio
    var body: some View {
        Head(title: "Stream Decks", detail: "One is in use at a time. Each model keeps its own pages") { EmptyView() }
        VStack(spacing: 9) {
            Text("Yours").title()
            ForEach(s.boards, id: \.id) { b in DeckRow(s: s, b: b, mine: true) }
        }
        let more = Board.all.filter { b in !s.boards.contains { $0 === b } }
        if !more.isEmpty {
            VStack(spacing: 9) {
                Text("Add").title()
                ForEach(more, id: \.id) { b in DeckRow(s: s, b: b, mine: false) }
            }
        }
        Text("You don't need the hardware to set one up: use Try above the deck to press its buttons. Plug that model in later and it shows these pages.")
            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
    }
}
struct DeckRow: View {
    @ObservedObject var s: Studio
    let b: Board, mine: Bool
    @State private var over = false
    var body: some View {
        let now = b === Board.now, here = s.here.contains { $0 === b }
        HStack(spacing: 11) {
            DeckIcon(b: b).frame(width: 52, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(b.name.replacingOccurrences(of: "Stream Deck ", with: "")).fontWeight(.medium).lineLimit(1)
                    if b !== Board.neo { Text("Beta").font(.system(size: 9.5, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 1.5).background(.white.opacity(0.16), in: .capsule) }
                }
                Text(mine ? (here ? (now && s.connected ? "Connected" : "Plugged in") : "Not connected") : b.detail).font(.system(size: 11)).foregroundStyle(mine && here ? Color(hex: "#30d158") : .white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !mine { Image(systemName: "plus").fontWeight(.semibold) }
            else if now { Image(systemName: "checkmark").fontWeight(.semibold) }
            else if over && !here { Button { s.forget(b) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.white.opacity(0.6)) }.buttonStyle(.plain).help("Remove from this list. Its pages are kept in case you add it again").accessibilityLabel("Remove \(b.name)") }
        }
        .padding(9).background(.white.opacity(now ? 0.16 : over ? 0.11 : 0.06), in: .rect(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle()).onHover { over = $0 }.onTapGesture { s.choose(b) }
        .contextMenu { if mine && !now && !here { Button("Remove from List") { s.forget(b) } } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { s.choose(b) }
    }
}
/// the model as a small drawing
struct DeckIcon: View {
    let b: Board
    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / b.face.width, g.size.height / b.face.height)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: b.corner * k, style: .continuous).fill(Color(hex: "#2a2b30")).overlay(RoundedRectangle(cornerRadius: b.corner * k, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 0.7))
                ForEach(b.slots, id: \.self) { i in
                    let r = b.place(i).offsetBy(dx: b.pad.x, dy: b.pad.y)
                    RoundedRectangle(cornerRadius: 20 * k, style: .continuous).fill(.white.opacity(0.75)).frame(width: r.width * k, height: r.height * k).offset(x: r.minX * k, y: r.minY * k)
                }
                ForEach(0..<b.dials, id: \.self) { i in Circle().fill(.white.opacity(0.45)).frame(width: 92 * k, height: 92 * k).position(x: b.knob(i).x * k, y: b.knob(i).y * k) }
            }.frame(width: b.face.width * k, height: b.face.height * k).frame(width: g.size.width, height: g.size.height)
        }
    }
}

// The kinds of Infobar: previews in the library, dragging them onto the Neo (other models have none).
import SwiftUI

struct BarKind: Identifiable {
    let id, name, icon, detail: String
    static let all = [
        BarKind(id: "auto", name: "Automatic", icon: "sparkles", detail: "The timer, the song or your Claude usage, whatever matters right now."),
        BarKind(id: "clock", name: "Clock and Date", icon: "calendar", detail: "Like the Lock Screen."),
        BarKind(id: "big", name: "Big Clock", icon: "clock", detail: "Only the time, as large as it fits."),
        BarKind(id: "usage", name: "Clock and Usage", icon: "chart.bar.fill", detail: "Your 5-hour and weekly Claude usage."),
        BarKind(id: "music", name: "Now Playing", icon: "music.note", detail: "The current song. Shows the clock while nothing plays."),
        BarKind(id: "timer", name: "Focus Timer", icon: "timer", detail: "The running timer. Shows the clock while it's off."),
        BarKind(id: "battery", name: "Clock and Battery", icon: "battery.75percent", detail: "How full your Mac is."),
        BarKind(id: "text", name: "Your Own Text", icon: "textformat", detail: "A name, a reminder, anything short.")]
    static func of(_ id: String) -> BarKind { all.first { $0.id == id } ?? all[0] }
}

/// a small Infobar on the page's wallpaper, with example contents
struct BarSample: View {
    @Environment(\.look) private var look
    let kind: BarKind, wall: String, width: CGFloat
    var text = ""
    var body: some View {
        let k = width / 248
        ZStack {
            if let w = GlassRoom.backdrop(Walls.slices(wall), Board.now.bar) { Image(decorative: w, scale: 2).resizable().interpolation(.high) } else { Color(hex: "#1b1c20") }
            if GlassLayer.works { SceneView(input: { var i = SceneInput(); i.form = .bar; i.look = look; i.below = Walls.slices(wall); return i }(), unit: k) }
            contents.frame(width: 200, height: 42).scaleEffect(k).frame(width: 200 * k, height: 42 * k)
        }
        .frame(width: width, height: 58 * k).clipShape(.rect(cornerRadius: 11 * k, style: .continuous)).foregroundStyle(.white)
    }
    private var dim: Color { .white.opacity(0.6) }
    private func time(_ z: CGFloat) -> some View { Text(Date(), format: Connections.h12 ? .dateTime.hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits) : .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)).environment(\.locale, Locale(identifier: Connections.h12 ? "en_US" : "de_DE")).font(.system(size: z, weight: .semibold)).monospacedDigit().fixedSize() }
    private func bar(_ f: CGFloat, _ c: Color) -> some View { Capsule().fill(.white.opacity(0.2)).frame(width: 66, height: 7).overlay(alignment: .leading) { Capsule().fill(c).frame(width: 66 * f) } }
    @ViewBuilder private var contents: some View {
        switch kind.id {
        case "clock": VStack(spacing: -2) { Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide)).environment(\.locale, Locale(identifier: Connections.monthFirst ? "en_US" : "en_GB")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(dim); time(24) }
        case "big": time(34)
        case "usage": HStack { time(26); Spacer(); VStack(spacing: 8) { bar(0.5, Color(hex: "#30d158")); bar(0.75, Color(hex: "#ff9f0a")) } }
        case "music": HStack(spacing: 9) { time(26); Spacer(minLength: 0); RoundedRectangle(cornerRadius: 7, style: .continuous).fill(LinearGradient(colors: [Color(hex: "#ff375f"), Color(hex: "#bf5af2")], startPoint: .top, endPoint: .bottom)).frame(width: 30, height: 30).overlay(Image(systemName: "music.note").font(.system(size: 13, weight: .semibold))); VStack(alignment: .leading, spacing: 1) { Text("Song").font(.system(size: 12, weight: .semibold)); Text("Artist").font(.system(size: 10.5)).foregroundStyle(dim) } }
        case "timer": HStack { time(26); Spacer(); Group { Image(systemName: "timer").font(.system(size: 16, weight: .semibold)); Text("24:59").font(.system(size: 18, weight: .semibold)).monospacedDigit() }.foregroundStyle(Color(hex: "#ff9f0a")) }
        case "battery": HStack { time(26); Spacer(); Image(systemName: "battery.75percent").font(.system(size: 18, weight: .medium)); Text("82%").font(.system(size: 15, weight: .semibold)).monospacedDigit() }
        case "text": Text(text.isEmpty ? "Your text" : text).font(.system(size: 18, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
        default: HStack(spacing: 14) { Image(systemName: "timer").foregroundStyle(Color(hex: "#ff9f0a")); Image(systemName: "music.note"); Image(systemName: "chart.bar.fill").foregroundStyle(Color(hex: "#30d158")); time(24) }.font(.system(size: 18, weight: .semibold))
        }
    }
}
struct BarItem: View {
    @ObservedObject var s: Studio
    let kind: BarKind
    @State private var over = false
    var body: some View {
        let on = s.page.bar.show == kind.id
        VStack(spacing: 5) {
            BarSample(kind: kind, wall: s.page.wall, width: 206, text: s.page.bar.text ?? "")
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(.white, lineWidth: 2.5).opacity(on ? 1 : 0))
                .scaleEffect(over ? 1.03 : 1).animation(.pop, value: over)
            Text(kind.name).font(.system(size: 11)).foregroundStyle(.white.opacity(on ? 1 : 0.7))
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle()).onHover { over = $0 }
        .gesture(DragGesture(minimumDistance: 5, coordinateSpace: .named("win"))
            .onChanged { g in s.barDrag = (kind.id, g.location) }.onEnded { g in s.dropBar() })
        .onTapGesture { s.setBar(kind.id) }.help(kind.detail)
        .accessibilityElement(children: .ignore).accessibilityLabel("Infobar: \(kind.name)").accessibilityAddTraits(.isButton).accessibilityAction { s.setBar(kind.id) }
    }
}
/// tells you that everything is saved; a click (or ⌘S) saves right now
struct SaveChip: View {
    @ObservedObject var store: Store
    @State private var flash = false
    var body: some View {
        Button { store.saveNow() } label: {
            HStack(spacing: 6) {
                switch store.state {
                case .saving: ProgressView().controlSize(.mini).frame(width: 14); Text("Saving…")
                case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: "#ff9f0a")); Text("Not Saved")
                case .saved: Image(systemName: "checkmark.circle.fill").foregroundStyle(flash ? Color(hex: "#30d158") : .white.opacity(0.7)).symbolEffect(.bounce, value: store.count); Text("Saved")
                }
            }.fontWeight(.medium).frame(width: 92, height: 30).contentShape(Capsule())
        }
        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule)
        .help(store.state == .failed ? "Your changes couldn't be saved. Click to try again" : "Everything is saved automatically. Click or press ⌘S to save right now" + (store.last.map { "\nLast saved at " + $0.formatted(date: .omitted, time: .standard) } ?? ""))
        .onChange(of: store.count) { flash = true; let n = store.count; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if n == store.count { withAnimation(.easeOut(duration: 0.5)) { flash = false } } } }
    }
}

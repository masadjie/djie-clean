import SwiftUI

struct LensEntry: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let count: Int
    let isDir: Bool
}

extension FS {
    /// Allocated size and number of files inside (recursive).
    static func sizeAndCount(of url: URL) -> (Int64, Int) {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return (0, 0) }
        if !isDir.boolValue { return (size(of: url), 1) }
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { return (0, 0) }
        var total: Int64 = 0, n = 0
        for case let f as URL in e {
            guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? 0); n += 1
        }
        return (total, n)
    }
}

@MainActor
final class SpaceLensModel: ObservableObject {
    static let shared = SpaceLensModel()
    @Published var path: [URL] = []
    @Published var forward: [URL] = []
    @Published var entries: [LensEntry] = []
    @Published var pending = 0
    @Published var selection: Set<String> = []
    private var cache: [String: [LensEntry]] = [:]
    private var task: Task<Void, Never>?

    var current: URL? { path.last }
    var total: Int64 { entries.reduce(0) { $0 + $1.size } }
    var items: Int { entries.reduce(0) { $0 + $1.count } }
    var selectedEntries: [LensEntry] { entries.filter { selection.contains($0.id) } }

    func start(_ url: URL) { path = []; forward = []; selection = []; open(url) }

    func open(_ url: URL, push: Bool = true) {
        if push { path.append(url); forward = [] }
        task?.cancel()
        if let c = cache[url.path] { withAnimation(.spring(response: 0.5)) { entries = c }; pending = 0; return }
        let kids = (try? FS.fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [])) ?? []
        entries = []
        pending = kids.count
        task = Task {
            await withTaskGroup(of: LensEntry?.self) { group in
                var it = kids.makeIterator()
                func addNext() -> Bool {
                    guard let k = it.next() else { return false }
                    group.addTask {
                        if Task.isCancelled { return nil }
                        let isDir = (try? k.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        let (s, n) = FS.sizeAndCount(of: k)
                        return LensEntry(url: k, size: s, count: n, isDir: isDir)
                    }
                    return true
                }
                var running = 0
                while running < 8, addNext() { running += 1 }
                // Results are collected and shown in small batches: re-laying out the map
                // for every single folder made the view stutter.
                var buffer: [LensEntry] = []
                var lastFlush = Date()
                for await e in group {
                    guard !Task.isCancelled else { return }
                    if let e, e.size > 0 { buffer.append(e) }
                    pending -= 1
                    _ = addNext()
                    if !buffer.isEmpty && (Date().timeIntervalSince(lastFlush) > 0.35 || pending == 0) {
                        let add = buffer; buffer = []; lastFlush = Date()
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                            entries = (entries + add).sorted { $0.size > $1.size }
                        }
                    }
                }
                if !buffer.isEmpty { withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { entries = (entries + buffer).sorted { $0.size > $1.size } } }
            }
            if !Task.isCancelled { cache[url.path] = entries }
        }
    }

    func back() {
        guard path.count > 1 else { return }
        forward.append(path.removeLast())
        open(path.last!, push: false)
    }
    func goForward() {
        guard let f = forward.popLast() else { return }
        path.append(f)
        open(f, push: false)
    }
    func jump(to index: Int) {
        guard index < path.count - 1 else { return }
        forward = []
        path = Array(path.prefix(index + 1))
        open(path[index], push: false)
    }
    func invalidate() { for p in path { cache[p.path] = nil } }
}

// MARK: - View

struct SpaceLensView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = SpaceLensModel.shared
    @ObservedObject var mon = SystemMonitor.shared
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 14) {
            if m.path.isEmpty { startScreen } else { lens }
        }
        .onAppear { mon.start() }
        .onDisappear { mon.stop() }
        .confirmationDialog(L("Pindahkan {} item ({}) ke Trash?", m.selection.count, m.selectedEntries.reduce(Int64(0)) { $0 + $1.size }.bytes),
                            isPresented: $confirm) {
            Button(L("Pindahkan ke Trash"), role: .destructive) {
                let items = m.selectedEntries.map { CleanItem(name: $0.url.lastPathComponent, urls: [$0.url], size: $0.size, kind: nil) }
                Task {
                    let r = await Task.detached { Cleaner.trash(items) }.value
                    state.freedThisSession += r.freed
                    state.toast = r.failed.isEmpty ? L("{} dipindahkan ke Trash.", r.freed.bytes) : L("{} item gagal (butuh izin).", r.failed.count)
                    if r.failed.isEmpty { state.celebrate += 1 }
                    m.selection = []
                    m.invalidate()
                    if let c = m.current { m.open(c, push: false) }
                }
            }
        } message: { Text(L("Periksa dulu isinya. Masih bisa dikembalikan dari Trash.")) }
    }

    // MARK: start

    private var startScreen: some View {
        VStack(spacing: 18) {
            Hero(module: .spaceLens, title: L("Peta Ruang"),
                 subtitle: L("Lihat isi disk sebagai peta gelembung. Makin besar gelembungnya, makin besar ruang yang dipakai. Klik untuk menyelam ke dalam folder."))
            HStack(spacing: 14) {
                startButton(L("Macintosh HD"), "internaldrive.fill", URL(fileURLWithPath: "/"))
                startButton(L("Folder Rumah"), "house.fill", FS.home)
                startButton(L("Pilih Folder…"), "folder.fill", nil)
            }
            .padding(.bottom, 24)
        }
    }

    private func startButton(_ title: String, _ icon: String, _ url: URL?) -> some View {
        Button {
            if let url { m.start(url) }
            else {
                let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                if p.runModal() == .OK, let u = p.url { m.start(u) }
            }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 26, weight: .semibold))
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .frame(width: 160, height: 100)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.22)))
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: lens

    private var lens: some View {
        VStack(spacing: 14) {
            toolbar
            HStack(alignment: .top, spacing: 18) {
                sidePanel.frame(width: 380)
                BubbleMap(entries: Array(m.entries.prefix(28)), total: m.total)
                    .id(m.current?.path)
                    .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity),
                                            removal: .scale(scale: 1.4).combined(with: .opacity)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            bottomBar
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Button { withAnimation(.spring(response: 0.5)) { m.back() } } label: { Image(systemName: "chevron.left") }
                .buttonStyle(NavButton()).disabled(m.path.count < 2)
            Button { withAnimation(.spring(response: 0.5)) { m.goForward() } } label: { Image(systemName: "chevron.right") }
                .buttonStyle(NavButton()).disabled(m.forward.isEmpty)
            Spacer()
            HStack(spacing: 4) {
                ForEach(Array(m.path.enumerated()), id: \.offset) { i, u in
                    if i > 0 { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.45)) }
                    Button { withAnimation(.spring(response: 0.5)) { m.jump(to: i) } } label: {
                        HStack(spacing: 5) {
                            if i == 0 { Image(nsImage: IconCache.icon(u.path)).resizable().frame(width: 16, height: 16) }
                            Text(i == 0 ? (u.path == "/" ? L("Macintosh HD") : u.lastPathComponent) : u.lastPathComponent)
                                .font(.system(size: 13, weight: i == m.path.count - 1 ? .semibold : .regular))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            PillButton(title: L("Mulai lagi"), icon: "arrow.counterclockwise") { withAnimation { m.path = []; m.entries = [] } }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
    }

    private var sidePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if let c = m.current { Image(nsImage: IconCache.icon(c.path)).resizable().frame(width: 44, height: 44) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.current.map { $0.path == "/" ? L("Macintosh HD") : $0.lastPathComponent } ?? "")
                        .font(.system(size: 18, weight: .bold)).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(m.total.bytes).contentTransition(.numericText())
                        Text("|").foregroundStyle(.white.opacity(0.4))
                        Text(L("{} item", m.items.formatted())).contentTransition(.numericText())
                        if m.pending > 0 { ProgressView().controlSize(.mini).padding(.leading, 4) }
                    }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    .animation(.snappy, value: m.total)
                }
            }
            .padding(16)
            HStack(spacing: 4) {
                Text(L("Pilih:")).font(.system(size: 12, weight: .semibold))
                Menu(m.selection.isEmpty ? L("Tidak ada") : L("{} item", m.selection.count)) {
                    Button(L("Semua")) { m.selection = Set(m.entries.map(\.id)) }
                    Button(L("Tidak ada")) { m.selection = [] }
                }
                .menuStyle(.borderlessButton).fixedSize().font(.system(size: 12))
            }
            .padding(.horizontal, 16).padding(.bottom, 6)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(m.entries) { e in row(e) }
                }
                .padding(.horizontal, 8).padding(.bottom, 8)
            }
        }
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
    }

    private func row(_ e: LensEntry) -> some View {
        LensRow(entry: e, selected: m.selection.contains(e.id),
                toggle: { withAnimation(.spring(response: 0.3)) { if m.selection.contains(e.id) { m.selection.remove(e.id) } else { m.selection.insert(e.id) } } },
                open: { if e.isDir { withAnimation(.spring(response: 0.5)) { m.open(e.url) } } })
    }

    private var bottomBar: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L("Macintosh HD")).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text(L("{} dari {} dipakai", (mon.diskTotal - mon.diskFree).bytes, mon.diskTotal.bytes)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(LinearGradient(colors: [Module.spaceLens.accent, .white], startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * (mon.diskTotal > 0 ? CGFloat(mon.diskTotal - mon.diskFree) / CGFloat(mon.diskTotal) : 0))
                    }
                }
                .frame(height: 6)
            }
            .frame(width: 380)
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "info.circle").foregroundStyle(.white.opacity(0.6))
                Text(m.selection.isEmpty ? L("Belum ada yang dipilih") : L("{} item dipilih", m.selection.count)).font(.system(size: 13, weight: .semibold))
                Text("|").foregroundStyle(.white.opacity(0.4))
                Text(m.selectedEntries.reduce(Int64(0)) { $0 + $1.size }.bytes).font(.system(size: 13, weight: .semibold)).contentTransition(.numericText())
            }
            .animation(.snappy, value: m.selection)
            Button { confirm = true } label: {
                Text(L("Tinjau & Hapus")).font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 20).padding(.vertical, 11)
                    .background(LinearGradient(colors: [Module.spaceLens.accent, Module.spaceLens.tint], startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .opacity(m.selection.isEmpty ? 0.45 : 1)
                    .shadow(color: m.selection.isEmpty ? .clear : Module.spaceLens.accent.opacity(0.5), radius: 12)
            }
            .buttonStyle(PressableStyle()).disabled(m.selection.isEmpty)
        }
    }
}

private struct NavButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .bold))
            .frame(width: 30, height: 28)
            .background(Color.white.opacity(configuration.isPressed ? 0.25 : 0.12), in: RoundedRectangle(cornerRadius: 8))
            .opacity(enabled ? 1 : 0.35)
    }
}

private struct LensRow: View, Equatable {
    let entry: LensEntry
    let selected: Bool
    let toggle: () -> Void
    let open: () -> Void
    @State private var hover = false

    static func == (a: LensRow, b: LensRow) -> Bool { a.entry == b.entry && a.selected == b.selected }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) {
                Image(systemName: selected ? "checkmark.square.fill" : "square").font(.system(size: 15))
                    .foregroundStyle(selected ? Theme.lime : .white.opacity(0.55))
            }
            .buttonStyle(.plain)
            Image(nsImage: IconCache.icon(entry.url.path)).resizable().frame(width: 26, height: 26)
            Text(entry.url.lastPathComponent).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Spacer()
            Text(entry.size.bytes).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(entry.isDir ? 0.5 : 0))
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(Color.white.opacity(hover ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: open)
        .contextMenu {
            Button(L("Tampilkan di Finder")) { FS.reveal(entry.url) }
            Button(selected ? L("Batal pilih") : L("Pilih untuk dihapus"), action: toggle)
        }
    }
}

// MARK: - Bubble map

private struct BubbleMap: View {
    @ObservedObject var m = SpaceLensModel.shared
    let entries: [LensEntry]
    let total: Int64
    @State private var cache: (key: String, layout: [(p: CGPoint, r: CGFloat)])?

    var body: some View {
        GeometryReader { g in
            let layout = layoutFor(g.size)
            ZStack {
                ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                    if i < layout.count {
                        let l = layout[i]
                        Bubble(entry: e, radius: l.r, index: i, selected: m.selection.contains(e.id),
                               toggle: { if m.selection.contains(e.id) { m.selection.remove(e.id) } else { m.selection.insert(e.id) } },
                               open: { if e.isDir { withAnimation(.spring(response: 0.5)) { m.open(e.url) } } })
                            .equatable()
                            .position(l.p)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: entries.map(\.id))
        }
    }

    /// Packing is only recomputed when the folders or the available size change.
    private func layoutFor(_ size: CGSize) -> [(p: CGPoint, r: CGFloat)] {
        let key = "\(Int(size.width))x\(Int(size.height))|" + entries.map { "\($0.id):\($0.size)" }.joined(separator: ",")
        if let c = cache, c.key == key { return c.layout }
        let l = Self.pack(entries, total: total, in: size)
        DispatchQueue.main.async { cache = (key, l) }
        return l
    }

    /// Greedy spiral circle packing, then scaled to fit the available space.
    static func pack(_ entries: [LensEntry], total: Int64, in size: CGSize) -> [(p: CGPoint, r: CGFloat)] {
        guard !entries.isEmpty, size.width > 0, total > 0 else { return [] }
        let base = min(size.width, size.height) * 0.5
        let radii = entries.map { max(16, base * CGFloat(sqrt(Double($0.size) / Double(total)))) }
        var placed: [(p: CGPoint, r: CGFloat)] = []
        for r in radii {
            if placed.isEmpty { placed.append((.zero, r)); continue }
            var angle: CGFloat = 0, dist: CGFloat = placed[0].r * 0.5
            var p = CGPoint.zero
            while dist < 5000 {
                p = CGPoint(x: cos(angle) * dist * 1.25, y: sin(angle) * dist)
                if !placed.contains(where: { hypot($0.p.x - p.x, $0.p.y - p.y) < $0.r + r + 8 }) { break }
                angle += 0.35; dist += 1.6
            }
            placed.append((p, r))
        }
        let minX = placed.map { $0.p.x - $0.r }.min()!, maxX = placed.map { $0.p.x + $0.r }.max()!
        let minY = placed.map { $0.p.y - $0.r }.min()!, maxY = placed.map { $0.p.y + $0.r }.max()!
        let k = min(1.15, (size.width - 20) / (maxX - minX), (size.height - 20) / (maxY - minY))
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        return placed.map { (CGPoint(x: size.width / 2 + ($0.p.x - cx) * k, y: size.height / 2 + ($0.p.y - cy) * k), $0.r * k) }
    }
}

private struct Bubble: View, Equatable {
    let entry: LensEntry
    let radius: CGFloat
    let index: Int
    let selected: Bool
    let toggle: () -> Void
    let open: () -> Void
    @State private var hovered = false

    static func == (a: Bubble, b: Bubble) -> Bool {
        a.entry == b.entry && a.selected == b.selected && abs(a.radius - b.radius) < 0.5 && a.index == b.index
    }

    var body: some View {
        let d = radius * 2
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(hovered ? 0.28 : 0.16), Module.spaceLens.accent.opacity(hovered ? 0.30 : 0.14)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: radius * 1.2))
            Circle().strokeBorder(selected ? Theme.lime : Color.white.opacity(hovered ? 0.55 : 0.28), lineWidth: selected ? 2.5 : 1.2)
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: d * 0.6, height: d * 0.28).offset(y: -radius * 0.55)
            VStack(spacing: max(2, radius * 0.05)) {
                Image(nsImage: IconCache.icon(entry.url.path)).resizable()
                    .frame(width: min(radius * 0.7, 72), height: min(radius * 0.7, 72))
                if radius > 52 {
                    Text(entry.url.lastPathComponent).font(.system(size: min(15, radius * 0.17), weight: .semibold)).lineLimit(1)
                    Text(entry.size.bytes).font(.system(size: min(14, radius * 0.15), weight: .bold))
                }
            }
            .frame(width: d * 0.8)
            if selected {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(Theme.lime)
                    .offset(x: radius * 0.68, y: -radius * 0.68).transition(.scale)
            }
        }
        .frame(width: d, height: d)
        .compositingGroup()
        .shadow(color: Module.spaceLens.accent.opacity(hovered ? 0.6 : 0.2), radius: hovered ? 22 : 8)
        .scaleEffect(hovered ? 1.06 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: hovered)
        .contentShape(Circle())
        .onHover { hovered = $0 }
        .onTapGesture(perform: open)
        .help("\(entry.url.lastPathComponent) · \(entry.size.bytes)\(entry.isDir ? " · klik untuk masuk" : "")")
        .contextMenu {
            Button(L("Tampilkan di Finder")) { FS.reveal(entry.url) }
            Button(selected ? L("Batal pilih") : L("Pilih untuk dihapus"), action: toggle)
        }
    }
}

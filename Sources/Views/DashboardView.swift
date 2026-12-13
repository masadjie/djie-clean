import SwiftUI

// MARK: - Smart Care model

enum CarePhase: Equatable { case idle, scanning, results, running, done }

enum CareTask: String, CaseIterable, Identifiable, Hashable {
    case junk, security, trash, apps, large

    var id: String { rawValue }
    var module: Module {
        switch self {
        case .junk: .junk
        case .security: .startup
        case .trash: .trash
        case .apps: .uninstaller
        case .large: .large
        }
    }
    var title: String {
        switch self {
        case .junk: L("Pembersihan")
        case .security: L("Keamanan")
        case .trash: L("Tempat Sampah")
        case .apps: L("Aplikasi")
        case .large: L("File Kamu")
        }
    }
    var scanningTitle: String {
        switch self {
        case .junk: L("Mencari sampah…")
        case .security: L("Memeriksa ancaman…")
        case .trash: L("Mengukur Tempat Sampah…")
        case .apps: L("Memeriksa aplikasi…")
        case .large: L("Mencari file besar…")
        }
    }
    var runTitle: String {
        switch self {
        case .junk: L("Memindahkan sampah ke Trash")
        case .trash: L("Mengosongkan Tempat Sampah")
        default: ""
        }
    }
    var blobIcon: String {
        switch self {
        case .junk: "sparkles"
        case .security: "hand.raised.fill"
        case .trash: "trash.fill"
        case .apps: "square.stack.3d.up.fill"
        case .large: "folder.fill"
        }
    }
    var subtitle: String {
        switch self {
        case .junk: L("Cache, log & sisa file sementara")
        case .security: L("App & agen yang tidak resmi")
        case .trash: L("Isi Tempat Sampah")
        case .apps: L("Tanda tangan & sisa aplikasi")
        case .large: L("File besar di folder rumah")
        }
    }
    /// Folders shown ticking by while this card scans.
    var paths: [String] {
        switch self {
        case .junk: ["~/Library/Caches", "~/Library/Logs", "~/Library/Logs/DiagnosticReports", "~/Library/Saved Application State",
                     "~/Library/Developer/Xcode/DerivedData", "~/.npm/_npx", "~/.cache/pip", "~/.cargo/registry"]
        case .security: ["~/Library/LaunchAgents", "/Library/LaunchAgents", "/Library/LaunchDaemons", "/Library/PrivilegedHelperTools",
                         "/Applications", L("memeriksa tanda tangan kode…")]
        case .trash: ["~/.Trash"]
        case .apps: ["/Applications", "~/Applications", "Info.plist", L("tanda tangan Developer ID")]
        case .large: ["~/Downloads", "~/Desktop", "~/Documents", "~/Movies", "~/Pictures", "~/Music"]
        }
    }
    /// Can this card be run automatically from Smart Care? (others are review-only)
    var actionable: Bool { self == .junk || self == .trash }
    var index: Int { Self.allCases.firstIndex(of: self)! }
}

// MARK: - Dashboard

struct DashboardView: View {
    @EnvironmentObject var state: AppState
    let go: (Module) -> Void
    @State private var confirmRun = false

    private var headline: String {
        switch state.carePhase {
        case .idle: L("Selamat datang di Djie Clean")
        case .scanning: L("Memindai Mac kamu…")
        case .results: L("Tugas siap dijalankan. Ini temuannya:")
        case .running: L("Menjalankan tugas…")
        case .done: L("Beres! Mac kamu lebih lega.")
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Text(headline)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: headline)
                HStack {
                    if state.carePhase == .results || state.carePhase == .done {
                        PillButton(title: L("Mulai lagi"), icon: "chevron.left") {
                            withAnimation(.spring) { state.carePhase = .idle; state.careFinished = [] }
                        }
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    Spacer()
                }
            }
            GeometryReader { g in
                let gap: CGFloat = 14
                let topH = (g.size.height - gap) * 0.55
                VStack(spacing: gap) {
                    row([.junk, .security, .trash], width: g.size.width, height: topH, gap: gap)
                    row([.apps, .large], width: g.size.width, height: g.size.height - gap - topH, gap: gap)
                }
            }
            RoundActionButton(title: buttonTitle, busy: state.carePhase == .scanning || state.carePhase == .running,
                              disabled: state.carePhase == .results && state.careSelected.isEmpty) {
                switch state.carePhase {
                case .results: confirmRun = true
                default: Task { await state.runCareScan() }
                }
            }
        }
        .confirmationDialog(L("Jalankan tugas yang dipilih?"), isPresented: $confirmRun) {
            Button(L("Jalankan")) { Task { await state.runCareTasks() } }
        } message: { Text(runSummary) }
    }

    private var buttonTitle: String {
        switch state.carePhase {
        case .results: L("Jalankan")
        case .done: L("Pindai")
        default: L("Pindai")
        }
    }

    private var runSummary: String {
        var lines: [String] = []
        if state.careSelected.contains(.junk) { lines.append("• \(state.junkSelectedSize.bytes) sampah dipindahkan ke Trash (masih bisa dikembalikan).") }
        if state.careSelected.contains(.trash) { lines.append("• Tempat Sampah (\(state.trash?.bytes.bytes ?? "")) dikosongkan PERMANEN.") }
        return lines.joined(separator: "\n")
    }

    private func row(_ tasks: [CareTask], width: CGFloat, height: CGFloat, gap: CGFloat) -> some View {
        let weights = tasks.map { state.careActive == $0 ? 2.4 : 1.0 }
        let total = weights.reduce(0, +)
        let avail = width - gap * CGFloat(tasks.count - 1)
        return HStack(spacing: gap) {
            ForEach(Array(tasks.enumerated()), id: \.element) { i, task in
                CareCard(task: task, go: go)
                    .frame(width: avail * weights[i] / total, height: height)
                    .staggerIn(task.index)
            }
        }
    }
}

// MARK: - Card

private struct CareCard: View {
    @EnvironmentObject var state: AppState
    let task: CareTask
    let go: (Module) -> Void
    @State private var hover = false

    private var phase: CarePhase { state.carePhase }
    private var active: Bool { state.careActive == task }
    private var finished: Bool { state.careFinished.contains(task) }
    private var dimmed: Bool { state.careActive != nil && !active }
    private var showsValue: Bool {
        phase == .results || phase == .done || phase == .running || (phase == .scanning && finished)
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let blob = blobLayout(w: w, h: h)
            ZStack(alignment: .topLeading) {
                background
                GlossyBlob(task: task, size: blob.size, lively: active)
                    .position(x: blob.x, y: blob.y)
                    .opacity(blob.opacity)
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if active && phase == .scanning { scanningBody }
                    else if active && phase == .running { runningBody }
                    else if showsValue { Spacer(minLength: 0); valueBody }
                    else { Spacer(minLength: 0) }
                }
                .padding(20)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(active ? 0.45 : hover ? 0.28 : 0.14), lineWidth: active ? 1.5 : 1))
            .shadow(color: active ? task.module.accent.opacity(0.45) : .clear, radius: 24)
            .opacity(dimmed ? 0.62 : 1)
            .scaleEffect(hover && !active ? 1.012 : 1)
            .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { hover = h } }
            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: phase)
            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: active)
        }
    }

    private var background: some View {
        ZStack {
            Color.white.opacity(0.07)
            if active {
                LinearGradient(colors: [task.module.gradient[1].opacity(0.85), task.module.accent.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
                    .transition(.opacity)
            }
        }
        .background(.ultraThinMaterial.opacity(0.35))
    }

    private func blobLayout(w: CGFloat, h: CGFloat) -> (size: CGFloat, x: CGFloat, y: CGFloat, opacity: Double) {
        let pad: CGFloat = 20
        if active {
            let size = min(h * 0.44, w * 0.35, 150)
            return (size, w / 2, h * 0.54, 1)
        }
        if showsValue {
            let size = min(h * 0.3, w * 0.28, 76)
            return (size, w - pad - size / 2, pad + size / 2, 0.95)
        }
        let size = min(h * 0.46, w * 0.42, 128)
        return (size, w / 2, h * 0.58, 0.95)
    }

    // header: checkbox (results) + title
    private var header: some View {
        HStack(spacing: 8) {
            if (phase == .results) && task.actionable && available {
                Button {
                    withAnimation(.spring(response: 0.3)) {
                        if state.careSelected.contains(task) { state.careSelected.remove(task) } else { state.careSelected.insert(task) }
                    }
                } label: {
                    Image(systemName: state.careSelected.contains(task) ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(state.careSelected.contains(task) ? Theme.lime : .white.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressableStyle())
                .transition(.scale.combined(with: .opacity))
            } else if (phase == .scanning || phase == .running) && finished {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime).transition(.scale)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.95))
                if phase == .idle || (phase == .scanning && !finished && !active) {
                    Text(task.subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        .transition(.opacity)
                }
            }
        }
    }

    private var scanningBody: some View {
        VStack(spacing: 0) {
            Text(task.scanningTitle).font(.system(size: 26, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity).padding(.top, 2)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
            Spacer()
            TimelineView(.periodic(from: .now, by: 0.35)) { tl in
                let i = Int(tl.date.timeIntervalSinceReferenceDate / 0.35) % task.paths.count
                Text(task.paths[i])
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.75))
                    .contentTransition(.opacity)
                    .frame(maxWidth: .infinity)
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }

    private var runningBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Menjalankan tugas…")).font(.system(size: 26, weight: .bold, design: .rounded))
            HStack(spacing: 10) {
                Image(systemName: task.blobIcon)
                    .frame(width: 26, height: 26)
                    .background(task.module.tint, in: RoundedRectangle(cornerRadius: 7))
                Text(task.runTitle).font(.callout.weight(.medium))
                Spacer()
                if finished { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime) }
                else { ProgressView().controlSize(.small).tint(.white) }
            }
            .padding(10)
            .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
            .frame(maxWidth: 360)
            Spacer()
        }
        .padding(.top, 8)
        .transition(.opacity)
    }

    private var available: Bool {
        switch task {
        case .junk: state.junkTotal > 0
        case .trash: (state.trash?.count ?? 0) > 0
        default: false
        }
    }

    private var value: (String, String) {
        if phase == .done, let freed = state.careFreed[task] { return (freed.bytes, L("berhasil dilegakan")) }
        switch task {
        case .junk: return (L("{} sampah", state.junkTotal.bytes), L("siap dibersihkan"))
        case .security:
            let n = state.suspiciousApps.count + state.startup.filter { $0.sign?.suspicious == true }.count
            return n == 0 ? (L("Aman"), L("tidak ada yang mencurigakan")) : (L("{} temuan", n), L("app / agen tidak resmi"))
        case .trash:
            guard let t = state.trash else { return (L("Terkunci"), L("butuh Akses Disk Penuh")) }
            return (t.bytes.bytes, L("{} item di Tempat Sampah", t.count))
        case .apps:
            return (L("{} aplikasi", state.apps.count), L("{} tanda tangannya tidak resmi", state.suspiciousApps.count))
        case .large:
            return (L("{} file besar", state.largeFiles.count), state.largeFiles.reduce(Int64(0)) { $0 + $1.size }.bytes + " total")
        }
    }

    private var status: (String, Color)? {
        guard state.careSelected.contains(task) else { return nil }
        if phase == .done || (phase == .running && finished) { return (task == .trash ? L("Dikosongkan") : L("Dibersihkan"), Theme.lime) }
        if phase == .running { return (L("menunggu…"), .white.opacity(0.6)) }
        return nil
    }

    private var valueBody: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(value.0).font(.system(size: 26, weight: .bold, design: .rounded))
                    .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                Text(value.1).font(.caption).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                if let s = status {
                    Label(s.0, systemImage: s.1 == Theme.lime ? "checkmark.circle.fill" : "clock")
                        .font(.caption.weight(.semibold)).foregroundStyle(s.1)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            Spacer(minLength: 6)
            if phase == .results || phase == .done {
                PillButton(title: L("Tinjau")) { go(task.module) }
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .transition(.opacity.combined(with: .offset(y: 10)))
    }
}

// MARK: - Glossy 3D-ish blob

struct GlossyBlob: View {
    let task: CareTask
    var size: CGFloat
    var lively = false
    @State private var wobble = false
    @State private var float = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.36, style: .continuous)
        ZStack {
            shape
                .fill(LinearGradient(colors: [task.module.accent, task.module.tint, task.module.gradient[0]],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shape.fill(RadialGradient(colors: [.white.opacity(0.6), .clear],
                                                   center: UnitPoint(x: 0.3, y: 0.18), startRadius: 0, endRadius: size * 0.55)))
                .overlay(shape.fill(LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .center, endPoint: .bottom)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.05)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
                .shadow(color: task.module.accent.opacity(0.55), radius: size * 0.16, y: size * 0.06)
                .rotationEffect(.degrees(wobble ? 5 : -5))
                .scaleEffect(x: wobble ? 1.03 : 0.98, y: wobble ? 0.97 : 1.02)
            Image(systemName: task.blobIcon)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 4)
                .symbolEffect(.pulse, isActive: lively)
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .offset(y: float ? -5 : 5)
        // Only the card that is being scanned moves; idle cards stay still (cheap).
        .id(lively)
        .onAppear {
            guard lively else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { wobble = true }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { float = true }
        }
    }
}

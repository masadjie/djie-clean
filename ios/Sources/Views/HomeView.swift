import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var path: [Tool] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch model.state {
                case .idle: idle
                case .scanning: scanning
                case .done: results
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ToolBackground(tool: .scan)).foregroundStyle(.white)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Tool.self) { ToolScreen(tool: $0) }
        }
        .onAppear { model.disk = .read() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Djie Clean").font(.system(.title2, design: .rounded, weight: .bold))
            Spacer()
            if model.state == .done {
                Button { model.startScan() } label: { Image(systemName: "arrow.clockwise").font(.headline).frame(width: 44, height: 44) }
                    .accessibilityLabel(L("Pindai ulang"))
            }
        }
        .frame(minHeight: 44)
    }

    private var storage: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("{} tersedia", model.disk.free.bytes)).font(.system(.title3, design: .rounded, weight: .bold))
                Spacer()
                Text(L("dari {}", model.disk.total.bytes)).font(.subheadline).foregroundStyle(Theme.soft)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule().fill(model.disk.fraction > 0.9 ? Theme.coral : Theme.lime).frame(width: g.size.width * model.disk.fraction)
                }
            }
            .frame(height: 10)
        }
        .panel()
        .accessibilityElement(children: .combine)
    }

    private var idle: some View {
        VStack(spacing: 20) {
            header
            storage
            Spacer()
            ToolIcon(tool: .scan, size: 128).shadow(color: Tool.scan.accent.opacity(0.5), radius: 34)
            VStack(spacing: 8) {
                Text(L("Cari yang memenuhi iPhone")).font(.system(.title, design: .rounded, weight: .bold))
                Text(L("Foto kembar, foto mirip, screenshot, video besar, dan media chat. Kamu yang memilih apa yang dihapus."))
                    .font(.subheadline).foregroundStyle(Theme.soft)
            }
            .multilineTextAlignment(.center)
            Spacer()
            RoundButton(title: L("Pindai"), tool: .scan) { model.startScan() }
        }
        .padding(20)
    }

    private var scanning: some View {
        VStack(spacing: 24) {
            header
            Spacer()
            ZStack {
                Circle().stroke(.white.opacity(0.14), lineWidth: 14)
                Circle().trim(from: 0, to: max(model.progress, 0.01))
                    .stroke(Tool.scan.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round)).rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.3), value: model.progress)
                Text("\(Int(model.progress * 100))%").font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 220, height: 220)
            Text(model.status).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
            Spacer()
            Button(L("Batal")) { model.cancelScan() }.font(.headline).frame(minWidth: 120, minHeight: 48)
                .background(.white.opacity(0.14), in: Capsule())
        }
        .padding(20)
    }

    private var results: some View {
        let s = model.scan
        let dup = s.duplicates.reduce(Int64(0)) { $0 + $1.reclaim }, sim = s.similar.reduce(Int64(0)) { $0 + $1.reclaim }
        return ScrollView {
            VStack(spacing: 14) {
                header
                storage
                if model.photoAccess == .limited {
                    Button(action: openSettings) {
                        Label(L("Hanya foto yang kamu pilih yang diperiksa. Ketuk untuk memberi Akses Penuh."), systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Theme.amber).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .panel(14)
                }
                if model.recentlyDeletedHint { RecentlyDeletedNote() }
                VStack(alignment: .leading, spacing: 4) {
                    Text((dup + sim).bytes).font(.system(size: 44, weight: .bold, design: .rounded))
                    Text(L("salinan dan foto mirip yang bisa dilegakan")).font(.subheadline).foregroundStyle(Theme.soft)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)

                row(.duplicates, L("{} salinan", s.duplicates.reduce(0) { $0 + $1.items.count - 1 }), dup, s.duplicates.isEmpty)
                row(.similar, L("{} kelompok", s.similar.count), sim, s.similar.isEmpty)
                row(.screenshots, L("{} gambar", s.screenshots.count), s.screenshots.reduce(0) { $0 + $1.size }, s.screenshots.isEmpty)
                row(.videos, L("{} video", s.videos.count), s.videos.reduce(0) { $0 + $1.size }, s.videos.isEmpty)
                row(.whatsapp, L("{} media di galeri", s.whatsapp.count), s.whatsapp.reduce(0) { $0 + $1.size }, s.whatsapp.isEmpty)
                row(.chat, L("{} album", s.otherChats.count), s.otherChats.reduce(0) { $0 + $1.bytes }, s.otherChats.isEmpty)
                contactRow
                Text(L("Galeri: {} foto ({}) dan {} video ({}).", s.photoCount, s.photoBytes.bytes, s.videoCount, s.videoBytes.bytes))
                    .font(.footnote).foregroundStyle(Theme.soft).padding(.top, 6)
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .statusBarBackdrop()
    }

    private func row(_ t: Tool, _ detail: String, _ bytes: Int64, _ clean: Bool) -> some View {
        NavigationLink(value: t) {
            ResultRow(tool: t, detail: clean ? L("Tidak ada yang ditemukan") : detail, value: clean ? nil : bytes.bytes, clean: clean)
        }
        .buttonStyle(PressStyle()).disabled(clean && t != .whatsapp)
    }

    private var contactRow: some View {
        NavigationLink(value: Tool.contacts) {
            if let c = model.contacts {
                ResultRow(tool: .contacts, detail: c.isEmpty ? L("Tidak ada yang ditemukan") : L("{} kelompok", c.count), value: nil, clean: c.isEmpty)
            } else {
                ResultRow(tool: .contacts, detail: L("Ketuk untuk memeriksa"), value: nil, clean: false)
            }
        }
        .buttonStyle(PressStyle())
    }
}

struct ResultRow: View {
    let tool: Tool
    let detail: String
    let value: String?
    let clean: Bool
    var body: some View {
        HStack(spacing: 14) {
            ToolIcon(tool: tool)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Theme.soft)
            }
            Spacer(minLength: 8)
            if let value { Text(value).font(.system(.headline, design: .rounded)).monospacedDigit() }
            Image(systemName: clean ? "checkmark.circle.fill" : "chevron.right")
                .font(clean ? .title3 : .footnote.weight(.bold)).foregroundStyle(clean ? Theme.lime : Theme.soft)
        }
        .panel(14).contentShape(Rectangle())
    }
}

/// Deleting only moves photos: the space comes back after Recently Deleted is emptied.
struct RecentlyDeletedNote: View {
    var body: some View {
        Label {
            Text(L("Ruang baru benar-benar kosong setelah album Baru Dihapus dikosongkan: app Foto → Koleksi → Baru Dihapus → Hapus Semua."))
        } icon: { Image(systemName: "trash.fill") }
            .font(.footnote).foregroundStyle(Theme.amber).frame(maxWidth: .infinity, alignment: .leading).panel(14)
    }
}

struct ToolsView: View {
    private var sections: [(String, [Tool])] {
        [(L("Foto & kontak"), [.duplicates, .similar, .screenshots, .videos, .whatsapp, .chat, .contacts]),
         (L("File"), [.files, .fileDuplicates, .spaceMap]),
         (L("Jaringan"), [.network, .speedtest]),
         (L("Lainnya"), [.guides, .donate])]
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(L("Alat")).font(.system(.largeTitle, design: .rounded, weight: .bold))
                    ForEach(sections, id: \.0) { name, tools in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(name).font(.headline).foregroundStyle(Theme.soft)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                                ForEach(tools) { t in
                                    NavigationLink(value: t) {
                                        VStack(alignment: .leading, spacing: 10) {
                                            ToolIcon(tool: t, size: 42)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(t.title).font(.headline)
                                                Text(t.subtitle).font(.caption).foregroundStyle(Theme.soft).multilineTextAlignment(.leading)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading).panel(14)
                                    }
                                    .buttonStyle(PressStyle())
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .statusBarBackdrop()
            .background(ToolBackground(tool: .about)).foregroundStyle(.white)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Tool.self) { ToolScreen(tool: $0) }
        }
    }
}

import AVKit
import Photos
import SwiftUI

struct Thumb: View {
    let asset: PHAsset
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale
    var body: some View {
        Color.white.opacity(0.08)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false) } }
            .clipped().contentShape(Rectangle())   // clipping alone leaves the overflow tappable
            .task(id: asset.localIdentifier) {
                let o = PHImageRequestOptions()
                o.deliveryMode = .opportunistic; o.isNetworkAccessAllowed = true
                for await i in Self.images(asset, CGSize(width: 130 * scale, height: 130 * scale), o) { image = i }
            }
    }
    private static func images(_ a: PHAsset, _ size: CGSize, _ o: PHImageRequestOptions) -> AsyncStream<UIImage> {
        AsyncStream { c in
            let id = PHImageManager.default().requestImage(for: a, targetSize: size, contentMode: .aspectFill, options: o) { i, info in
                if let i { c.yield(i) }
                if (info?[PHImageResultIsDegradedKey] as? Bool) != true { c.finish() }
            }
            c.onTermination = { _ in PHImageManager.default().cancelImageRequest(id) }
        }
    }
}

private struct PhotoCell: View {
    let item: MediaItem
    let selected: Bool
    var best = false
    let toggle: () -> Void
    let open: () -> Void
    var body: some View {
        Button(action: toggle) {
            Thumb(asset: item.asset)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    Text(item.asset.mediaType == .video ? "\(length) · \(item.size.bytes)" : item.size.bytes)
                        .font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.black.opacity(0.65), in: Capsule()).padding(5)
                }
                .overlay(alignment: .topLeading) {
                    if best {
                        Text(L("Simpan")).font(.caption2.weight(.bold)).foregroundStyle(.black).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Theme.lime, in: Capsule()).padding(5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: selected ? "trash.circle.fill" : "circle").font(.title2)
                        .symbolRenderingMode(.palette).foregroundStyle(.white, selected ? Theme.coral : .white)
                        .shadow(color: .black.opacity(0.6), radius: 3).padding(5)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? Theme.coral : .clear, lineWidth: 3))
        }
        .buttonStyle(PressStyle())
        .contextMenu {
            Button(action: open) { Label(item.asset.mediaType == .video ? L("Putar") : L("Lihat besar"), systemImage: item.asset.mediaType == .video ? "play.fill" : "eye") }
        }
        .accessibilityLabel("\(item.date.medium), \(item.size.bytes)")
        .accessibilityValue(selected ? L("Akan dihapus") : L("Disimpan"))
        .accessibilityAction(named: L("Lihat besar"), open)
    }
    private var length: String { Duration.seconds(item.asset.duration).formatted(.time(pattern: .minuteSecond)) }
}

/// Bottom bar with the delete action for the current selection.
private struct DeleteBar: View {
    @EnvironmentObject var model: AppModel
    let items: [MediaItem]
    @Binding var selection: Set<String>
    @State private var busy = false
    var body: some View {
        let picked = items.filter { selection.contains($0.id) }
        VStack(spacing: 8) {
            WideButton(title: picked.isEmpty ? L("Pilih yang mau dihapus") : L("Hapus {} · {}", picked.count, picked.reduce(Int64(0)) { $0 + $1.size }.bytes),
                       icon: picked.isEmpty ? nil : "trash.fill", tint: picked.isEmpty ? .white : Theme.coral, disabled: picked.isEmpty || busy) {
                busy = true
                Task { if await model.delete(picked) { selection.subtract(picked.map(\.id)) }; busy = false }
            }
            Text(L("Kalau Foto iCloud aktif, foto juga hilang dari perangkat lain. Bisa dipulihkan selama 30 hari."))
                .font(.caption2).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
}

/// Photo screens opened from Tools before any scan.
struct NeedsScan<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let tool: Tool
    @ViewBuilder var content: Content
    var body: some View {
        switch model.state {
        case .done: content
        case .scanning:
            VStack(spacing: 18) {
                ProgressView(value: model.progress).tint(tool.accent)
                Text(model.status).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
                Button(L("Batal")) { model.cancelScan() }.font(.headline).frame(minHeight: 44)
            }
            .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle:
            Notice(tool: tool, title: tool.title, text: L("Galeri perlu dipindai dulu. Semua diproses di iPhone ini.")) {
                RoundButton(title: L("Pindai"), tool: tool) { model.startScan() }
            }
        }
    }
}

struct PhotoGroupsView: View {
    @EnvironmentObject var model: AppModel
    let tool: Tool
    @State private var selection: Set<String> = []
    @State private var viewing: MediaItem?

    private var groups: [MediaGroup] { tool == .duplicates ? model.scan.duplicates : model.scan.similar }

    /// The suggested photo and favourites stay unless the user picks them.
    private func suggested() -> Set<String> {
        Set(groups.flatMap { $0.items.dropFirst().filter { !$0.asset.isFavorite }.map(\.id) })
    }

    var body: some View {
        NeedsScan(tool: tool) {
            if groups.isEmpty {
                Notice(tool: tool, title: L("Sudah bersih"), text: tool == .duplicates ? L("Tidak ada foto kembar.") : L("Tidak ada foto yang mirip.")) {}
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        Text(tool == .duplicates ? L("File-nya persis sama. Satu dari tiap kelompok disimpan.") : L("Diambil berdekatan dan nyaris sama. Cek dulu, lalu ketuk foto untuk mengubah pilihan."))
                            .font(.subheadline).foregroundStyle(Theme.soft)
                        ForEach(groups) { g in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(g.items[0].date.medium).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(L("{} foto", g.items.count)).font(.subheadline).foregroundStyle(Theme.soft)
                                }
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                    ForEach(g.items) { p in
                                        PhotoCell(item: p, selected: selection.contains(p.id), best: p == g.items[0] && !selection.contains(p.id)) { toggle(p, g) } open: { viewing = p }
                                    }
                                }
                            }
                        }
                    }
                    .padding(20)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { DeleteBar(items: groups.flatMap(\.items), selection: $selection) }
                .toolbar {
                    Button(selection.isEmpty ? L("Pilih salinan") : L("Batal pilih")) { selection = selection.isEmpty ? suggested() : [] }
                }
            }
        }
        .toolScreen(tool)
        .sheet(item: $viewing) { MediaViewer(item: $0) }
        .onAppear { if selection.isEmpty { selection = suggested() } }
        .onChange(of: model.state) { if model.state == .done { selection = suggested() } }
    }

    private func toggle(_ p: MediaItem, _ g: MediaGroup) {
        if selection.remove(p.id) != nil { return }
        if g.items.filter({ !selection.contains($0.id) }).count <= 1 { model.say(L("Sisakan minimal satu foto di kelompok ini.")) }
        else { selection.insert(p.id) }
    }
}

struct PhotoGridView: View {
    @EnvironmentObject var model: AppModel
    let tool: Tool
    var body: some View {
        NeedsScan(tool: tool) {
            let items = tool == .videos ? model.scan.videos : model.scan.screenshots
            if items.isEmpty {
                Notice(tool: tool, title: L("Sudah bersih"), text: tool == .videos ? L("Tidak ada video di atas {}.", PhotoScanner.largeVideo.bytes) : L("Tidak ada screenshot.")) {}
            } else { SelectableGrid(items: items) }
        }
        .toolScreen(tool)
    }
}

/// Grid where nothing is preselected.
private struct SelectableGrid: View {
    let items: [MediaItem]
    @State private var selection: Set<String> = []
    @State private var viewing: MediaItem?
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(items) { p in
                    PhotoCell(item: p, selected: selection.contains(p.id)) {
                        if selection.remove(p.id) == nil { selection.insert(p.id) }
                    } open: { viewing = p }
                }
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { DeleteBar(items: items, selection: $selection) }
        .toolbar {
            Menu(L("Pilih")) {
                Button(L("Semua")) { selection = Set(items.map(\.id)) }
                Button(L("Lebih dari 30 hari")) { pickOlder(30) }
                Button(L("Lebih dari 1 tahun")) { pickOlder(365) }
                Button(L("Batal pilih")) { selection = [] }
            }
        }
        .sheet(item: $viewing) { MediaViewer(item: $0) }
    }
    private func pickOlder(_ days: Double) {
        let limit = Date.now.addingTimeInterval(-days * 86400)
        selection = Set(items.filter { $0.date < limit }.map(\.id))
    }
}

struct ChatMediaView: View {
    @EnvironmentObject var model: AppModel
    @State private var album: String?
    var body: some View {
        NeedsScan(tool: .chat) {
            if model.scan.otherChats.isEmpty {
                Notice(tool: .chat, title: L("Tidak ada album chat"), text: L("Tidak ada album Telegram, LINE, atau app chat lain di galeri.")) {}
            } else {
                let current = model.scan.otherChats.first { $0.id == album } ?? model.scan.otherChats[0]
                VStack(spacing: 0) {
                    if model.scan.otherChats.count > 1 {
                        Picker(L("Album"), selection: Binding(get: { current.id }, set: { album = $0 })) {
                            ForEach(model.scan.otherChats) { Text($0.title).tag($0.id) }
                        }
                        .pickerStyle(.segmented).padding(.horizontal, 20).padding(.top, 8)
                    }
                    SelectableGrid(items: current.items).id(current.id)
                }
            }
        }
        .toolScreen(.chat)
    }
}

/// Everything about WhatsApp in one place: what it saved to the gallery can be cleaned here, the rest only inside WhatsApp.
struct WhatsAppView: View {
    @EnvironmentObject var model: AppModel

    enum Kind: CaseIterable {
        case all, videos, photos
        var title: String { switch self { case .all: L("Semua media"); case .videos: L("Video"); case .photos: L("Foto") } }
        var icon: String { switch self { case .all: "square.grid.2x2.fill"; case .videos: "video.fill"; case .photos: "photo.fill" } }
        func of(_ items: [MediaItem]) -> [MediaItem] {
            switch self {
            case .all: items
            case .videos: items.filter { $0.asset.mediaType == .video }.sorted { $0.size > $1.size }
            case .photos: items.filter { $0.asset.mediaType == .image }
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                story
                gallery
                inside
            }
            .padding(20)
        }
        .toolScreen(.whatsapp)
    }

    @ViewBuilder private var gallery: some View {
        let items = model.state == .done ? model.scan.whatsapp : []
        VStack(alignment: .leading, spacing: 12) {
            Label(L("Media WA di galeri"), systemImage: "photo.on.rectangle.angled").font(.headline)
            switch model.state {
            case .idle:
                Text(L("Galeri perlu dipindai dulu. Semua diproses di iPhone ini.")).font(.subheadline).foregroundStyle(Theme.soft)
                WideButton(title: L("Pindai"), icon: "magnifyingglass", tint: Tool.whatsapp.accent) { model.startScan() }
            case .scanning:
                ProgressView(value: model.progress).tint(Tool.whatsapp.accent)
                Text(model.status).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
            case .done:
                if items.isEmpty {
                    Text(L("Tidak ada album WhatsApp di galeri, jadi tidak ada salinan media WA yang perlu dihapus di sini.")).font(.subheadline).foregroundStyle(Theme.soft)
                } else {
                    Text(items.reduce(Int64(0)) { $0 + $1.size }.bytes).font(.system(size: 40, weight: .bold, design: .rounded))
                    ForEach(Kind.allCases, id: \.self) { k in
                        let part = k.of(items)
                        NavigationLink { WhatsAppGrid(kind: k) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: k.icon).foregroundStyle(Tool.whatsapp.accent).frame(width: 26)
                                Text(k.title).font(.subheadline.weight(.semibold))
                                Text("\(part.count)").font(.subheadline).foregroundStyle(Theme.soft)
                                Spacer()
                                Text(part.reduce(Int64(0)) { $0 + $1.size }.bytes).font(.subheadline).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.soft)
                            }
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle()).disabled(part.isEmpty).opacity(part.isEmpty ? 0.4 : 1)
                    }
                    Text(L("Ini salinan di galeri. Media yang sama di dalam chat tidak ikut terhapus.")).font(.caption).foregroundStyle(Theme.soft)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    /// Stories live in WhatsApp's own storage, so this explains instead of pretending to measure them.
    private var story: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(L("WA Story (Status)"), systemImage: "circle.dashed.inset.filled").font(.headline)
            Text(L("Story dikunci iOS, jadi ukurannya tidak bisa dibaca di sini. Story hilang dari WhatsApp setelah 24 jam, tapi story buatanmu bisa menumpuk di arsip.")).font(.subheadline).foregroundStyle(Theme.soft)
            step(L("Hapus arsip story"), L("Pengaturan → Penyimpanan dan data → Kelola penyimpanan. Pilih arsip status, lalu Hapus. Ini permanen."))
            step(L("Berhenti mengarsipkan"), L("Pengaturan → Penyimpanan dan data → matikan Arsip status. Arsip lama tidak ikut terhapus."))
            Text(L("Menu arsip belum ada? WhatsApp membagikan fitur ini bertahap. Story yang pernah kamu simpan ke galeri bisa dihapus di bawah.")).font(.caption).foregroundStyle(Theme.soft)
            openButton
        }
        .frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private var openButton: some View {
        WideButton(title: L("Buka WhatsApp"), icon: "arrow.up.forward.app.fill", tint: Tool.whatsapp.accent) {
            UIApplication.shared.open(URL(string: "whatsapp://")!) { ok in if !ok { model.say(L("WhatsApp tidak terpasang di iPhone ini.")) } }
        }
    }

    private var inside: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(L("Di dalam WhatsApp"), systemImage: "lock.fill").font(.headline)
            Text(L("Chat, cache, dan Status dikunci iOS. Tidak ada app lain yang bisa membaca atau menghapusnya, jadi langkah ini dilakukan di WhatsApp.")).font(.subheadline).foregroundStyle(Theme.soft)
            step(L("Hapus file besar"), L("Pengaturan → Penyimpanan dan data → Kelola penyimpanan. Buka chat atau kanal, urutkan dari yang terbesar, pilih, lalu hapus."))
            step(L("Berhenti menyimpan ke galeri"), L("Pengaturan → Obrolan → matikan Simpan ke Foto. Media baru tidak lagi tersimpan dua kali."))
            step(L("Matikan unduhan otomatis"), L("Pengaturan → Penyimpanan dan data → Unduh otomatis media. Pilih Jangan pernah untuk video dan dokumen."))
            openButton
        }
        .frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func step(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Tool.whatsapp.accent)
            Text(text).font(.subheadline)
        }
    }
}

private struct WhatsAppGrid: View {
    @EnvironmentObject var model: AppModel
    let kind: WhatsAppView.Kind
    var body: some View {
        let items = kind.of(model.scan.whatsapp)
        Group {
            if items.isEmpty { Notice(tool: .whatsapp, title: L("Sudah bersih"), text: L("Tidak ada yang ditemukan")) {} } else { SelectableGrid(items: items) }
        }
        .toolScreen(.whatsapp, title: kind.title)
    }
}

struct MediaViewer: View {
    let item: MediaItem
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if let player { VideoPlayer(player: player) }
                else if let image { Image(uiImage: image).resizable().scaledToFit() }
                else { ProgressView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black)
            .navigationTitle(item.date.medium).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(L("Tutup")) { dismiss() } }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: load).onDisappear { player?.pause() }
    }
    private func load() {
        if item.asset.mediaType == .video {
            let o = PHVideoRequestOptions(); o.isNetworkAccessAllowed = true
            PHImageManager.default().requestPlayerItem(forVideo: item.asset, options: o) { i, _ in
                Task { @MainActor in if let i { player = AVPlayer(playerItem: i); player?.play() } }
            }
        } else {
            let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImage(for: item.asset, targetSize: CGSize(width: 2400, height: 2400), contentMode: .aspectFit, options: o) { i, _ in image = i }
        }
    }
}

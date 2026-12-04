import SwiftUI
import Vision
import QuickLookThumbnailing

// MARK: - Engine

struct PhotoInfo: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let date: Date
    let pixels: Int
}

struct PhotoGroup: Identifiable, Hashable, Sendable {
    var id: String { photos.first?.id ?? UUID().uuidString }
    let photos: [PhotoInfo]   // best first
    var reclaim: Int64 { photos.dropFirst().reduce(0) { $0 + $1.size } }
}

enum SimilarPhotoScanner {
    static let exts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tiff", "webp", "gif", "bmp"]

    /// Photos are compared with Apple's Vision feature prints. To stay fast, each photo is only compared
    /// with its neighbours in time (bursts and repeated screenshots are taken close together).
    static func scan(root: URL, threshold: Float, progress: @Sendable (String) -> Void) -> [PhotoGroup] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .creationDateKey]
        guard let e = FS.fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                       errorHandler: { _, _ in true }) else { return [] }
        var files: [(URL, Int64, Date)] = []
        for case let u as URL in e {
            if u.path.hasPrefix(FS.library.path) { e.skipDescendants(); continue }
            guard exts.contains(u.pathExtension.lowercased()),
                  let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            let s = Int64(v.fileSize ?? 0)
            guard s > 20_000 else { continue }
            files.append((u, s, v.creationDate ?? .distantPast))
            if files.count >= 4000 { break }
        }
        files.sort { $0.2 < $1.2 }

        var prints: [VNFeaturePrintObservation?] = []
        var infos: [PhotoInfo] = []
        for (i, f) in files.enumerated() {
            if i % 25 == 0 { progress(L("Menganalisis foto {}/{}…", i, files.count)) }
            let handler = VNImageRequestHandler(url: f.0)
            let req = VNGenerateImageFeaturePrintRequest()
            try? handler.perform([req])
            prints.append(req.results?.first)
            var px = 0
            if let src = CGImageSourceCreateWithURL(f.0 as CFURL, nil),
               let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                px = ((p[kCGImagePropertyPixelWidth] as? Int) ?? 0) * ((p[kCGImagePropertyPixelHeight] as? Int) ?? 0)
            }
            infos.append(PhotoInfo(url: f.0, size: f.1, date: f.2, pixels: px))
        }

        // union-find over close-in-time pairs
        var parent = Array(0..<infos.count)
        func find(_ x: Int) -> Int { var x = x; while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }; return x }
        for i in 0..<infos.count {
            guard let a = prints[i] else { continue }
            for j in (i + 1)..<min(i + 40, infos.count) {
                guard let b = prints[j] else { continue }
                var d: Float = 0
                if (try? a.computeDistance(&d, to: b)) != nil, d < threshold { parent[find(j)] = find(i) }
            }
        }
        var groups: [Int: [PhotoInfo]] = [:]
        for i in 0..<infos.count { groups[find(i), default: []].append(infos[i]) }
        return groups.values.filter { $0.count > 1 }
            .map { PhotoGroup(photos: $0.sorted { ($0.pixels, $0.size) > ($1.pixels, $1.size) }) }
            .sorted { $0.reclaim > $1.reclaim }
    }
}

// MARK: - View

@MainActor
final class SimilarPhotosModel: ObservableObject {
    static let shared = SimilarPhotosModel()
    @Published var root = FS.home.appendingPathComponent("Pictures")
    @Published var strict = true
    @Published var groups: [PhotoGroup] = []
    @Published var selection: Set<String> = []
    @Published var scanning = false
    @Published var scanned = false
    @Published var status = ""

    func scan() async {
        scanning = true; status = L("Mengumpulkan foto…")
        let root = root, th: Float = strict ? 0.30 : 0.50
        let r = await Task.detached {
            SimilarPhotoScanner.scan(root: root, threshold: th) { s in Task { @MainActor in SimilarPhotosModel.shared.status = s } }
        }.value
        withAnimation(.spring) {
            groups = r
            selection = Set(r.flatMap { $0.photos.dropFirst().map(\.id) })
            scanning = false; scanned = true
        }
    }
    var selectedSize: Int64 { groups.flatMap(\.photos).filter { selection.contains($0.id) }.reduce(0) { $0 + $1.size } }
}

struct SimilarPhotosView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var m = SimilarPhotosModel.shared
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !m.scanned || m.scanning {
                Hero(module: .similarPhotos, title: m.scanning ? L("Membandingkan foto…") : L("Foto Mirip"),
                     subtitle: m.scanning ? m.status : L("Temukan foto yang nyaris sama, misalnya hasil jepret beruntun, screenshot berulang, atau versi edit. Djie Clean menyarankan satu foto terbaik untuk disimpan."),
                     busy: m.scanning)
                HStack(spacing: 10) {
                    Spacer()
                    PillButton(title: FS.pretty(m.root), icon: "folder") {
                        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { m.root = u }
                    }
                    Picker("", selection: $m.strict) { Text(L("Sangat mirip")).tag(true); Text(L("Agak mirip")).tag(false) }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 220)
                    Spacer()
                }
                Text(L("Library Foto (Photos) tidak dipindai. Hapus foto di sana lewat app Foto supaya sinkron iCloud tetap aman."))
                    .font(.caption).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity)
                HStack { Spacer(); RoundActionButton(title: L("Pindai"), busy: m.scanning) { Task { await m.scan() } }; Spacer() }
            } else if m.groups.isEmpty {
                Hero(module: .similarPhotos, title: L("Tidak ada foto mirip"), subtitle: L("Foto di {} semuanya berbeda.", FS.pretty(m.root)), done: true)
                HStack { Spacer(); RoundActionButton(title: L("Pindai")) { Task { await m.scan() } }; Spacer() }
            } else {
                ModuleHeader(module: .similarPhotos, subtitle: L("{} kelompok · {} bisa dilegakan", m.groups.count, m.groups.reduce(Int64(0)) { $0 + $1.reclaim }.bytes)) {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await m.scan() } }
                }
                let extras = m.groups.flatMap { $0.photos.dropFirst().map(\.id) }
                SelectionBar(total: extras.count, selected: m.selection.count, size: m.selectedSize.bytes,
                             all: { m.selection = Set(extras) }, none: { m.selection = [] },
                             quick: [(L("Simpan yang terbaik"), { m.selection = Set(extras) })])
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(Array(m.groups.enumerated()), id: \.element.id) { i, g in group(g).staggerIn(min(i, 8)) }
                    }
                    .padding(.bottom, 4)
                }
                HStack { Spacer()
                    RoundActionButton(title: L("Hapus"), disabled: m.selection.isEmpty,
                                      caption: L("{} foto · {}", m.selection.count, m.selectedSize.bytes)) { confirm = true }
                    Spacer() }
            }
        }
        .confirmationDialog(L("Pindahkan {} foto ke Trash?", m.selection.count), isPresented: $confirm) {
            Button(L("Pindahkan ke Trash"), role: .destructive) {
                let items = m.groups.flatMap(\.photos).filter { m.selection.contains($0.id) }
                    .map { CleanItem(name: $0.url.lastPathComponent, urls: [$0.url], size: $0.size, kind: nil) }
                Task {
                    let r = await Task.detached { Cleaner.trash(items) }.value
                    state.toast = L("{} dipindahkan ke Trash.", r.freed.bytes)
                    state.freedThisSession += r.freed
                    if r.failed.isEmpty { state.celebrate += 1 }
                    await m.scan()
                }
            }
        } message: { Text(L("Foto terbaik di tiap kelompok tetap disimpan. Masih bisa dikembalikan dari Trash.")) }
    }

    private func group(_ g: PhotoGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("{} foto mirip", g.photos.count)).font(.system(size: 13, weight: .semibold))
                Text(g.photos[0].date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(L("{} bisa dilegakan", g.reclaim.bytes)).font(.caption).foregroundStyle(Theme.amber)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(g.photos.enumerated()), id: \.element.id) { i, p in
                        PhotoTile(photo: p, best: i == 0, selected: m.selection.contains(p.id)) {
                            if m.selection.contains(p.id) { m.selection.remove(p.id) }
                            else if g.photos.filter({ !m.selection.contains($0.id) }).count > 1 { m.selection.insert(p.id) }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}

private struct PhotoTile: View {
    let photo: PhotoInfo
    let best: Bool
    let selected: Bool
    let toggle: () -> Void
    @State private var img: NSImage?

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let img { Image(nsImage: img).resizable().aspectRatio(contentMode: .fill) }
                    else { Color.black.opacity(0.25) }
                }
                .frame(width: 140, height: 110).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Image(systemName: selected ? "trash.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 18)).foregroundStyle(selected ? Theme.coral : Theme.lime).shadow(radius: 2).padding(5)
                if best {
                    Text("TERBAIK").font(.system(size: 8, weight: .heavy)).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Theme.lime, in: Capsule()).foregroundStyle(.black)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(5)
                }
            }
            .frame(width: 140, height: 110)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? Theme.coral : Theme.lime.opacity(0.6), lineWidth: 2))
            Text(photo.url.lastPathComponent).font(.system(size: 10)).lineLimit(1).frame(width: 140)
            Text("\(photo.size.bytes)\(photo.pixels > 0 ? " · \(String(format: "%.1f", Double(photo.pixels) / 1e6)) MP" : "")")
                .font(.system(size: 9)).foregroundStyle(.white.opacity(0.6))
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.open(photo.url) }
        .onTapGesture(perform: toggle)
        .help(selected ? L("Akan dihapus · klik untuk simpan") : L("Disimpan · klik untuk hapus"))
        .task(id: photo.id) {
            let req = QLThumbnailGenerator.Request(fileAt: photo.url, size: CGSize(width: 140, height: 110), scale: 2, representationTypes: .thumbnail)
            if let r = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { img = r.nsImage }
        }
    }
}

import CryptoKit
import Photos
import UIKit
import Vision

struct MediaItem: Identifiable, Hashable, @unchecked Sendable {
    let asset: PHAsset
    let size: Int64
    var id: String { asset.localIdentifier }
    var date: Date { asset.creationDate ?? .distantPast }
    var pixels: Int { asset.pixelWidth * asset.pixelHeight }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Photos that belong together. The first one is the suggestion to keep.
struct MediaGroup: Identifiable, Hashable, Sendable {
    let items: [MediaItem]
    var id: String { items[0].id }
    var reclaim: Int64 { items.dropFirst().reduce(0) { $0 + $1.size } }
}

/// Media a chat app saved to the gallery. iOS keeps each app's own storage closed, but these albums are readable.
struct ChatAlbum: Identifiable, Sendable {
    let title: String
    var items: [MediaItem]
    var id: String { title }
    var bytes: Int64 { items.reduce(0) { $0 + $1.size } }
    var isWhatsApp: Bool { title.lowercased().hasPrefix("whatsapp") }
}

struct PhotoScan: Sendable {
    var chats: [ChatAlbum] = []
    /// WhatsApp and WhatsApp Business albums together, newest first, each item once.
    var whatsapp: [MediaItem] {
        var seen = Set<String>()
        return chats.filter(\.isWhatsApp).flatMap(\.items).filter { seen.insert($0.id).inserted }.sorted { $0.date > $1.date }
    }
    var otherChats: [ChatAlbum] { chats.filter { !$0.isWhatsApp } }
    var duplicates: [MediaGroup] = []
    var similar: [MediaGroup] = []
    var screenshots: [MediaItem] = []
    var videos: [MediaItem] = []
    var photoCount = 0, videoCount = 0
    var photoBytes: Int64 = 0, videoBytes: Int64 = 0
}

enum PhotoScanner {
    static let largeVideo: Int64 = 20_000_000
    /// Vision distance below which two photos count as the same shot.
    static let threshold: Float = 0.30
    /// Similar photos are taken close together: bursts, retries, repeated framing.
    static let window: TimeInterval = 5 * 60

    /// Runs off the main thread. `progress` gets a status line and 0…1.
    static func scan(progress: @escaping @Sendable (String, Double) -> Void) async throws -> PhotoScan {
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let fetched = PHAsset.fetchAssets(with: opts)
        var out = PhotoScan()
        var photos: [MediaItem] = []

        for i in 0..<fetched.count {
            try Task.checkCancellation()
            if i % 50 == 0 { progress(L("Membaca galeri {}/{}", i, fetched.count), 0.35 * Double(i) / Double(max(fetched.count, 1))) }
            autoreleasepool {
                let a = fetched.object(at: i)
                let item = MediaItem(asset: a, size: fileSize(a))
                switch a.mediaType {
                case .video:
                    out.videoCount += 1; out.videoBytes += item.size
                    if item.size >= largeVideo { out.videos.append(item) }
                case .image:
                    out.photoCount += 1; out.photoBytes += item.size
                    photos.append(item)
                    if a.mediaSubtypes.contains(.photoScreenshot) { out.screenshots.append(item) }
                default: break
                }
            }
        }
        let sizes = Dictionary((photos + out.videos).map { ($0.id, $0.size) }, uniquingKeysWith: { a, _ in a })
        out.chats = chatAlbums(sizes)
        out.videos.sort { $0.size > $1.size }
        out.screenshots.reverse()

        progress(L("Mencari foto kembar…"), 0.36)
        out.duplicates = try await duplicates(photos)
        let extras = Set(out.duplicates.flatMap { $0.items.dropFirst().map(\.id) })
        let candidates = photos.filter { !extras.contains($0.id) && !$0.asset.mediaSubtypes.contains(.photoScreenshot) }
        out.similar = try similar(candidates) { done, total in
            progress(L("Membandingkan foto {}/{}", done, total), 0.4 + 0.6 * Double(done) / Double(max(total, 1)))
        }
        progress(L("Selesai"), 1)
        return out
    }

    static let chatApps = ["whatsapp", "telegram", "line", "signal", "instagram", "messenger", "wechat", "tiktok"]

    private static func chatAlbums(_ sizes: [String: Int64]) -> [ChatAlbum] {
        var out: [ChatAlbum] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { c, _, _ in
            guard let t = c.localizedTitle, let first = t.lowercased().split(separator: " ").first, chatApps.contains(String(first)) else { return }
            let opts = PHFetchOptions()
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            var items: [MediaItem] = []
            PHAsset.fetchAssets(in: c, options: opts).enumerateObjects { a, _, _ in
                items.append(MediaItem(asset: a, size: sizes[a.localIdentifier] ?? fileSize(a)))
            }
            if !items.isEmpty { out.append(ChatAlbum(title: t, items: items)) }
        }
        return out.sorted { $0.bytes > $1.bytes }
    }

    /// Total bytes of an asset, including the video half of a Live Photo and edits.
    static func fileSize(_ a: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: a).reduce(0) { sum, r in
            guard r.responds(to: NSSelectorFromString("fileSize")), let n = r.value(forKey: "fileSize") as? NSNumber else { return sum }
            return sum + n.int64Value
        }
    }

    // MARK: Exact duplicates

    /// Same dimensions and byte count first, then the original file's SHA-256 has to match.
    private static func duplicates(_ photos: [MediaItem]) async throws -> [MediaGroup] {
        let buckets = Dictionary(grouping: photos.filter { $0.size > 0 }) { "\($0.asset.pixelWidth)x\($0.asset.pixelHeight)-\($0.size)" }
        var groups: [MediaGroup] = []
        for bucket in buckets.values where bucket.count > 1 {
            var byHash: [String: [MediaItem]] = [:]
            for item in bucket {
                try Task.checkCancellation()
                if let h = await hash(item.asset) { byHash[h, default: []].append(item) }
            }
            groups += byHash.values.filter { $0.count > 1 }.map { MediaGroup(items: ranked($0)) }
        }
        return groups.sorted { ($0.reclaim, $0.id) > ($1.reclaim, $1.id) }
    }

    /// nil when the original only exists in iCloud: nothing is downloaded, so it is never called a duplicate.
    private static func hash(_ a: PHAsset) async -> String? {
        guard let res = PHAssetResource.assetResources(for: a).first(where: { $0.type == .photo }) else { return nil }
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = false
        let box = HashBox()
        return await withCheckedContinuation { c in
            PHAssetResourceManager.default().requestData(for: res, options: opts) { box.sha.update(data: $0) } completionHandler: { error in
                c.resume(returning: error == nil ? box.sha.finalize().map { String(format: "%02x", $0) }.joined() : nil)
            }
        }
    }
    private final class HashBox: @unchecked Sendable { var sha = SHA256() }

    // MARK: Similar photos

    /// Every photo is compared with the first photo of recent groups, so a slow pan
    /// can not chain unrelated pictures into one group.
    private static func similar(_ photos: [MediaItem], step: (Int, Int) -> Void) throws -> [MediaGroup] {
        let near = photos.enumerated().filter { i, p in
            (i > 0 && p.date.timeIntervalSince(photos[i - 1].date) < window)
                || (i + 1 < photos.count && photos[i + 1].date.timeIntervalSince(p.date) < window)
        }.map(\.element)

        var open: [(look: Look, items: [MediaItem])] = []
        var done: [[MediaItem]] = []
        for (i, p) in near.enumerated() {
            try Task.checkCancellation()
            if i % 5 == 0 { step(i, near.count) }
            autoreleasepool {
                done += open.filter { p.date.timeIntervalSince($0.items.last!.date) >= window }.map(\.items)
                open.removeAll { p.date.timeIntervalSince($0.items.last!.date) >= window }
                guard let f = look(p.asset) else { return }
                var best: (index: Int, distance: Float)?
                for (j, g) in open.enumerated() {
                    guard let d = f.distance(to: g.look) else { continue }
                    if d < best?.distance ?? .infinity { best = (j, d) }
                }
                if let best { open[best.index].items.append(p) } else { open.append((f, [p])) }
            }
        }
        done += open.map(\.items)
        return done.filter { $0.count > 1 }.map { MediaGroup(items: ranked($0)) }.sorted { ($0.reclaim, $0.id) > ($1.reclaim, $1.id) }
    }

    /// Two independent views of a photo. These results are preselected for deletion, so Vision's opinion
    /// alone is not enough: the coarse colours have to agree as well.
    struct Look {
        let print: VNFeaturePrintObservation?
        let colors: [UInt8]   // 16×16 RGBX

        init?(_ image: CGImage, print: VNFeaturePrintObservation?) {
            var px = [UInt8](repeating: 0, count: 16 * 16 * 4)
            let ok = px.withUnsafeMutableBytes { b -> Bool in
                guard let c = CGContext(data: b.baseAddress, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                c.interpolationQuality = .high
                c.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
                return true
            }
            guard ok else { return nil }
            colors = px
            // Without a working compute device Vision returns all zeros, which would match everything.
            self.print = print.flatMap { p in p.data.contains { $0 != 0 } ? p : nil }
        }

        /// Smaller is closer; nil when the photos are different.
        func distance(to o: Look) -> Float? {
            var sum = 0
            for i in colors.indices where i % 4 != 3 { sum += abs(Int(colors[i]) - Int(o.colors[i])) }
            let color = Float(sum) / Float(16 * 16 * 3 * 255)
            if let a = print, let b = o.print {
                var d: Float = 0
                guard (try? a.computeDistance(&d, to: b)) != nil, d < PhotoScanner.threshold, color < 0.15 else { return nil }
                return d
            }
            return color < 0.04 ? color : nil
        }
    }

    private static func look(_ a: PHAsset) -> Look? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .fast; o.isNetworkAccessAllowed = false
        var image: CGImage?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 320, height: 320), contentMode: .aspectFit, options: o) { i, _ in
            image = i?.cgImage
        }
        guard let image else { return nil }
        let req = VNGenerateImageFeaturePrintRequest()
        #if targetEnvironment(simulator)
        // The simulator has no Neural Engine.
        if let stages = try? req.supportedComputeStageDevices {
            for (stage, devices) in stages {
                if let cpu = devices.first(where: { if case .cpu = $0 { true } else { false } }) { req.setComputeDevice(cpu, for: stage) }
            }
        }
        #endif
        try? VNImageRequestHandler(cgImage: image).perform([req])
        return Look(image, print: req.results?.first)
    }

    /// Favourites first, then resolution, edits and file size.
    private static func ranked(_ items: [MediaItem]) -> [MediaItem] {
        items.sorted {
            if $0.asset.isFavorite != $1.asset.isFavorite { return $0.asset.isFavorite }
            if $0.pixels != $1.pixels { return $0.pixels > $1.pixels }
            if $0.asset.hasAdjustments != $1.asset.hasAdjustments { return $0.asset.hasAdjustments }
            if $0.size != $1.size { return $0.size > $1.size }
            return $0.date < $1.date
        }
    }
}

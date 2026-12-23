import Contacts
import Photos
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    enum ScanState { case idle, scanning, done }
    @Published var state = ScanState.idle
    @Published var scan = PhotoScan()
    @Published var status = ""
    @Published var progress = 0.0
    @Published var photoAccess = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published var askSettings = false
    @Published var disk = DiskSpace.read()
    @Published var toast: String?
    @Published var removed: Int64 = 0
    @Published var recentlyDeletedHint = false

    @Published var contactAccess = CNContactStore.authorizationStatus(for: .contacts)
    @Published var contacts: [ContactGroup]?
    @Published var contactTotal = 0
    @Published var contactBusy = false

    private var task: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    static let totalKey = "removed.total"
    var removedTotal: Int64 { Int64(UserDefaults.standard.integer(forKey: Self.totalKey)) }

    func say(_ s: String) {
        toastTask?.cancel()
        withAnimation(.snappy) { toast = s }
        AccessibilityNotification.Announcement(s).post()
        toastTask = Task { try? await Task.sleep(for: .seconds(3.5)); if !Task.isCancelled { withAnimation { toast = nil } } }
    }

    // MARK: Photos

    func startScan() {
        guard state != .scanning else { return }
        task = Task {
            photoAccess = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard photoAccess == .authorized || photoAccess == .limited else { askSettings = true; return }
            state = .scanning; progress = 0; status = L("Membaca galeri…")
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            let work = Task.detached(priority: .userInitiated) {
                try await PhotoScanner.scan { s, p in Task { @MainActor in self.status = s; self.progress = p } }
            }
            do {
                scan = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
                if contactAccess == .authorized { await scanContacts() }
                disk = .read()
                withAnimation(.snappy) { state = .done }
            } catch { withAnimation(.snappy) { state = .idle } }
        }
    }
    func cancelScan() { task?.cancel() }

    var extrasIDs: Set<String> { Set((scan.duplicates + scan.similar).flatMap { $0.items.dropFirst().map(\.id) }) }

    /// iOS shows its own confirmation, and the photos stay in Recently Deleted for 30 days.
    func delete(_ items: [MediaItem]) async -> Bool {
        guard !items.isEmpty else { return false }
        let assets = items.map(\.asset)
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(assets as NSArray) }
        } catch let e as PHPhotosError where e.code == .userCancelled {
            return false
        } catch { say(L("Gagal menghapus: {}", error.localizedDescription)); return false }
        let gone = Set(items.map(\.id)), bytes = items.reduce(Int64(0)) { $0 + $1.size }
        func keep(_ g: [MediaGroup]) -> [MediaGroup] {
            g.compactMap { let left = $0.items.filter { !gone.contains($0.id) }; return left.count > 1 ? MediaGroup(items: left) : nil }
        }
        withAnimation(.snappy) {
            scan.duplicates = keep(scan.duplicates); scan.similar = keep(scan.similar)
            scan.screenshots.removeAll { gone.contains($0.id) }; scan.videos.removeAll { gone.contains($0.id) }
            for i in scan.chats.indices { scan.chats[i].items.removeAll { gone.contains($0.id) } }
            scan.chats.removeAll { $0.items.isEmpty }
            for i in items { if i.asset.mediaType == .video { scan.videoCount -= 1; scan.videoBytes -= i.size } else { scan.photoCount -= 1; scan.photoBytes -= i.size } }
        }
        count(bytes); recentlyDeletedHint = true
        say(L("{} dipindahkan ke Baru Dihapus.", bytes.bytes))
        return true
    }

    func count(_ bytes: Int64) {
        removed += bytes
        UserDefaults.standard.set(Int(removedTotal + bytes), forKey: Self.totalKey)
        disk = .read()
    }

    // MARK: Contacts

    func requestContacts() async {
        if contactAccess == .notDetermined { _ = try? await CNContactStore().requestAccess(for: .contacts) }
        contactAccess = CNContactStore.authorizationStatus(for: .contacts)
        await scanContacts()
    }

    var canReadContacts: Bool {
        if contactAccess == .authorized { return true }
        if #available(iOS 18, *) { return contactAccess == .limited }
        return false
    }

    func scanContacts() async {
        guard canReadContacts else { return }
        contactBusy = true; defer { contactBusy = false }
        guard let r = try? await Task.detached(operation: { try ContactScanner.scan() }).value else { say(L("Kontak tidak bisa dibaca.")); return }
        contactTotal = r.total
        withAnimation(.snappy) { contacts = r.groups }
    }

    func merge(_ g: ContactGroup) async {
        do {
            _ = try await Task.detached { try ContactScanner.merge(g) }.value
            say(L("{} kontak digabung jadi satu.", g.contacts.count))
        } catch { say(L("Kontak ini tidak bisa digabung: {}", error.localizedDescription)) }
        await scanContacts()
    }
}

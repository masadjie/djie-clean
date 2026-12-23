import Contacts
import SwiftUI

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    @State private var merging: ContactGroup?

    var body: some View {
        content.toolScreen(.contacts)
            .task { if model.contacts == nil, model.canReadContacts { await model.scanContacts() } }
            .alert(L("Gabungkan kontak ini?"), isPresented: Binding(get: { merging != nil }, set: { if !$0 { merging = nil } }), presenting: merging) { g in
                Button(L("Gabungkan {} kontak", g.contacts.count)) { Task { await model.merge(g) } }
                Button(L("Batal"), role: .cancel) {}
            } message: { _ in
                Text(L("Nomor, email, dan alamat disatukan, lalu kontak lainnya dihapus. Kontak asli dicadangkan ke app File. Kolom Catatan tidak bisa dibaca app mana pun tanpa izin khusus Apple, jadi catatan di kontak yang dihapus akan hilang."))
            }
    }

    @ViewBuilder private var content: some View {
        if model.contactAccess == .denied || model.contactAccess == .restricted {
            Notice(tool: .contacts, title: L("Akses Kontak dimatikan"), text: L("Nyalakan Kontak untuk Djie Clean di Pengaturan.")) {
                WideButton(title: L("Buka Pengaturan")) { openSettings() }
            }
        } else if let groups = model.contacts {
            if groups.isEmpty {
                Notice(tool: .contacts, title: L("Sudah rapi"), text: L("Tidak ada kontak ganda dari {} kontak.", model.contactTotal)) {}
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        Text(L("Cek dulu apakah memang orang yang sama. Nomor rumah atau kantor bisa dipakai beberapa orang."))
                            .font(.subheadline).foregroundStyle(Theme.soft)
                        ForEach(groups) { card($0) }
                    }
                    .padding(20)
                }
                .disabled(model.contactBusy)
            }
        } else if model.contactBusy {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Notice(tool: .contacts, title: L("Kontak Ganda"), text: L("Cari kontak dengan nomor, email, atau nama yang sama, lalu gabungkan satu per satu.")) {
                RoundButton(title: L("Periksa"), tool: .contacts) { Task { await model.requestContacts() } }
            }
        }
    }

    private func card(_ g: ContactGroup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(reason(g.reason)).font(.caption.weight(.semibold)).foregroundStyle(Tool.contacts.accent)
            ForEach(g.contacts, id: \.identifier) { c in
                HStack(spacing: 12) {
                    Text(ContactScanner.name(c).prefix(1).uppercased()).font(.headline).frame(width: 40, height: 40).background(.white.opacity(0.16), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ContactScanner.name(c)).font(.headline)
                        Text((c.phoneNumbers.map(\.value.stringValue) + c.emailAddresses.map { $0.value as String }).joined(separator: ", "))
                            .font(.footnote).foregroundStyle(Theme.soft)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Button { merging = g } label: {
                Label(L("Gabungkan"), systemImage: "arrow.triangle.merge").font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44).background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(PressStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func reason(_ r: ContactGroup.Reason) -> String {
        switch r { case .phone: L("Nomor sama"); case .email: L("Email sama"); case .name: L("Nama sama") }
    }
}

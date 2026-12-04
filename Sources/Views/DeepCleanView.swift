import SwiftUI

struct DeepCleanView: View {
    @EnvironmentObject var state: AppState
    @State private var confirm = false
    @State private var expanded: Set<DeepGroup> = []

    var body: some View {
        VStack(spacing: 16) {
            if !state.deepScanned || state.deepScanning {
                Hero(module: .deep,
                     title: state.deepScanning ? L("Menyelam lebih dalam…") : L("Deep Clean"),
                     subtitle: L("Bersih-bersih tingkat lanjut: cache browser & aplikasi, lampiran Mail, backup iPhone lama, sisa Xcode, node_modules lama dan installer yang terlupa."),
                     busy: state.deepScanning)
                if !state.hasFullDiskAccess {
                    PillButton(title: L("Beri Akses Disk Penuh untuk hasil lengkap"), icon: "lock.open") { state.showPermissions = true }
                }
                RoundActionButton(title: L("Pindai"), busy: state.deepScanning) { Task { await state.scanDeep() } }
            } else if state.deep.isEmpty {
                Hero(module: .deep, title: L("Sudah bersih sampai dalam"), subtitle: L("Tidak ada yang perlu dibersihkan."), done: true)
                RoundActionButton(title: L("Pindai")) { Task { await state.scanDeep() } }
            } else {
                ModuleHeader(module: .deep, subtitle: L("{} ditemukan di {} kategori", state.deepTotal.bytes, groups.count)) {
                    PillButton(title: L("Pindai ulang"), icon: "arrow.clockwise") { Task { await state.scanDeep() } }
                }
                SelectionBar(total: state.deep.count, selected: state.deepSelection.count, size: state.deepSelectedSize.bytes,
                             all: { state.deepSelection = Set(state.deep.map(\.id)) }, none: { state.deepSelection = [] },
                             invert: { state.deepSelection = Set(state.deep.map(\.id)).subtracting(state.deepSelection) },
                             quick: [(L("Yang aman saja"), { state.deepSelection = Set(state.deep.filter(\.safe).map(\.id)) })])
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(groups.enumerated()), id: \.element) { i, g in
                            GroupCard(group: g, items: state.deep.filter { $0.group == g },
                                      expanded: expanded.contains(g)) {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                                    if expanded.contains(g) { expanded.remove(g) } else { expanded.insert(g) }
                                }
                            }
                            .staggerIn(i)
                        }
                    }
                    .padding(.bottom, 4)
                }
                RoundActionButton(title: L("Bersihkan"), disabled: state.deepSelection.isEmpty,
                                  caption: L("{} item · {}", state.deepSelection.count, state.deepSelectedSize.bytes)) { confirm = true }
            }
        }
        .confirmationDialog(L("Pindahkan {} ke Trash?", state.deepSelectedSize.bytes), isPresented: $confirm) {
            Button(L("Bersihkan")) { Task { await state.cleanDeep() } }
        } message: {
            Text(L("{} item dipindahkan ke Trash dan masih bisa dikembalikan. Tutup browser & aplikasi terkait dulu supaya cache-nya tidak langsung dibuat lagi.", state.deepSelection.count))
        }
    }

    private var groups: [DeepGroup] {
        DeepGroup.allCases.filter { g in state.deep.contains { $0.group == g } }
    }
}

private struct GroupCard: View {
    @EnvironmentObject var state: AppState
    let group: DeepGroup
    let items: [DeepItem]
    let expanded: Bool
    let toggleExpand: () -> Void

    private var ids: Set<String> { Set(items.map(\.id)) }
    private var selectedCount: Int { ids.intersection(state.deepSelection).count }
    private var total: Int64 { items.reduce(0) { $0 + $1.size } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.spring(response: 0.3)) {
                        if selectedCount == items.count { state.deepSelection.subtract(ids) } else { state.deepSelection.formUnion(ids) }
                    }
                } label: {
                    Image(systemName: selectedCount == 0 ? "circle" : selectedCount == items.count ? "checkmark.circle.fill" : "minus.circle.fill")
                        .font(.system(size: 18)).foregroundStyle(selectedCount == 0 ? .white.opacity(0.5) : Theme.lime)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressableStyle())

                Image(systemName: group.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(LinearGradient(colors: [Module.deep.accent.opacity(0.9), Module.deep.tint], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(group.title).font(.system(size: 14, weight: .semibold))
                        if items.contains(where: { !$0.safe }) {
                            Text(L("Tinjau dulu")).font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Theme.amber.opacity(0.3), in: Capsule())
                        }
                    }
                    Text(group.detail).font(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(expanded ? nil : 1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(total.bytes).font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(L("{} item", items.count)).font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
            .padding(14)
            .contentShape(Rectangle())
            .onTapGesture(perform: toggleExpand)

            if expanded {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        Divider().overlay(Color.white.opacity(0.08))
                        ItemRow(item: item)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct ItemRow: View {
    @EnvironmentObject var state: AppState
    let item: DeepItem
    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { state.deepSelection.contains(item.id) },
                set: { on in if on { state.deepSelection.insert(item.id) } else { state.deepSelection.remove(item.id) } }
            )).toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.callout).lineLimit(1)
                Text(item.note ?? (item.urls.count == 1 ? FS.pretty(item.urls[0]) : "\(item.urls.count) folder"))
                    .font(.caption).foregroundStyle(.white.opacity(0.55)).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text(item.size.bytes).font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.8))
            Button { FS.reveal(item.urls[0]) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless).help(L("Tampilkan di Finder"))
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .padding(.leading, 30)
    }
}

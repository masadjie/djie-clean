import SwiftUI

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var selection: Module = .dashboard
    /// The module opened with "Review" on the Smart Scan results; it shows a way back to them.
    @State private var openedFromScan: Module?

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(selection: $selection)
                .frame(width: 232)
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    if !state.hasFullDiskAccess { FullDiskBanner() }
                    if openedFromScan == selection {
                        HStack {
                            PillButton(title: L("Kembali ke Pindai Cerdas"), icon: "chevron.left") { selection = .dashboard }
                                .keyboardShortcut("[", modifiers: .command)
                                .help(L("Kembali ke hasil Pindai Cerdas (⌘[)"))
                            Spacer()
                        }
                        .padding(.horizontal, 32).padding(.top, 18).padding(.bottom, -18)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    Group {
                        switch selection {
                        case .dashboard: DashboardView(go: { openedFromScan = $0; selection = $0 })
                        case .junk: JunkView()
                        case .deep: DeepCleanView()
                        case .monitor: MonitorView()
                        case .chatFiles: ChatFilesView()
                        case .cloud: CloudView()
                        case .spaceLens: SpaceLensView()
                        case .duplicates: DuplicatesView()
                        case .malware: MalwareView()
                        case .maintenance: MaintenanceView()
                        case .network: NetworkView()
                        case .speedtest: SpeedTestView()
                        case .wifi: WiFiView()
                        case .about: AboutView()
                        case .donate: DonateView()
                        case .privacy: PrivacyView()
                        case .updater: UpdaterView()
                        case .similarPhotos: SimilarPhotosView()
                        case .shredder: ShredderView()
                        case .large: LargeFilesView()
                        case .uninstaller: UninstallerView()
                        case .startup: StartupView()
                        case .trash: TrashView()
                        }
                    }
                    .padding(.horizontal, 32).padding(.top, 34).padding(.bottom, 26)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)).combined(with: .offset(y: 12)),
                                            removal: .opacity))
                    .id(selection)
                    .environment(\.currentModule, selection)
                }
                ConfettiBurst(trigger: state.celebrate)
                if let t = state.toast { Toast(text: t) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background(selection))
        .foregroundStyle(.white)
        .tint(.white)
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: selection)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: state.toast)
        .sheet(isPresented: $state.showPermissions) { PermissionsSheet() }
        .onChange(of: selection) { if selection != openedFromScan { openedFromScan = nil } }
        .onChange(of: state.requestedModule) {
            if let m = state.requestedModule { selection = m; state.requestedModule = nil }
        }
        .onAppear { if let m = state.requestedModule { selection = m; state.requestedModule = nil } }
        .alert(item: $state.permissionAlert) { kind in
            Alert(title: Text(L("Izin {} belum diberikan", kind.title)),
                  message: Text(kind.why + L(" Buka Pengaturan, nyalakan Djie Clean, lalu coba lagi.")),
                  primaryButton: .default(Text(L("Buka Pengaturan"))) { Permissions.open(kind) },
                  secondaryButton: .cancel(Text(L("Nanti"))))
        }
    }
}

/// Labeled sidebar: logo, grouped modules (icon tile + name + one-line hint), permissions at the bottom.
private struct Sidebar: View {
    @EnvironmentObject var state: AppState
    @Binding var selection: Module

    private var sections: [(String, [Module])] {
        var out: [(String, [Module])] = []
        for m in Module.allCases {
            if let i = out.firstIndex(where: { $0.0 == m.section }) { out[i].1.append(m) } else { out.append((m.section, [m])) }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Djie Clean")).font(.system(size: 15, weight: .bold, design: .rounded))
                    HStack(spacing: 5) {
                        Text(L("Perawatan Mac")).foregroundStyle(.white.opacity(0.55))
                        Button { selection = .about } label: {
                            Text("v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"))
                                .font(.system(size: 9, weight: .bold, design: .rounded)).monospacedDigit()
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Color.white.opacity(0.14), in: Capsule())
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain).help(L("Versi Djie Clean · lihat Tentang"))
                    }
                    .font(.system(size: 10))
                }
            }
            .padding(.leading, 18).padding(.top, 44).padding(.bottom, 16)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(sections, id: \.0) { section, mods in
                        if !section.isEmpty {
                            Text(section.uppercased())
                                .font(.system(size: 10, weight: .bold)).tracking(0.8)
                                .foregroundStyle(.white.opacity(0.45))
                                .padding(.leading, 12).padding(.top, 14).padding(.bottom, 5)
                        }
                        ForEach(mods) { m in
                            SidebarRow(module: m, selected: selection == m) { selection = m }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }

            Spacer(minLength: 8)
            if state.freedThisSession > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "leaf.fill").foregroundStyle(Theme.lime)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("Dilegakan sesi ini")).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                        Text(state.freedThisSession.bytes).font(.system(size: 13, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
                .transition(.opacity)
            }
            Button { state.showPermissions = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: state.hasFullDiskAccess ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(state.hasFullDiskAccess ? Theme.lime : Theme.amber)
                    Text(state.hasFullDiskAccess ? L("Izin lengkap") : L("Izin belum lengkap"))
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    if !state.hasFullDiskAccess { Circle().fill(Theme.coral).frame(width: 8, height: 8) }
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 10).padding(.bottom, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.25))
        .background(.ultraThinMaterial.opacity(0.5))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1) }
    }
}

private struct SidebarRow: View {
    let module: Module
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: module.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(LinearGradient(colors: [module.accent, module.tint], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .shadow(color: selected ? module.accent.opacity(0.6) : .clear, radius: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(module.title).font(.system(size: 13, weight: selected ? .semibold : .medium))
                    Text(module.subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.16 : hover ? 0.07 : 0))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(selected ? 0.18 : 0)))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: selected)
    }
}

struct FullDiskBanner: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield.fill").foregroundStyle(Theme.amber)
            Text(LocalizedStringKey(L("Beri Djie Clean **Full Disk Access** supaya bisa memindai semua folder (termasuk Trash).")))
                .font(.callout)
            Spacer()
            PillButton(title: L("Beri izin"), icon: "lock.open") { state.showPermissions = true }
        }
        .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 10)
        .background(Color.black.opacity(0.25))
    }
}

struct Toast: View {
    @EnvironmentObject var state: AppState
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime)
            Text(text).font(.callout.weight(.medium))
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.bottom, 140)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: text) {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { state.toast = nil }
        }
    }
}

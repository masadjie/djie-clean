import SwiftUI

@main
struct DjieCleanMobileApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var folder = FolderModel()
    @StateObject private var language = Language.shared
    var body: some Scene {
        WindowGroup {
            RootView()
                .id(language.choice)
                .environmentObject(model).environmentObject(folder)
                .environment(\.locale, L10n.locale)
                .preferredColorScheme(.dark).tint(.white)
        }
    }
}

struct RootView: View {
    enum Tab: Hashable { case scan, tools, monitor, about }
    @EnvironmentObject var model: AppModel
    @AppStorage("tab.about") private var openAbout = false
    @State private var tab = Tab.scan
    var body: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label(L("Pindai"), systemImage: "sparkles") }.tag(Tab.scan)
            ToolsView().tabItem { Label(L("Alat"), systemImage: "square.grid.2x2.fill") }.tag(Tab.tools)
            NavigationStack { MonitorView() }.tabItem { Label(L("Monitor"), systemImage: Tool.monitor.icon) }.tag(Tab.monitor)
            NavigationStack { AboutView() }.tabItem { Label(L("Tentang"), systemImage: "info.circle.fill") }.tag(Tab.about)
        }
        .overlay(alignment: .top) {
            if let t = model.toast {
                Text(t).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(.black.opacity(0.85), in: Capsule()).foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert(L("Djie Clean butuh akses Foto"), isPresented: $model.askSettings) {
            Button(L("Buka Pengaturan")) { openSettings() }
            Button(L("Nanti"), role: .cancel) {}
        } message: { Text(L("Pilih Akses Penuh supaya semua foto bisa diperiksa. Foto tidak dikirim ke mana pun.")) }
        .onAppear { if openAbout { tab = .about; openAbout = false } }
    }
}

@MainActor func openSettings() {
    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
}

/// One place that maps a tool to its screen.
struct ToolScreen: View {
    let tool: Tool
    var body: some View {
        switch tool {
        case .duplicates, .similar: PhotoGroupsView(tool: tool)
        case .screenshots, .videos: PhotoGridView(tool: tool)
        case .whatsapp: WhatsAppView()
        case .chat: ChatMediaView()
        case .contacts: ContactsView()
        case .files, .fileDuplicates, .spaceMap: FolderView(tool: tool)
        case .monitor: MonitorView()
        case .network: NetworkView()
        case .speedtest: SpeedTestView()
        case .guides: GuidesView()
        case .about: AboutView()
        case .donate: DonateView()
        case .scan: EmptyView()
        }
    }
}

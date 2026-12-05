import Foundation
import SwiftUI
import AppKit

/// App language: Indonesian (the text written in the code) or English (dictionary `en.json`).
/// Same approach as Djie Shell. The choice is stored on this Mac and applies after a restart.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, id, en
    var id: String { rawValue }

    static let storageKey = "app.language"

    var title: String {
        switch self {
        case .system: L("Ikuti sistem")
        case .id: "Bahasa Indonesia"
        case .en: "English"
        }
    }

    static var choice: AppLanguage {
        get { AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }

    static let resolved: String = {
        if let forced = ProcessInfo.processInfo.environment["DJIE_LANG"], ["id", "en"].contains(forced) { return forced }
        return choice.language
    }()

    var language: String {
        switch self {
        case .id: return "id"
        case .en: return "en"
        case .system: return Locale.preferredLanguages.first.map { $0.hasPrefix("id") || $0.hasPrefix("in") } == true ? "id" : "en"
        }
    }
}

final class L10n: @unchecked Sendable {
    static let shared = L10n()

    let english: Bool
    private let table: [String: String]

    private init() {
        english = AppLanguage.resolved == "en"
        guard english, let url = Bundle.main.url(forResource: "en", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let t = try? JSONDecoder().decode([String: String].self, from: data) else { table = [:]; return }
        table = t
    }

    func text(_ s: String) -> String {
        guard english else { return s }
        return table[s] ?? s
    }
}

/// UI text in the active language. `{}` is filled with `args` in order: `L("{} file dipilih", n)`.
func L(_ s: String, _ args: Any...) -> String {
    var out = L10n.shared.text(s)
    for a in args {
        guard let r = out.range(of: "{}") else { break }
        out.replaceSubrange(r, with: String(describing: a))
    }
    return out
}

@MainActor
enum LanguageSwitch {
    static func choose(_ lang: AppLanguage) {
        guard lang != AppLanguage.choice else { return }
        AppLanguage.choice = lang
        let alert = NSAlert()
        let toEnglish = lang.language == "en"
        alert.messageText = toEnglish ? "Restart Djie Clean to apply the language" : "Buka ulang Djie Clean untuk menerapkan bahasa"
        alert.informativeText = toEnglish ? "The new language is applied after Djie Clean restarts." : "Bahasa baru diterapkan setelah Djie Clean dibuka ulang."
        alert.addButton(withTitle: toEnglish ? "Restart now" : "Buka ulang sekarang")
        alert.addButton(withTitle: toEnglish ? "Later" : "Nanti")
        if alert.runModal() == .alertFirstButtonReturn { relaunch() }
    }

    static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.8; open \"$0\"", Bundle.main.bundlePath]
        try? p.run()
        AppLife.quit()
    }
}

/// Language picker (About page and the menu bar settings).
struct LanguagePicker: View {
    @State private var choice = AppLanguage.choice
    var body: some View {
        Picker("", selection: Binding(get: { choice }, set: { choice = $0; LanguageSwitch.choose($0) })) {
            ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
    }
}

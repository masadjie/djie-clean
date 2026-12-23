import SwiftUI

/// Indonesian is written in the code; `en.json` holds the English text. Same approach as the Mac app,
/// but a language change applies right away: the root view is rebuilt when `Language.current` changes.
@MainActor
final class Language: ObservableObject {
    static let shared = Language()
    static let key = "app.language"

    @Published var choice: String {
        didSet {
            UserDefaults.standard.set(choice, forKey: Self.key)
            L10n.use(english: Self.isEnglish(choice))
        }
    }

    private init() {
        choice = UserDefaults.standard.string(forKey: Self.key) ?? "system"
        L10n.use(english: Self.isEnglish(choice))
    }

    static func isEnglish(_ choice: String) -> Bool {
        if choice != "system" { return choice == "en" }
        let first = Locale.preferredLanguages.first ?? "en"
        return !(first.hasPrefix("id") || first.hasPrefix("in"))
    }
}

enum L10n {
    private static let table: [String: String] = {
        guard let url = Bundle.main.url(forResource: "en", withExtension: "json"), let d = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: d)) ?? [:]
    }()
    nonisolated(unsafe) private(set) static var english = false
    static func use(english on: Bool) { english = on }
    /// `one` picks the English singular, stored under "key|1".
    static func text(_ s: String, one: Bool = false) -> String {
        guard english else { return s }
        return (one ? table[s + "|1"] : nil) ?? table[s] ?? s
    }
    static var locale: Locale { Locale(identifier: english ? "en" : "id") }
}

/// UI text in the active language. `{}` is filled with `args` in order.
func L(_ s: String, _ args: Any...) -> String {
    var out = L10n.text(s, one: (args.first as? Int) == 1)
    for a in args {
        guard let r = out.range(of: "{}") else { break }
        out.replaceSubrange(r, with: String(describing: a))
    }
    return out
}

extension Int64 {
    var bytes: String { ByteCountFormatter.string(fromByteCount: self, countStyle: .file) }
}
extension Date {
    var medium: String { formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(L10n.locale)) }
}

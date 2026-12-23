import Foundation

/// The app's words in the person's language. The code and atlas.json are written in English, and the English text is the
/// key: Data/text-<language>.json, made by i18n/build.py, holds the rest. What it lacks stays English.
struct Words: Decodable {
    /// What the app itself says. Apart from the atlas's words: "Body" is a tab here and a part of a vertebra there.
    let ui: [String: String]
    let words: [String: String]
    /// A structure's clue, by structure: text a quiz shows, then text it hides, in turn.
    let clues: [String: [String]]
    /// The Latin of a name, by its English name, where it says something the translated name does not.
    let latin: [String: String]

    /// The one of the app's languages the person reads, as iOS settled it from their settings for this app.
    static let language = String((Bundle.main.preferredLocalizations.first ?? "en").prefix(2))

    /// Nil in English.
    static let current: Words? = Words.load(language)

    static func load(_ language: String) -> Words? {
        guard language != "en", let url = Bundle.main.url(forResource: "text-\(language)", withExtension: "json", subdirectory: "Data"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return try? JSONDecoder().decode(Words.self, from: data)
    }

    /// A name inside an English sentence starts small; other languages keep it as it is written.
    static func inside(_ name: String) -> String { current == nil ? name.prefix(1).lowercased() + name.dropFirst() : name }
}

/// The text in the person's language, with `{0}`, `{1}` filled in.
func tr(_ english: String, _ values: Any...) -> String {
    var text = Words.current?.ui[english] ?? english
    for (i, value) in values.enumerated() { text = text.replacingOccurrences(of: "{\(i)}", with: "\(value)") }
    return text
}

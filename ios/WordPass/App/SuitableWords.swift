import PassphraseKit

/// The EFF lists hold a few words people wouldn't want to see in a password,
/// or read out to someone. The app leaves them out; imported lists are used
/// as they are.
extension BuiltInWordList {
    var suitableWords: [String] { Self.suitable[self] ?? words }

    /// Like `title`, with the number of words the app uses.
    var appTitle: String {
        let name = title.prefix { $0 != "(" }.trimmingCharacters(in: .whitespaces)
        return "\(name) (\(suitableWords.count.formatted()) words)"
    }

    private static let suitable = Dictionary(
        uniqueKeysWithValues: allCases.map { list in (list, list.words.filter { !unsuitable.contains($0) }) })

    static let unsuitable: Set<String> = [
        "absinthe", "aids", "arousal", "arson", "arsonist", "asinine", "backstab", "badass", "bully",
        "cannabis", "cathouse", "caucasian", "chokehold", "chubby", "coathanger", "crazed", "crazily",
        "craziness", "crazy", "cruelty", "cult", "deceased", "disabled", "douche", "enslave", "excretory",
        "fascism", "fetal", "flirt", "fondling", "gonad", "gore", "gory", "groin", "grope", "handcuff",
        "handgun", "hardcore", "hate", "hatred", "hazing", "hump", "humped", "hunchback", "imbecile",
        "impotence", "islam", "islamic", "islamist", "jockstrap", "lard", "lunacy", "lustfully", "lustily",
        "lustiness", "lusty", "mating", "mongrel", "mortician", "mortuary", "negligee", "nicotine", "ogle",
        "opium", "ovary", "panty", "pantyhose", "paralysis", "paralyze", "predator", "pregnancy", "pregnant",
        "prozac", "prude", "psychopath", "racism", "rectal", "savage", "sedate", "sedation", "sedative",
        "seduce", "seducing", "sensually", "sensuous", "shank", "skinny", "spinster", "strangle", "suffocate",
        "sultry", "swinger", "synagogue", "thong", "thrash", "unclothed", "undress", "unisexual", "unwed",
        "valium", "womb",
    ]
}

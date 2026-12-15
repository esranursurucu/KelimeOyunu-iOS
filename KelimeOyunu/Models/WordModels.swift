import Foundation

enum TurkishText {
    static let trLocale = Locale(identifier: "tr_TR")

    /// Görüntüleme için Türkçe büyük harfe çevirir (i -> İ, ı -> I)
    static func uppercase(_ text: String) -> String {
        text.uppercased(with: trLocale)
    }

    /// Cevap karşılaştırması için boşlukları, noktalama işaretlerini ve şapkalı harfleri normalize eder
    static func normalizeForComparison(_ text: String) -> String {
        let upper = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased(with: trLocale)

        let replacements: [Character: Character] = [
            "Â": "A",
            "Î": "İ",
            "Û": "U"
        ]

        let mapped = upper.map { replacements[$0] ?? $0 }
        return String(mapped.filter { $0.isLetter })
    }
}

struct WordItem: Codable, Identifiable, Hashable {
    let id: String
    let word: String        // Örn: "ÖYKÜ" veya "GÖZ ATMAK"
    let clue: String        // İpucu / TDK tanımı
    let category: String    // "TDK" veya "Deyim"

    /// Boşluklar hariç gerçek harf sayısı (4...11)
    var letterCount: Int {
        displayCharacters.filter { $0 != " " }.count
    }

    /// Ekranda kutucuk olarak çizilecek karakter dizisi (boşluklar kelimeler arası ayraç olur)
    var displayCharacters: [Character] {
        Array(TurkishText.uppercase(word))
    }

    /// Sadece harf olan indeksler (harf alma mekaniği boşlukları atlar)
    var letterIndices: [Int] {
        displayCharacters.enumerated().compactMap { index, char in
            char == " " ? nil : index
        }
    }
}

/// JSON dosyasının kök yapısı: {"4": [...], "5": [...], ..., "11": [...]}
typealias WordPoolDictionary = [String: [WordItem]]

import Foundation

final class WordBankService {
    static let shared = WordBankService()

    private let usedIDsKey = "kelime_oyunu_used_word_ids_v1"
    private let requiredLengths = Array(4...11) // 4..11 harf
    private let wordsPerLength = 2              // Her uzunluktan 2 kelime = toplam 16 kelime

    private var pool: [Int: [WordItem]] = [:]

    private init() {
        loadBundledWords()
    }

    /// Bundle içindeki words.json dosyasını yükler ve harf sayısını doğrular
    func loadBundledWords(filename: String = "words") {
        guard let url = Bundle.main.url(forResource: filename, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WordPoolDictionary.self, from: data) else {
            print("⚠️ \(filename).json bulunamadı veya okunamadı.")
            return
        }

        var validatedPool: [Int: [WordItem]] = [:]
        for (key, items) in decoded {
            if let length = Int(key) {
                // Hatalı harf sayısına sahip veri varsa otomatik elenir
                validatedPool[length] = items.filter { $0.letterCount == length }
            }
        }
        self.pool = validatedPool
    }

    /// 4'ten 11'e kadar her uzunluktan 2'şer adet olmak üzere 16 kelimelik benzersiz bir oyun seti üretir
    func generateMatchWords() -> [WordItem] {
        var usedIDs = loadUsedIDs()
        var matchWords: [WordItem] = []

        for length in requiredLengths {
            guard let allInBucket = pool[length], !allInBucket.isEmpty else { continue }

            var unused = allInBucket.filter { !usedIDs.contains($0.id) }.shuffled()

            // Havuzda yeterli görülmemiş kelime kalmadıysa sadece bu harf grubunu sıfırla ve karıştır
            if unused.count < wordsPerLength {
                let bucketIDs = Set(allInBucket.map(\.id))
                usedIDs.subtract(bucketIDs)
                unused = allInBucket.shuffled()
            }

            let picked = Array(unused.prefix(wordsPerLength))
            picked.forEach { usedIDs.insert($0.id) }
            matchWords.append(contentsOf: picked)
        }

        saveUsedIDs(usedIDs)
        return matchWords
    }

    /// Toplam yüklü kelime sayısını gösterir
    var totalWordCount: Int {
        pool.values.reduce(0) { $0 + $1.count }
    }

    func resetHistory() {
        UserDefaults.standard.removeObject(forKey: usedIDsKey)
    }

    private func loadUsedIDs() -> Set<String> {
        let array = UserDefaults.standard.stringArray(forKey: usedIDsKey) ?? []
        return Set(array)
    }

    private func saveUsedIDs(_ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids), forKey: usedIDsKey)
    }
}

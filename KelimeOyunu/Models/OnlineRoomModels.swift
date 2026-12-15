import Foundation

enum OnlineRoomMode: String, Codable, Sendable, CaseIterable {
    case hostControlled  // Sunucu kelimeyi görür, Doğru / Bilemedi butonlarıyla yönetir
    case keyboardRace    // Oyuncular durdurup klavyeyle yazar, sistem otomatik kontrol eder

    var title: String {
        switch self {
        case .hostControlled: return "Sunuculu Mod (Sesli)"
        case .keyboardRace: return "Klavyeli Yarış"
        }
    }

    var description: String {
        switch self {
        case .hostControlled:
            return "Oda kurucusu kelimeyi görür, yarışmacılar sesli cevaplar; sunucu Doğru / Bilemedi basar."
        case .keyboardRace:
            return "Söz isteyen oyuncu süreyi durdurur ve 20 saniyede klavyeyle cevabı yazar."
        }
    }
}

enum OnlineRoomStatus: String, Codable, Sendable {
    case lobby            // Oyuncular odaya katılıyor (en fazla 10 kişi)
    case playing          // Ana süre akıyor
    case answering        // 20 sn tahmin sayacı aktif
    case revealingResult  // Cevap açıldı, 1.6 sn sonra otomatik sıradakine akacak
    case finished         // 16 soru bitti veya süre tükendi
}

struct OnlinePlayer: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    var score: Int
    var isHost: Bool
    var joinedAt: Date
}

struct OnlineRoom: Codable, Identifiable, Sendable {
    static let maxPlayers = 10
    static let mainDurationSeconds = 240
    static let answerDurationSeconds = 20
    static let pointsPerLetter = 100

    let id: String                     // 6 haneli oda kodu (örn. KLM482)
    var hostId: String
    var mode: OnlineRoomMode
    var status: OnlineRoomStatus
    var words: [WordItem]              // Tüm odanın ortak çözeceği 16 kelime
    var currentIndex: Int
    var revealedIndices: [Int]         // Açılmış harflerin indeksleri
    var players: [OnlinePlayer]        // En fazla 10 kişi
    var activePlayerId: String?        // Şu an cevap veren / söz alan oyuncu
    var mainTimeStored: Int            // Son senkronizasyonda kalan ana süre
    var mainTimeSyncedAt: Date         // Ana sürenin akmaya başladığı zaman
    var answerDeadline: Date?          // 20 sn tahmin süresinin bitiş zamanı
    var lastEventMessage: String       // Ekranda belirecek anlık bildirim (örn. "Ahmet +500 Puan!")
    var lastEventIsPositive: Bool?
    var createdAt: Date
    var lockedPlayerIds: [String]? = []

        var lockedIds: Set<String> {
            Set(lockedPlayerIds ?? [])
        }
    var inviteLink: String {
        let token = Data(id.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "https://esranursurucu.github.io/kelime-oyunu-web/?invite=\(token)"
    }
    var currentWord: WordItem? {
        guard words.indices.contains(currentIndex) else { return nil }
        return words[currentIndex]
    }

    var unrevealedLetterIndices: [Int] {
        guard let word = currentWord else { return [] }
        let revealedSet = Set(revealedIndices)
        return word.letterIndices.filter { !revealedSet.contains($0) }
    }

    var currentPotentialPoints: Int {
        unrevealedLetterIndices.count * Self.pointsPerLetter
    }

    var activePlayer: OnlinePlayer? {
        guard let activePlayerId else { return nil }
        return players.first(where: { $0.id == activePlayerId })
    }

    /// Sunuculu modda puan yarışına katılan yarışmacılar (sunucu hariç), klavyeli modda herkes
    var contestants: [OnlinePlayer] {
        switch mode {
        case .hostControlled:
            return players.filter { !$0.isHost }
        case .keyboardRace:
            return players
        }
    }

    /// Puanı yüksekten düşüğe sıralı liderlik tablosu
    var leaderboard: [OnlinePlayer] {
        contestants.sorted { $0.score > $1.score }
    }
}

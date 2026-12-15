import Foundation
import Observation
import FirebaseFirestore

@MainActor
@Observable
final class OnlineRoomService {
    private let db = Firestore.firestore()
    private let playerIdKey = "kelime_oyunu_local_player_id_v1"
    private let playerNameKey = "kelime_oyunu_local_player_name_v1"

    private(set) var room: OnlineRoom?
    private(set) var isLoading = false
    private(set) var isBuzzing = false
    var errorMessage: String?
    var wrongGuessNotice: String?

    private(set) var displayMainTime: Int = OnlineRoom.mainDurationSeconds
    private(set) var displayAnswerTime: Int = OnlineRoom.answerDurationSeconds

    var savedPlayerName: String {
        didSet {
            UserDefaults.standard.set(savedPlayerName, forKey: playerNameKey)
        }
    }

    let currentPlayerId: String

    private var listener: ListenerRegistration?
    private var localTickTask: Task<Void, Never>?
    private var autoAdvanceTask: Task<Void, Never>?
    private var autoAdvanceKey: String?
    private var isHandlingTimeout = false

    init() {
        if let existingId = UserDefaults.standard.string(forKey: playerIdKey) {
            self.currentPlayerId = existingId
        } else {
            let newId = UUID().uuidString
            UserDefaults.standard.set(newId, forKey: playerIdKey)
            self.currentPlayerId = newId
        }
        self.savedPlayerName = UserDefaults.standard.string(forKey: playerNameKey) ?? ""
    }

    var isCurrentUserHost: Bool {
        room?.hostId == currentPlayerId
    }

    var isCurrentUserAnswering: Bool {
        room?.activePlayerId == currentPlayerId
    }

    var isCurrentUserLocked: Bool {
        room?.lockedIds.contains(currentPlayerId) ?? false
    }

    func createRoom(playerName: String, mode: OnlineRoomMode) async {
        let cleanName = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            errorMessage = "Lütfen önce bir oyuncu adı gir."
            return
        }

        let words = WordBankService.shared.generateMatchWords()
        guard !words.isEmpty else {
            errorMessage = "Kelime havuzu yüklenemedi."
            return
        }

        savedPlayerName = cleanName
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let code = generateRoomCode()
        let hostPlayer = OnlinePlayer(
            id: currentPlayerId,
            name: cleanName,
            score: 0,
            isHost: true,
            joinedAt: Date()
        )

        var newRoom = OnlineRoom(
            id: code,
            hostId: currentPlayerId,
            mode: mode,
            status: .lobby,
            words: words,
            currentIndex: 0,
            revealedIndices: [],
            players: [hostPlayer],
            activePlayerId: nil,
            mainTimeStored: OnlineRoom.mainDurationSeconds,
            mainTimeSyncedAt: Date(),
            answerDeadline: nil,
            lastEventMessage: "",
            lastEventIsPositive: nil,
            createdAt: Date()
        )
        newRoom.lockedPlayerIds = []

        do {
            let encoded = try Firestore.Encoder().encode(newRoom)
            try await db.collection("rooms").document(code).setData(encoded)
            self.room = newRoom
            startListening(roomCode: code)
        } catch {
            errorMessage = "Oda kurulamadı: \(error.localizedDescription)"
        }
    }

    func joinRoom(code rawCode: String, playerName: String) async {
        let cleanName = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        guard !cleanName.isEmpty else {
            errorMessage = "Lütfen önce bir oyuncu adı gir."
            return
        }
        guard code.count >= 4 else {
            errorMessage = "Geçerli bir oda kodu gir."
            return
        }

        savedPlayerName = cleanName
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let ref = db.collection("rooms").document(code)

        do {
            let doc = try await ref.getDocument()
            guard doc.exists, var fetchedRoom = try? doc.data(as: OnlineRoom.self) else {
                errorMessage = "Bu kodla eşleşen bir oda bulunamadı."
                return
            }

            if let existingIndex = fetchedRoom.players.firstIndex(where: { $0.id == currentPlayerId }) {
                fetchedRoom.players[existingIndex].name = cleanName
            } else {
                guard fetchedRoom.players.count < OnlineRoom.maxPlayers else {
                    errorMessage = "Bu oda dolu (en fazla \(OnlineRoom.maxPlayers) kişi katılabilir)."
                    return
                }
                guard fetchedRoom.status != .finished else {
                    errorMessage = "Bu odadaki oyun zaten sona ermiş."
                    return
                }

                let newPlayer = OnlinePlayer(
                    id: currentPlayerId,
                    name: cleanName,
                    score: 0,
                    isHost: false,
                    joinedAt: Date()
                )
                fetchedRoom.players.append(newPlayer)
            }

            let encodedPlayers = try encodePlayers(fetchedRoom.players)
            try await ref.updateData(["players": encodedPlayers])
            self.room = fetchedRoom
            startListening(roomCode: code)
        } catch {
            errorMessage = "Odaya katılınamadı: \(error.localizedDescription)"
        }
    }

    func startGame() async {
        guard var current = room, isCurrentUserHost else { return }

        let now = Date()
        current.status = .playing
        current.currentIndex = 0
        current.revealedIndices = []
        current.lockedPlayerIds = []
        current.activePlayerId = nil
        current.mainTimeStored = OnlineRoom.mainDurationSeconds
        current.mainTimeSyncedAt = now
        current.answerDeadline = nil
        current.lastEventMessage = ""
        current.lastEventIsPositive = nil

        for idx in current.players.indices {
            current.players[idx].score = 0
        }

        guard let encodedPlayers = try? encodePlayers(current.players) else { return }
        await patchRoom(current, fields: [
            "status": OnlineRoomStatus.playing.rawValue,
            "currentIndex": 0,
            "revealedIndices": [Int](),
            "lockedPlayerIds": [String](),
            "activePlayerId": NSNull(),
            "mainTimeStored": OnlineRoom.mainDurationSeconds,
            "mainTimeSyncedAt": Timestamp(date: now),
            "answerDeadline": NSNull(),
            "lastEventMessage": "",
            "lastEventIsPositive": NSNull(),
            "players": encodedPlayers
        ])
    }

    func revealRandomLetter() async {
        guard var current = room,
              isCurrentUserHost,
              current.status == .playing else { return }
        guard let randomIndex = current.unrevealedLetterIndices.randomElement() else { return }

        current.revealedIndices.append(randomIndex)
        current.lastEventMessage = ""
        current.lastEventIsPositive = nil

        var fields: [String: Any] = [
            "revealedIndices": current.revealedIndices,
            "lastEventMessage": "",
            "lastEventIsPositive": NSNull()
        ]

        if current.unrevealedLetterIndices.isEmpty {
            let remaining = calculateCurrentMainTime(for: current)
            current.mainTimeStored = remaining
            current.status = .revealingResult
            current.lastEventMessage = "Tüm harfler açıldı (0 Puan)"
            current.lastEventIsPositive = nil

            fields["mainTimeStored"] = remaining
            fields["status"] = OnlineRoomStatus.revealingResult.rawValue
            fields["lastEventMessage"] = current.lastEventMessage
            fields["lastEventIsPositive"] = NSNull()
        }

        await patchRoom(current, fields: fields)
    }

    func hostRevealAndAdvance() async {
        guard var current = room,
              isCurrentUserHost,
              current.status == .playing,
              let word = current.currentWord else { return }

        current.mainTimeStored = calculateCurrentMainTime(for: current)
        current.revealedIndices = word.letterIndices
        current.activePlayerId = nil
        current.answerDeadline = nil
        current.status = .revealingResult
        current.lastEventMessage = "Cevap: \(TurkishText.uppercase(word.word))"
        current.lastEventIsPositive = nil

        await patchRoom(current, fields: [
            "mainTimeStored": current.mainTimeStored,
            "revealedIndices": word.letterIndices,
            "activePlayerId": NSNull(),
            "answerDeadline": NSNull(),
            "status": OnlineRoomStatus.revealingResult.rawValue,
            "lastEventMessage": current.lastEventMessage,
            "lastEventIsPositive": NSNull()
        ])
    }

    func pressAnswerButton(forPlayerId targetId: String? = nil) async {
        let responderId = targetId ?? currentPlayerId
        guard let current = room,
              current.status == .playing,
              current.activePlayerId == nil,
              !current.lockedIds.contains(responderId),
              !isBuzzing else { return }

        isBuzzing = true
        defer { isBuzzing = false }

        let remaining = calculateCurrentMainTime(for: current)
        let deadline = Date().addingTimeInterval(TimeInterval(OnlineRoom.answerDurationSeconds))
        let ref = db.collection("rooms").document(current.id)
        wrongGuessNotice = nil

        do {
            _ = try await db.runTransaction { transaction, errorPointer in
                let snapshot: DocumentSnapshot
                do {
                    snapshot = try transaction.getDocument(ref)
                } catch let err as NSError {
                    errorPointer?.pointee = err
                    return nil
                }

                let data = snapshot.data() ?? [:]
                let status = data["status"] as? String ?? ""
                let existingActive = data["activePlayerId"] as? String
                let locked = data["lockedPlayerIds"] as? [String] ?? []

                guard status == OnlineRoomStatus.playing.rawValue,
                      existingActive == nil || existingActive?.isEmpty == true,
                      !locked.contains(responderId) else {
                    return false
                }

                transaction.updateData([
                    "mainTimeStored": remaining,
                    "status": OnlineRoomStatus.answering.rawValue,
                    "activePlayerId": responderId,
                    "answerDeadline": Timestamp(date: deadline),
                    "lastEventMessage": ""
                ], forDocument: ref)
                return true
            }
        } catch {
            errorMessage = "Buton kilidi alınamadı: \(error.localizedDescription)"
        }
    }

    func submitKeyboardAnswer(_ guess: String) async {
        guard let current = room,
              current.status == .answering,
              current.activePlayerId == currentPlayerId,
              let word = current.currentWord else { return }

        let normalizedGuess = TurkishText.normalizeForComparison(guess)
        let normalizedTarget = TurkishText.normalizeForComparison(word.word)

        if normalizedGuess == normalizedTarget {
            wrongGuessNotice = nil
            await resolveCorrectAnswer(awardToPlayerId: currentPlayerId)
        } else {
            wrongGuessNotice = "Yanlış tahmin, 20 sn bitmeden tekrar dene!"
        }
    }

    func hostMarkCorrect(playerId: String? = nil) async {
        guard let current = room, isCurrentUserHost else { return }
        guard current.status == .playing || current.status == .answering else { return }

        let winnerId = playerId ?? current.activePlayerId ?? currentPlayerId
        await resolveCorrectAnswer(awardToPlayerId: winnerId)
    }

    func adjustPlayerScore(playerId: String, delta: Int) async {
        guard var current = room,
              isCurrentUserHost,
              let idx = current.players.firstIndex(where: { $0.id == playerId }) else { return }

        current.players[idx].score += delta
        guard let encodedPlayers = try? encodePlayers(current.players) else { return }

        await patchRoom(current, fields: [
            "players": encodedPlayers
        ])
    }

    func markAnswerFailed() async {
        guard var current = room,
              current.status == .answering,
              let word = current.currentWord else { return }

        guard isCurrentUserHost || current.activePlayerId == currentPlayerId else { return }

        let penalty = word.letterCount * OnlineRoom.pointsPerLetter
        var playerName = "Yarışmacı"
        var updatedLocked = current.lockedPlayerIds ?? []

        if let activeId = current.activePlayerId {
            if !updatedLocked.contains(activeId) {
                updatedLocked.append(activeId)
            }
            if let idx = current.players.firstIndex(where: { $0.id == activeId }) {
                current.players[idx].score -= penalty
                playerName = current.players[idx].name
            }
        }

        current.lockedPlayerIds = updatedLocked
        current.activePlayerId = nil
        current.answerDeadline = nil

        guard let encodedPlayers = try? encodePlayers(current.players) else { return }

        if Set(updatedLocked).count >= current.players.count {
            current.revealedIndices = word.letterIndices
            current.status = .revealingResult
            current.lastEventMessage = "Kimse bilemedi • \(TurkishText.uppercase(word.word))"
            current.lastEventIsPositive = false

            await patchRoom(current, fields: [
                "players": encodedPlayers,
                "lockedPlayerIds": updatedLocked,
                "revealedIndices": word.letterIndices,
                "activePlayerId": NSNull(),
                "answerDeadline": NSNull(),
                "status": OnlineRoomStatus.revealingResult.rawValue,
                "lastEventMessage": current.lastEventMessage,
                "lastEventIsPositive": false
            ])
        } else {
            let now = Date()
            current.mainTimeSyncedAt = now
            current.status = .playing
            current.lastEventMessage = "\(playerName) bilemedi (-\(penalty) Puan)"
            current.lastEventIsPositive = false

            await patchRoom(current, fields: [
                "players": encodedPlayers,
                "lockedPlayerIds": updatedLocked,
                "activePlayerId": NSNull(),
                "answerDeadline": NSNull(),
                "mainTimeSyncedAt": Timestamp(date: now),
                "status": OnlineRoomStatus.playing.rawValue,
                "lastEventMessage": current.lastEventMessage,
                "lastEventIsPositive": false
            ])
        }
    }

    func skipToNextWordNow() async {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        await advanceToNextWord()
    }

    func restartWithNewWords() async {
        guard var current = room, isCurrentUserHost else { return }
        let freshWords = WordBankService.shared.generateMatchWords()
        guard !freshWords.isEmpty else { return }

        let now = Date()
        current.words = freshWords
        current.status = .playing
        current.currentIndex = 0
        current.revealedIndices = []
        current.lockedPlayerIds = []
        current.activePlayerId = nil
        current.mainTimeStored = OnlineRoom.mainDurationSeconds
        current.mainTimeSyncedAt = now
        current.answerDeadline = nil
        current.lastEventMessage = ""
        current.lastEventIsPositive = nil

        for idx in current.players.indices {
            current.players[idx].score = 0
        }

        self.room = current
        self.refreshLocalTimers()

        do {
            let encoded = try Firestore.Encoder().encode(current)
            try await db.collection("rooms").document(current.id).setData(encoded)
        } catch {
            errorMessage = "Yeni oyun başlatılamadı: \(error.localizedDescription)"
        }
    }

    func leaveRoom() async {
        let leavingRoom = room
        stopListening()
        room = nil
        errorMessage = nil
        wrongGuessNotice = nil

        guard var current = leavingRoom else { return }
        current.players.removeAll { $0.id == currentPlayerId }

        let ref = db.collection("rooms").document(current.id)
        if current.players.isEmpty {
            try? await ref.delete()
        } else {
            var fields: [String: Any] = [:]
            if current.hostId == currentPlayerId, !current.players.isEmpty {
                current.players[0].isHost = true
                current.hostId = current.players[0].id
                fields["hostId"] = current.hostId
            }
            if let encodedPlayers = try? encodePlayers(current.players) {
                fields["players"] = encodedPlayers
                try? await ref.updateData(fields)
            }
        }
    }

    private func resolveCorrectAnswer(awardToPlayerId: String?) async {
        guard var current = room, let word = current.currentWord else { return }

        let earned = current.currentPotentialPoints
        var winnerName = "Doğru!"

        if let winnerId = awardToPlayerId,
           let idx = current.players.firstIndex(where: { $0.id == winnerId }) {
            current.players[idx].score += earned
            winnerName = current.players[idx].name
        }

        if current.status == .playing {
            current.mainTimeStored = calculateCurrentMainTime(for: current)
        }

        current.revealedIndices = word.letterIndices
        current.answerDeadline = nil
        current.status = .revealingResult
        current.lastEventMessage = "\(winnerName) +\(earned) Puan!"
        current.lastEventIsPositive = true

        guard let encodedPlayers = try? encodePlayers(current.players) else { return }
        await patchRoom(current, fields: [
            "players": encodedPlayers,
            "mainTimeStored": current.mainTimeStored,
            "revealedIndices": word.letterIndices,
            "answerDeadline": NSNull(),
            "status": OnlineRoomStatus.revealingResult.rawValue,
            "lastEventMessage": current.lastEventMessage,
            "lastEventIsPositive": true
        ])
    }

    private func advanceToNextWord() async {
        guard var current = room, isCurrentUserHost, current.status == .revealingResult else { return }

        if current.currentIndex + 1 < current.words.count && current.mainTimeStored > 0 {
            let now = Date()
            current.currentIndex += 1
            current.revealedIndices = []
            current.lockedPlayerIds = []
            current.activePlayerId = nil
            current.mainTimeSyncedAt = now
            current.answerDeadline = nil
            current.lastEventMessage = ""
            current.lastEventIsPositive = nil
            current.status = .playing

            await patchRoom(current, fields: [
                "currentIndex": current.currentIndex,
                "revealedIndices": [Int](),
                "lockedPlayerIds": [String](),
                "activePlayerId": NSNull(),
                "mainTimeSyncedAt": Timestamp(date: now),
                "answerDeadline": NSNull(),
                "lastEventMessage": "",
                "lastEventIsPositive": NSNull(),
                "status": OnlineRoomStatus.playing.rawValue
            ])
        } else {
            current.status = .finished
            current.answerDeadline = nil
            await patchRoom(current, fields: [
                "status": OnlineRoomStatus.finished.rawValue,
                "answerDeadline": NSNull()
            ])
        }
    }

    private func patchRoom(_ updated: OnlineRoom, fields: [String: Any]) async {
        self.room = updated
        self.refreshLocalTimers()
        self.handleHostAutoAdvanceIfNeeded(updated)

        do {
            try await db.collection("rooms").document(updated.id).updateData(fields)
        } catch {
            errorMessage = "Oda güncellenemedi: \(error.localizedDescription)"
        }
    }

    private func encodePlayers(_ players: [OnlinePlayer]) throws -> [[String: Any]] {
        let encoder = Firestore.Encoder()
        return try players.map { try encoder.encode($0) }
    }

    private func startListening(roomCode: String) {
        stopListening()

        listener = db.collection("rooms").document(roomCode).addSnapshotListener { [weak self] snapshot, error in
            let decodedRoom = try? snapshot?.data(as: OnlineRoom.self)
            let errText = error?.localizedDescription

            Task { @MainActor [weak self] in
                guard let self else { return }
                if let errText {
                    self.errorMessage = errText
                    return
                }
                guard let decodedRoom else {
                    self.room = nil
                    self.stopListening()
                    return
                }

                let previousStatus = self.room?.status
                let previousIndex = self.room?.currentIndex
                self.room = decodedRoom

                if previousStatus != decodedRoom.status || previousIndex != decodedRoom.currentIndex {
                    self.isHandlingTimeout = false
                    self.wrongGuessNotice = nil
                }

                self.refreshLocalTimers()
                self.handleHostAutoAdvanceIfNeeded(decodedRoom)
            }
        }

        startLocalTickLoop()
    }

    private func handleHostAutoAdvanceIfNeeded(_ current: OnlineRoom) {
        guard isCurrentUserHost else { return }

        if current.status == .revealingResult {
            let key = "\(current.id)_\(current.currentIndex)"
            guard autoAdvanceKey != key else { return }
            autoAdvanceKey = key

            autoAdvanceTask?.cancel()
            autoAdvanceTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }
                await self.advanceToNextWord()
            }
        } else {
            autoAdvanceKey = nil
            autoAdvanceTask?.cancel()
            autoAdvanceTask = nil
        }
    }

    private func startLocalTickLoop() {
        localTickTask?.cancel()
        localTickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self else { break }
                self.refreshLocalTimers()
            }
        }
    }

    private func refreshLocalTimers() {
        guard let current = room else { return }

        switch current.status {
        case .lobby:
            displayMainTime = OnlineRoom.mainDurationSeconds
            displayAnswerTime = OnlineRoom.answerDurationSeconds

        case .playing:
            let remaining = calculateCurrentMainTime(for: current)
            displayMainTime = remaining
            if remaining == 0 && isCurrentUserHost && !isHandlingTimeout {
                isHandlingTimeout = true
                Task { await finishRoomByTimeout() }
            }

        case .answering:
            displayMainTime = current.mainTimeStored
            if let deadline = current.answerDeadline {
                let left = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
                displayAnswerTime = left
                if left == 0 && isCurrentUserHost && !isHandlingTimeout {
                    isHandlingTimeout = true
                    Task { await markAnswerFailed() }
                }
            }

        case .revealingResult, .finished:
            displayMainTime = current.mainTimeStored
        }
    }

    private func finishRoomByTimeout() async {
        guard var current = room, isCurrentUserHost else { return }
        current.mainTimeStored = 0
        current.status = .finished
        current.answerDeadline = nil

        await patchRoom(current, fields: [
            "mainTimeStored": 0,
            "status": OnlineRoomStatus.finished.rawValue,
            "answerDeadline": NSNull()
        ])
    }

    private func calculateCurrentMainTime(for current: OnlineRoom) -> Int {
        guard current.status == .playing else { return current.mainTimeStored }
        let elapsed = max(0, Int(Date().timeIntervalSince(current.mainTimeSyncedAt)))
        return max(0, current.mainTimeStored - elapsed)
    }

    private func stopListening() {
        listener?.remove()
        listener = nil
        localTickTask?.cancel()
        localTickTask = nil
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        autoAdvanceKey = nil
        isHandlingTimeout = false
    }

    private func generateRoomCode() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).compactMap { _ in chars.randomElement() })
    }
}

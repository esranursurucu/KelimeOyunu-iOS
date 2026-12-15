import Foundation
import Observation

enum GameControlMode: Equatable {
    case soloKeyboard     // Tek kişilik klavyeli mod
    case twoPlayerLocal   // Aynı cihazda 2 kişilik: isimler, iki buton, klavye ile cevap, ayrı puanlar
    case hostControlled   // Sunucu cevabı görür, Doğru / Bilemedi butonlarıyla yönetir
}

enum TurnPhase: Equatable {
    case idle
    case playing          // Ana süre akıyor
    case answering        // 20 sn tahmin sayacı aktif
    case revealingResult  // Cevap ve puan 1.4 sn gösterilip otomatik sıradakine geçer
    case finished         // 16 kelime bitti veya süre doldu
}

enum AnswerFeedback: Equatable {
    case none
    case correct(points: Int, playerName: String?)
    case wrongTryAgain
    case failed(penalty: Int, playerName: String?)
    case allLettersOpened
}

struct LocalPlayer: Identifiable, Equatable {
    let id: Int
    var name: String
    var score: Int
}

struct RoundRecord: Identifiable {
    let id = UUID()
    let word: WordItem
    let revealedCount: Int
    let scoreDelta: Int
    let isCorrect: Bool
    let playerName: String?
}

@MainActor
@Observable
final class GameEngine {
    // MARK: - Kurallar
    let mainDurationSeconds: Int = 240
    let answerDurationSeconds: Int = 20
    let pointsPerLetter: Int = 100
    var penalizeFullWord: Bool = true

    // MARK: - Oyun Durumu
    private(set) var controlMode: GameControlMode = .soloKeyboard
    private(set) var words: [WordItem] = []
    private(set) var currentIndex: Int = 0
    private(set) var revealedIndices: Set<Int> = []
    private(set) var score: Int = 0
    private(set) var localPlayers: [LocalPlayer] = []
    private(set) var activeLocalPlayerIndex: Int? = nil
    private(set) var mainTimeRemaining: Int = 240
    private(set) var answerTimeRemaining: Int = 20
    private(set) var phase: TurnPhase = .idle
    private(set) var feedback: AnswerFeedback = .none
    private(set) var history: [RoundRecord] = []

    var userInput: String = ""

    private var timerTask: Task<Void, Never>?
    private var autoAdvanceTask: Task<Void, Never>?

    // MARK: - Hesaplanan Özellikler
    var currentWord: WordItem? {
        guard words.indices.contains(currentIndex) else { return nil }
        return words[currentIndex]
    }

    var activeLocalPlayer: LocalPlayer? {
        guard let idx = activeLocalPlayerIndex, localPlayers.indices.contains(idx) else { return nil }
        return localPlayers[idx]
    }

    var unrevealedLetterIndices: [Int] {
        guard let word = currentWord else { return [] }
        return word.letterIndices.filter { !revealedIndices.contains($0) }
    }

    var currentPotentialPoints: Int {
        unrevealedLetterIndices.count * pointsPerLetter
    }

    var questionNumberText: String {
        "\(min(currentIndex + 1, words.count)) / \(words.count)"
    }

    // MARK: - Oyun Akışı
    func startNewGame(
        mode: GameControlMode = .soloKeyboard,
        playerNames: [String] = [],
        customWords: [WordItem]? = nil
    ) {
        stopAllTasks()
        let selected = customWords ?? WordBankService.shared.generateMatchWords()
        guard !selected.isEmpty else { return }

        controlMode = mode
        words = selected
        currentIndex = 0
        revealedIndices = []
        score = 0
        activeLocalPlayerIndex = nil
        mainTimeRemaining = mainDurationSeconds
        answerTimeRemaining = answerDurationSeconds
        userInput = ""
        feedback = .none
        history = []

        if mode == .twoPlayerLocal {
            let p1 = playerNames.indices.contains(0)
                ? playerNames[0].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let p2 = playerNames.indices.contains(1)
                ? playerNames[1].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            localPlayers = [
                LocalPlayer(id: 0, name: p1.isEmpty ? "1. Oyuncu" : p1, score: 0),
                LocalPlayer(id: 1, name: p2.isEmpty ? "2. Oyuncu" : p2, score: 0)
            ]
        } else {
            localPlayers = []
        }

        phase = .playing
        startTimerLoop()
    }

    /// Aynı mod ve (2 kişilikse) aynı oyuncu isimleriyle yeni 16 kelimelik oyun başlatır
    func restartCurrentMode() {
        let names = localPlayers.map(\.name)
        startNewGame(mode: controlMode, playerNames: names)
    }

    func revealRandomLetter() {
        guard phase == .playing, let word = currentWord else { return }
        guard let randomIndex = unrevealedLetterIndices.randomElement() else { return }

        revealedIndices.insert(randomIndex)

        if unrevealedLetterIndices.isEmpty {
            recordRound(word: word, delta: 0, isCorrect: false, playerName: nil)
            feedback = .allLettersOpened
            phase = .revealingResult
            scheduleAutoAdvance()
        }
    }

    /// 2 kişilik modda hangi oyuncu butonuna bastıysa (0 veya 1) onun adına 20 sn başlatılır
    func pressAnswerButton(forPlayerIndex playerIndex: Int? = nil) {
        guard phase == .playing else { return }
        if controlMode == .twoPlayerLocal {
            activeLocalPlayerIndex = playerIndex ?? 0
        } else {
            activeLocalPlayerIndex = nil
        }
        answerTimeRemaining = answerDurationSeconds
        userInput = ""
        feedback = .none
        phase = .answering
    }

    // Klavyeli tek kişilik ve 2 kişilik mod: yazılan cevabı kontrol et
    func submitAnswer() {
        guard phase == .answering, let word = currentWord else { return }

        let normalizedGuess = TurkishText.normalizeForComparison(userInput)
        let normalizedTarget = TurkishText.normalizeForComparison(word.word)

        if normalizedGuess == normalizedTarget {
            applyAnswerSuccess()
        } else {
            userInput = ""
            feedback = .wrongTryAgain
        }
    }

    // Sunucu modu: yarışmacı sesli olarak doğru bildi
    func hostMarkCorrect() {
        guard phase == .playing || phase == .answering else { return }
        applyAnswerSuccess()
    }

    // Pas geçme veya sunucu bilemedi onayı
    func giveUpAnswering() {
        guard phase == .answering else { return }
        applyAnswerFailure()
    }

    func nextWord() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        guard phase == .revealingResult else { return }

        if currentIndex + 1 < words.count && mainTimeRemaining > 0 {
            currentIndex += 1
            revealedIndices = []
            activeLocalPlayerIndex = nil
            userInput = ""
            feedback = .none
            phase = .playing
        } else {
            finishGame()
        }
    }

    func finishGame() {
        stopAllTasks()
        phase = .finished
    }

    func returnToMenu() {
        stopAllTasks()
        phase = .idle
        words = []
        currentIndex = 0
        revealedIndices = []
        score = 0
        localPlayers = []
        activeLocalPlayerIndex = nil
        mainTimeRemaining = mainDurationSeconds
        answerTimeRemaining = answerDurationSeconds
        userInput = ""
        feedback = .none
        history = []
    }

    // MARK: - İç Yardımcılar
    private func applyAnswerSuccess() {
        guard let word = currentWord else { return }
        let earned = currentPotentialPoints
        var scorerName: String? = nil

        if controlMode == .twoPlayerLocal,
           let idx = activeLocalPlayerIndex,
           localPlayers.indices.contains(idx) {
            localPlayers[idx].score += earned
            scorerName = localPlayers[idx].name
        } else {
            score += earned
        }

        revealAllCurrentLetters()
        recordRound(word: word, delta: earned, isCorrect: true, playerName: scorerName)
        feedback = .correct(points: earned, playerName: scorerName)
        phase = .revealingResult
        scheduleAutoAdvance()
    }

    private func applyAnswerFailure() {
        guard let word = currentWord else { return }
        let penalty = penalizeFullWord
            ? (word.letterCount * pointsPerLetter)
            : currentPotentialPoints
        var failedPlayerName: String? = nil

        if controlMode == .twoPlayerLocal,
           let idx = activeLocalPlayerIndex,
           localPlayers.indices.contains(idx) {
            localPlayers[idx].score -= penalty
            failedPlayerName = localPlayers[idx].name
        } else {
            score -= penalty
        }

        revealAllCurrentLetters()
        recordRound(word: word, delta: -penalty, isCorrect: false, playerName: failedPlayerName)
        feedback = .failed(penalty: penalty, playerName: failedPlayerName)
        phase = .revealingResult
        scheduleAutoAdvance()
    }

    private func revealAllCurrentLetters() {
        guard let word = currentWord else { return }
        revealedIndices = Set(word.letterIndices)
    }

    private func recordRound(word: WordItem, delta: Int, isCorrect: Bool, playerName: String?) {
        history.append(
            RoundRecord(
                word: word,
                revealedCount: word.letterCount - unrevealedLetterIndices.count,
                scoreDelta: delta,
                isCorrect: isCorrect,
                playerName: playerName
            )
        )
    }

    private func scheduleAutoAdvance() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled, let self, self.phase == .revealingResult else { return }
            self.nextWord()
        }
    }

    // MARK: - Sayaç Döngüsü
    private func startTimerLoop() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { break }
                self.tick()
            }
        }
    }

    private func tick() {
        switch phase {
        case .playing:
            if mainTimeRemaining > 0 {
                mainTimeRemaining -= 1
            }
            if mainTimeRemaining == 0 {
                finishGame()
            }
        case .answering:
            if answerTimeRemaining > 0 {
                answerTimeRemaining -= 1
            }
            if answerTimeRemaining == 0 {
                applyAnswerFailure()
            }
        case .idle, .revealingResult, .finished:
            break
        }
    }

    private func stopAllTasks() {
        timerTask?.cancel()
        timerTask = nil
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
    }
}

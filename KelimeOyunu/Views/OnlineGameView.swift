import SwiftUI
import UIKit

struct OnlineGameView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var service = OnlineRoomService()

    let initialJoinCode: String

    @State private var playerName: String = ""
    @State private var joinCode: String
    @State private var selectedMode: OnlineRoomMode = .keyboardRace
    @State private var answerInput: String = ""
    @State private var selectedPlayerId: String? = nil
    @State private var showHostAnswer: Bool = false
    @State private var showScoreEditor: Bool = false
    @State private var showCopiedBadge: Bool = false
    @State private var showLeaveAlert: Bool = false
    @FocusState private var isAnswerFocused: Bool

    private let turkuaz = Color(red: 0.06, green: 0.84, blue: 0.80)
    private let mor = Color(red: 0.58, green: 0.30, blue: 0.96)
    private let pembe = Color(red: 0.95, green: 0.30, blue: 0.65)
    private let altin = Color(red: 0.98, green: 0.78, blue: 0.22)

    init(initialJoinCode: String = "") {
        self.initialJoinCode = initialJoinCode
        _joinCode = State(initialValue: initialJoinCode.uppercased())
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                backgroundLayer

                if let room = service.room {
                    switch room.status {
                    case .lobby:
                        lobbyView(room: room)
                    case .playing, .answering, .revealingResult:
                        liveGameView(room: room, screenWidth: proxy.size.width)
                    case .finished:
                        leaderboardSummaryView(room: room)
                    }
                } else {
                    entryView
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if playerName.isEmpty {
                playerName = service.savedPlayerName
            }
            if joinCode.isEmpty && !initialJoinCode.isEmpty {
                joinCode = initialJoinCode.uppercased()
            }
        }
        .onChange(of: service.room?.status) { _, newStatus in
            if service.room != nil {
                isAnswerFocused = (newStatus == .answering && service.isCurrentUserAnswering)
            }
            if newStatus != .answering {
                answerInput = ""
            }
        }
        .onChange(of: service.room?.currentIndex) { _, _ in
            showHostAnswer = false
        }
        .onChange(of: service.room?.activePlayerId) { _, newActiveId in
            if let newActiveId {
                selectedPlayerId = newActiveId
            }
        }
        .alert("Odadan Çıkılsın mı?", isPresented: $showLeaveAlert) {
            Button("Vazgeç", role: .cancel) {}
            Button("Odadan Çık", role: .destructive) {
                Task {
                    await service.leaveRoom()
                    dismiss()
                }
            }
        } message: {
            Text("Odadan ayrılırsan bu oyundaki puanın silinir.")
        }
    }

    private var backgroundLayer: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.06, blue: 0.13),
                    Color(red: 0.05, green: 0.14, blue: 0.23),
                    Color(red: 0.11, green: 0.06, blue: 0.21)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(turkuaz.opacity(0.18))
                .frame(width: 280, height: 280)
                .blur(radius: 85)
                .offset(x: -115, y: -240)
            Circle()
                .fill(pembe.opacity(0.16))
                .frame(width: 260, height: 260)
                .blur(radius: 85)
                .offset(x: 125, y: 260)
        }
        .ignoresSafeArea()
    }

    private var entryView: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                            Text("Ana Menü")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.white.opacity(0.1))
                        .clipShape(Capsule())
                    }
                    Spacer()
                }

                VStack(spacing: 6) {
                    Text("ONLİNE ODA")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .tracking(2)
                    Text("10 kişiye kadar canlı yarış • Tüm cihazlarla uyumlu")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("OYUNCU ADIN")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(turkuaz)

                    TextField("Örn: Esra", text: $playerName)
                        .textFieldStyle(.plain)
                        .font(.headline)
                        .padding(14)
                        .background(.white.opacity(0.1))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.2), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .autocorrectionDisabled()
                }
                .padding(16)
                .background(.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.12), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 22))

                if let err = service.errorMessage {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.orange.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("KOD İLE ODAYA KATIL")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(pembe)

                    HStack(spacing: 10) {
                        TextField("Oda Kodu", text: $joinCode)
                            .textFieldStyle(.plain)
                            .font(.headline.monospaced())
                            .padding(14)
                            .background(.white.opacity(0.1))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(joinCode.isEmpty ? .white.opacity(0.2) : pembe.opacity(0.8), lineWidth: 1.2)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()

                        Button {
                            Task {
                                await service.joinRoom(code: joinCode, playerName: playerName)
                            }
                        } label: {
                            Text("Katıl")
                                .font(.headline)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 14)
                                .background(LinearGradient(colors: [mor, pembe], startPoint: .leading, endPoint: .trailing))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(service.isLoading)
                    }
                }
                .padding(16)
                .background(.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.12), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 22))

                VStack(alignment: .leading, spacing: 12) {
                    Text("YENİ ODA KUR")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(turkuaz)

                    Text("Oda kurduğunda davet linki otomatik oluşur. Arkadaşların linke tıklayıp kod görmeden direkt adını yazarak katılır.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))

                    Button {
                        Task {
                            await service.createRoom(playerName: playerName, mode: selectedMode)
                        }
                    } label: {
                        HStack {
                            if service.isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "plus.circle.fill")
                                Text("Oda Kur ve Davet Linki Oluştur")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(LinearGradient(colors: [turkuaz, mor], startPoint: .leading, endPoint: .trailing))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(service.isLoading)
                }
                .padding(16)
                .background(.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(turkuaz.opacity(0.3), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 22))
            }
            .padding(18)
        }
    }

    private func lobbyView(room: OnlineRoom) -> some View {
        VStack(spacing: 18) {
            HStack {
                Button {
                    showLeaveAlert = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Text("Çık")
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.white.opacity(0.1))
                    .clipShape(Capsule())
                }
                Spacer()
                Text("CANLI LOBİ")
                    .font(.caption.weight(.black))
                    .tracking(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(mor.opacity(0.35))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if service.isCurrentUserHost {
                VStack(spacing: 12) {
                    Text("GİRİŞ KODU (SADECE SEN GÖRÜRSÜN)")
                        .font(.system(size: 10, weight: .black))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.62))

                    Text(room.id)
                        .font(.system(size: 36, weight: .black, design: .monospaced))
                        .tracking(5)
                        .foregroundStyle(turkuaz)

                    HStack(spacing: 10) {
                        ShareLink(item: URL(string: room.inviteLink)!) {
                            Label("Davet Linkini Paylaş", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(LinearGradient(colors: [turkuaz, mor], startPoint: .leading, endPoint: .trailing))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }

                        Button {
                            UIPasteboard.general.string = room.inviteLink
                            showCopiedBadge = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                showCopiedBadge = false
                            }
                        } label: {
                            Image(systemName: showCopiedBadge ? "checkmark" : "doc.on.doc")
                                .font(.headline)
                                .frame(width: 48, height: 46)
                                .background(.white.opacity(0.14))
                                .foregroundStyle(showCopiedBadge ? turkuaz : .white)
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                    }
                }
                .padding(18)
                .background(.white.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(turkuaz.opacity(0.35), lineWidth: 1.2))
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 16)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.largeTitle)
                        .foregroundStyle(turkuaz)
                    Text("Odaya Katıldın")
                        .font(.title3.weight(.black))
                    Text("Oda kurucusu yarışmayı başlattığında sahne otomatik açılacak.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(.white.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.14), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 16)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("ODADAKİ OYUNCULAR")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Text("\(room.players.count) / \(OnlineRoom.maxPlayers)")
                        .font(.caption.weight(.black).monospacedDigit())
                        .foregroundStyle(turkuaz)
                }
                .padding(.horizontal, 4)

                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(room.players) { player in
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(player.isHost ? mor : turkuaz.opacity(0.75))
                                    .frame(width: 36, height: 36)
                                    .overlay(
                                        Text(String(player.name.prefix(1)).uppercased())
                                            .font(.headline)
                                            .foregroundStyle(.white)
                                    )

                                Text(player.name)
                                    .font(.headline)
                                    .foregroundStyle(.white)

                                if player.id == service.currentPlayerId {
                                    Text("(Sen)")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.6))
                                }

                                Spacer()

                                if player.isHost {
                                    Text("KURUCU")
                                        .font(.caption2.weight(.black))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(altin.opacity(0.2))
                                        .foregroundStyle(altin)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(12)
                            .background(.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)

            Spacer()

            if service.isCurrentUserHost {
                Button {
                    Task { await service.startGame() }
                } label: {
                    Label("Yarışmayı Başlat", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 17)
                        .background(LinearGradient(colors: [turkuaz, mor], startPoint: .leading, endPoint: .trailing))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(turkuaz)
                    Text("Oda kurucusu bekleniyor...")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.bottom, 24)
            }
        }
    }

    private func liveGameView(room: OnlineRoom, screenWidth: CGFloat) -> some View {
        let activeTargetId = selectedPlayerId ?? room.activePlayerId ?? service.currentPlayerId

        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    showLeaveAlert = true
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.1))
                        .clipShape(Circle())
                }

                Spacer()

                pillBadge(icon: "number", text: "\(min(room.currentIndex + 1, room.words.count))/\(room.words.count)", tint: .white)
                pillBadge(
                    icon: "clock.fill",
                    text: formattedTime(service.displayMainTime),
                    tint: service.displayMainTime <= 30 ? pembe : .white
                )
                pillBadge(icon: "sparkles", text: "+\(room.currentPotentialPoints)", tint: turkuaz)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)

            liveScoreStrip(room: room, selectedId: activeTargetId)

            if service.isCurrentUserHost && showScoreEditor,
               let target = room.players.first(where: { $0.id == activeTargetId }) {
                quickScoreBar(player: target, potential: room.currentPotentialPoints, canMarkCorrect: room.status == .playing || room.status == .answering)
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }

            if let word = room.currentWord {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text(word.category.uppercased())
                            .font(.caption2.weight(.heavy))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(mor.opacity(0.35))
                            .clipShape(Capsule())

                        Spacer()

                        Text("\(word.letterCount) HARF")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.65))

                        if service.isCurrentUserHost {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    showHostAnswer.toggle()
                                }
                            } label: {
                                Image(systemName: showHostAnswer ? "eye.slash.fill" : "eye.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(showHostAnswer ? altin : .white.opacity(0.8))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(showHostAnswer ? altin.opacity(0.22) : .white.opacity(0.1))
                                    .clipShape(Capsule())
                            }
                        }
                    }

                    Text(word.clue)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 46)

                    if service.isCurrentUserHost && showHostAnswer {
                        HStack(spacing: 6) {
                            Image(systemName: "key.fill")
                                .font(.caption2)
                            Text("CEVAP: \(TurkishText.uppercase(word.word))")
                                .font(.caption.weight(.black))
                                .tracking(1.2)
                        }
                        .foregroundStyle(altin)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(altin.opacity(0.16))
                        .overlay(Capsule().stroke(altin.opacity(0.45), lineWidth: 1))
                        .clipShape(Capsule())
                    }
                }
                .padding(14)
                .background(.white.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.14), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 16)

                Spacer(minLength: 4)

                onlineHexagonBoard(for: word, revealed: Set(room.revealedIndices), availableWidth: screenWidth - 28)

                if (room.status == .revealingResult || room.status == .playing) && !room.lastEventMessage.isEmpty {
                    let color: Color = room.lastEventIsPositive == true ? turkuaz : (room.lastEventIsPositive == false ? pembe : altin)
                    Text(room.lastEventMessage)
                        .font(.headline.weight(.black))
                        .foregroundStyle(color)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(color.opacity(0.18))
                        .clipShape(Capsule())
                }

                Spacer(minLength: 4)
            }

            onlineControlPanel(room: room, selectedId: activeTargetId)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
    }

    private func liveScoreStrip(room: OnlineRoom, selectedId: String) -> some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(room.players) { player in
                        let isSelected = (player.id == selectedId)
                        let isLocked = room.lockedIds.contains(player.id)
                        Button {
                            selectedPlayerId = player.id
                        } label: {
                            HStack(spacing: 6) {
                                if isLocked {
                                    Image(systemName: "lock.fill")
                                        .font(.caption2)
                                        .foregroundStyle(pembe)
                                }
                                Text(player.name)
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                Text("\(player.score)")
                                    .font(.caption.weight(.black).monospacedDigit())
                                    .foregroundStyle(isLocked ? .white.opacity(0.55) : turkuaz)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(isSelected ? mor.opacity(0.45) : .white.opacity(isLocked ? 0.04 : 0.08))
                            .overlay(
                                Capsule().stroke(
                                    isSelected ? pembe : (isLocked ? pembe.opacity(0.4) : .white.opacity(0.15)),
                                    lineWidth: isSelected ? 1.6 : 1
                                )
                            )
                            .foregroundStyle(isLocked ? .white.opacity(0.6) : .white)
                            .clipShape(Capsule())
                        }
                    }
                }
            }

            if service.isCurrentUserHost {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showScoreEditor.toggle()
                    }
                } label: {
                    Label("Puan", systemImage: showScoreEditor ? "xmark" : "plus.circle.fill")
                        .font(.caption.weight(.black))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(showScoreEditor ? pembe.opacity(0.35) : turkuaz.opacity(0.25))
                        .foregroundStyle(showScoreEditor ? .white : turkuaz)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func quickScoreBar(player: OnlinePlayer, potential: Int, canMarkCorrect: Bool) -> some View {
        HStack(spacing: 8) {
            Text(player.name)
                .font(.caption.weight(.black))
                .foregroundStyle(.white)
                .lineLimit(1)

            Spacer()

            Button {
                Task { await service.adjustPlayerScore(playerId: player.id, delta: -100) }
            } label: {
                Text("-100")
                    .font(.caption.weight(.black))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(pembe.opacity(0.35))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }

            Button {
                Task { await service.adjustPlayerScore(playerId: player.id, delta: 100) }
            } label: {
                Text("+100")
                    .font(.caption.weight(.black))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(turkuaz.opacity(0.35))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }

            if canMarkCorrect && potential > 0 {
                Button {
                    Task { await service.hostMarkCorrect(playerId: player.id) }
                } label: {
                    Text("+\(potential) ✓")
                        .font(.caption.weight(.black))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(turkuaz)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.white.opacity(0.08))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(turkuaz.opacity(0.45), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func onlineHexagonBoard(for word: WordItem, revealed: Set<Int>, availableWidth: CGFloat) -> some View {
        var rows: [[(index: Int, char: Character)]] = [[]]
        for (index, char) in word.displayCharacters.enumerated() {
            if char == " " {
                if !rows.last!.isEmpty { rows.append([]) }
            } else {
                rows[rows.count - 1].append((index: index, char: char))
            }
        }
        let cleanRows = rows.filter { !$0.isEmpty }
        let maxCols = max(cleanRows.map(\.count).max() ?? 4, 4)
        let spacing: CGFloat = maxCols >= 9 ? 3 : 6
        let rawWidth = (availableWidth - spacing * CGFloat(maxCols - 1)) / CGFloat(maxCols)
        let tileWidth = min(max(rawWidth, 26), 54)
        let tileHeight = tileWidth * 1.14
        let fontSize = tileWidth * 0.46

        return VStack(spacing: 8) {
            ForEach(Array(cleanRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: spacing) {
                    ForEach(row, id: \.index) { item in
                        let isRevealed = revealed.contains(item.index)
                        ZStack {
                            HexagonShape()
                                .fill(
                                    isRevealed
                                    ? LinearGradient(colors: [turkuaz, Color(red: 0.04, green: 0.56, blue: 0.68)], startPoint: .top, endPoint: .bottom)
                                    : LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom)
                                )
                                .overlay(
                                    HexagonShape()
                                        .stroke(isRevealed ? Color.white.opacity(0.8) : Color.white.opacity(0.26), lineWidth: 1.5)
                                )
                            Text(isRevealed ? String(item.char) : "")
                                .font(.system(size: fontSize, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(width: tileWidth, height: tileHeight)
                        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: isRevealed)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func onlineControlPanel(room: OnlineRoom, selectedId: String) -> some View {
        switch room.status {
        case .playing:
            let locked = service.isCurrentUserLocked
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        Task { await service.pressAnswerButton(forPlayerId: service.currentPlayerId) }
                    } label: {
                        Label(
                            locked ? "Bu Kelimede Kilitlisin" : "Cevap Ver (20 sn)",
                            systemImage: locked ? "lock.fill" : "hand.raised.fill"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            locked
                            ? AnyShapeStyle(Color.white.opacity(0.12))
                            : AnyShapeStyle(LinearGradient(colors: [mor, pembe], startPoint: .leading, endPoint: .trailing))
                        )
                        .foregroundStyle(locked ? .white.opacity(0.55) : .white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(locked || service.isBuzzing || room.activePlayerId != nil)

                    if service.isCurrentUserHost {
                        Button {
                            Task { await service.hostMarkCorrect(playerId: selectedId) }
                        } label: {
                            Label("+\(room.currentPotentialPoints)", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)
                                .background(turkuaz)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    }
                }

                if service.isCurrentUserHost {
                    HStack(spacing: 10) {
                        Button {
                            Task { await service.revealRandomLetter() }
                        } label: {
                            Label("Harf Al (-100 Puan)", systemImage: "lightbulb.max.fill")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(.white.opacity(0.1))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }

                        Button {
                            Task { await service.hostRevealAndAdvance() }
                        } label: {
                            Label("Geç", systemImage: "forward.fill")
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .background(pembe.opacity(0.24))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }
            }

        case .answering:
            let responderId = room.activePlayerId ?? selectedId
            VStack(spacing: 10) {
                VStack(spacing: 6) {
                    HStack {
                        let speaker = room.activePlayer?.name ?? "Yarışmacı"
                        Label("\(speaker) cevaplıyor", systemImage: "keyboard.fill")
                            .font(.subheadline.weight(.bold))
                        Spacer()
                        Text("\(service.displayAnswerTime) sn")
                            .font(.title3.weight(.black).monospacedDigit())
                            .foregroundStyle(service.displayAnswerTime <= 5 ? pembe : turkuaz)
                    }

                    GeometryReader { geo in
                        let ratio = CGFloat(service.displayAnswerTime) / CGFloat(OnlineRoom.answerDurationSeconds)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.12))
                            Capsule()
                                .fill(service.displayAnswerTime <= 5 ? pembe : turkuaz)
                                .frame(width: geo.size.width * max(0, ratio))
                                .animation(.linear(duration: 0.25), value: service.displayAnswerTime)
                        }
                    }
                    .frame(height: 7)
                }

                if service.isCurrentUserAnswering {
                    if let notice = service.wrongGuessNotice {
                        Text(notice)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.orange)
                    }

                    TextField("Cevabını yaz...", text: $answerInput)
                        .textFieldStyle(.plain)
                        .font(.headline)
                        .padding(13)
                        .background(.white.opacity(0.12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(turkuaz.opacity(0.7), lineWidth: 1.5))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                        .focused($isAnswerFocused)
                        .submitLabel(.send)
                        .onSubmit {
                            let guess = answerInput
                            answerInput = ""
                            Task { await service.submitKeyboardAnswer(guess) }
                        }

                    HStack(spacing: 10) {
                        Button {
                            Task { await service.markAnswerFailed() }
                        } label: {
                            Text("Pas Geç")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(pembe.opacity(0.32))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        Button {
                            let guess = answerInput
                            answerInput = ""
                            Task { await service.submitKeyboardAnswer(guess) }
                        } label: {
                            Text("Gönder")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(turkuaz)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                } else {
                    Text("\(room.activePlayer?.name ?? "Bir oyuncu") cevap veriyor...")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.vertical, 4)
                }

                if service.isCurrentUserHost {
                    HStack(spacing: 8) {
                        Button {
                            Task { await service.adjustPlayerScore(playerId: responderId, delta: -100) }
                        } label: {
                            Text("-100")
                                .font(.caption.weight(.black))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(pembe.opacity(0.3))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        Button {
                            Task { await service.adjustPlayerScore(playerId: responderId, delta: 100) }
                        } label: {
                            Text("+100")
                                .font(.caption.weight(.black))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(turkuaz.opacity(0.28))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        Button {
                            Task { await service.hostMarkCorrect(playerId: responderId) }
                        } label: {
                            Label("Doğru (+\(room.currentPotentialPoints))", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.black))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(turkuaz)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        if !service.isCurrentUserAnswering {
                            Button {
                                Task { await service.markAnswerFailed() }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.headline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(pembe)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(.black.opacity(0.4))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.16), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 20))

        case .revealingResult:
            HStack(spacing: 12) {
                ProgressView().tint(turkuaz).scaleEffect(0.85)
                Text("Sıradaki kelimeye geçiliyor...")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))

                if service.isCurrentUserHost {
                    Button {
                        Task { await service.skipToNextWordNow() }
                    } label: {
                        Text("Hemen Geç →")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(turkuaz.opacity(0.25))
                            .foregroundStyle(turkuaz)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.vertical, 12)

        default:
            EmptyView()
        }
    }

    private func leaderboardSummaryView(room: OnlineRoom) -> some View {
        let sortedPlayers = room.players.sorted { $0.score > $1.score }
        return VStack(spacing: 18) {
            Text("YARIŞMA BİTTİ")
                .font(.caption.weight(.black))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 24)

            Text("LİDERLİK TABLOSU")
                .font(.system(size: 28, weight: .black, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [turkuaz, pembe], startPoint: .leading, endPoint: .trailing))

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(sortedPlayers.enumerated()), id: \.element.id) { index, player in
                        HStack(spacing: 14) {
                            Text("#\(index + 1)")
                                .font(.title3.weight(.black).monospacedDigit())
                                .foregroundStyle(index == 0 ? altin : turkuaz)
                                .frame(width: 36)

                            Text(player.name)
                                .font(.headline)
                                .foregroundStyle(.white)

                            Spacer()

                            Text("\(player.score) Puan")
                                .font(.headline.weight(.black).monospacedDigit())
                                .foregroundStyle(player.score >= 0 ? turkuaz : pembe)
                        }
                        .padding(16)
                        .background(index == 0 ? altin.opacity(0.14) : .white.opacity(0.07))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(index == 0 ? altin.opacity(0.5) : .white.opacity(0.12), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding(.horizontal, 16)
            }

            HStack(spacing: 12) {
                Button {
                    Task {
                        await service.leaveRoom()
                        dismiss()
                    }
                } label: {
                    Text("Odadan Çık")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.white.opacity(0.12))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                if service.isCurrentUserHost {
                    Button {
                        Task { await service.restartWithNewWords() }
                    } label: {
                        Text("Yeni Setle Oyna")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(LinearGradient(colors: [turkuaz, mor], startPoint: .leading, endPoint: .trailing))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
        }
    }

    private func pillBadge(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint.opacity(0.85))
            Text(text)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.white.opacity(0.09))
        .clipShape(Capsule())
    }

    private func formattedTime(_ totalSeconds: Int) -> String {
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

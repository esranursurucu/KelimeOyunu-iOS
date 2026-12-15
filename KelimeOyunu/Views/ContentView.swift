import SwiftUI

struct HexagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.75))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.75))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.25))
        path.closeSubpath()
        return path
    }
}

struct OnlineSheetDestination: Identifiable {
    let id = UUID()
    let joinCode: String
}

struct ContentView: View {
    @State private var engine = GameEngine()
    @State private var showExitAlert = false
    @State private var onlineDestination: OnlineSheetDestination? = nil
    @State private var showSoloSetup = false
    @State private var showTwoPlayerSetup = false
    @State private var showHowToPlay = false
    @State private var player1NameInput = ""
    @State private var player2NameInput = ""
    @State private var logoPulse = false
    @AppStorage("kelime_oyunu_solo_best_score_v1") private var soloBestScore = 0
    @State private var isNewSoloRecord = false
    @State private var showSummaryConfetti = false
    @FocusState private var isAnswerFocused: Bool

    private let turkuaz = Color(red: 0.06, green: 0.84, blue: 0.80)
    private let geceTurkuazi = Color(red: 0.04, green: 0.45, blue: 0.56)
    private let mor = Color(red: 0.58, green: 0.30, blue: 0.96)
    private let pembe = Color(red: 0.95, green: 0.30, blue: 0.64)
    private let altin = Color(red: 0.98, green: 0.78, blue: 0.22)

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                studioBackground

                switch engine.phase {
                case .idle:
                    homeView(screenWidth: proxy.size.width)
                        .transition(.opacity)
                case .playing, .answering, .revealingResult:
                    gamePlayView(screenWidth: proxy.size.width)
                        .transition(.opacity)
                case .finished:
                    summaryView
                        .transition(.opacity)
                }
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.25), value: engine.phase)
        .sensoryFeedback(.impact(weight: .light), trigger: engine.revealedIndices.count)
        .sensoryFeedback(.impact(weight: .medium), trigger: engine.currentIndex)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                logoPulse = true
            }
        }
        .onChange(of: engine.phase) { _, newPhase in
            isAnswerFocused = (newPhase == .answering)
            if newPhase == .finished {
                if engine.controlMode == .soloKeyboard {
                    if engine.score > soloBestScore {
                        soloBestScore = engine.score
                        isNewSoloRecord = true
                        showSummaryConfetti = true
                    } else {
                        isNewSoloRecord = false
                        showSummaryConfetti = engine.score > 0
                    }
                } else {
                    isNewSoloRecord = false
                    showSummaryConfetti = true
                }
            } else {
                isNewSoloRecord = false
                showSummaryConfetti = false
            }
        }
        .alert("Oyundan Çıkılsın mı?", isPresented: $showExitAlert) {
            Button("Devam Et", role: .cancel) {}
            Button("Ana Menüye Dön", role: .destructive) {
                engine.returnToMenu()
            }
        } message: {
            Text("Şu anki oyun ilerlemen ve puanlar sıfırlanacak.")
        }
        .sheet(isPresented: $showSoloSetup) {
            soloSetupSheet
                .presentationDetents([.height(310)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTwoPlayerSetup) {
            twoPlayerSetupSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showHowToPlay) {
            howToPlaySheet
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $onlineDestination) { destination in
            OnlineGameView(initialJoinCode: destination.joinCode)
        }
        .onOpenURL { url in
            guard url.scheme == "kelimeoyunu",
                  url.host == "join" else { return }
            let code = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).uppercased()
            if !code.isEmpty {
                onlineDestination = OnlineSheetDestination(joinCode: code)
            }
        }
    }

    private var studioBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.12),
                    Color(red: 0.06, green: 0.11, blue: 0.22),
                    Color(red: 0.12, green: 0.05, blue: 0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(turkuaz.opacity(0.20))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: -120, y: -260)

            Circle()
                .fill(pembe.opacity(0.18))
                .frame(width: 260, height: 260)
                .blur(radius: 90)
                .offset(x: 130, y: 240)

            Circle()
                .fill(mor.opacity(0.16))
                .frame(width: 220, height: 220)
                .blur(radius: 80)
                .offset(x: 90, y: -120)
        }
        .ignoresSafeArea()
    }

    private func homeView(screenWidth: CGFloat) -> some View {
        let count = WordBankService.shared.totalWordCount
        let cardSize = min((screenWidth - 54) / 2, 176)

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 24) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(
                                LinearGradient(colors: [turkuaz, mor, pembe], startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 2
                            )
                            .frame(width: 92, height: 92)
                            .rotationEffect(.degrees(logoPulse ? 8 : -8))
                            .opacity(0.65)

                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(LinearGradient(colors: [turkuaz, mor, pembe], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 78, height: 78)
                            .shadow(color: mor.opacity(0.5), radius: 22, y: 8)

                        Text("K")
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }

                    Text("KELİME OYUNU")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .tracking(3)
                        .foregroundStyle(.white)

                    HStack(spacing: 8) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(count > 0 ? turkuaz : .orange)
                                .frame(width: 7, height: 7)
                            Text(count > 0 ? "\(count) Kelime" : "Havuz Yüklenemedi")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.08))
                        .clipShape(Capsule())

                        if soloBestScore > 0 {
                            HStack(spacing: 5) {
                                Image(systemName: "trophy.fill")
                                    .font(.caption2)
                                    .foregroundStyle(altin)
                                Text("Rekor: \(soloBestScore)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(altin)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(altin.opacity(0.14))
                            .clipShape(Capsule())
                        }
                    }
                }
                .padding(.top, 26)

                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        squareModeCard(
                            icon: "keyboard.fill",
                            tag: "SOLO",
                            title: "Tek Kişilik",
                            accent: turkuaz,
                            gradient: [turkuaz, geceTurkuazi],
                            size: cardSize
                        ) {
                            showSoloSetup = true
                        }
                        .disabled(count == 0)

                        squareModeCard(
                            icon: "person.2.fill",
                            tag: "2 KİŞİ",
                            title: "Düello",
                            accent: pembe,
                            gradient: [mor, pembe],
                            size: cardSize
                        ) {
                            showTwoPlayerSetup = true
                        }
                        .disabled(count == 0)
                    }

                    squareModeCard(
                        icon: "globe",
                        tag: "10 KİŞİ",
                        title: "Online Oda",
                        accent: altin,
                        gradient: [Color(red: 0.16, green: 0.44, blue: 0.94), mor],
                        size: cardSize
                    ) {
                        onlineDestination = OnlineSheetDestination(joinCode: "")
                    }
                    .disabled(count == 0)
                }

                Button {
                    showHowToPlay = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "questionmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(turkuaz)
                        Text("Nasıl Oynanır?")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .background(.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(turkuaz.opacity(0.35), lineWidth: 1.2)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 20)
        }
    }

    private func squareModeCard(
        icon: String,
        tag: String,
        title: String,
        accent: Color,
        gradient: [Color],
        size: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Spacer(minLength: 8)

                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 68, height: 68)
                        .shadow(color: gradient.first!.opacity(0.55), radius: 16, y: 6)

                    Image(systemName: icon)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                }

                Spacer(minLength: 12)

                VStack(spacing: 4) {
                    Text(title)
                        .font(.headline.weight(.black))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(tag)
                        .font(.system(size: 10, weight: .black))
                        .tracking(1.2)
                        .foregroundStyle(accent)
                }
            }
            .padding(16)
            .frame(width: size, height: size)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(.white.opacity(0.07))
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.18), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [accent.opacity(0.65), .white.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.4
                    )
            )
        }
    }

    private var howToPlaySheet: some View {
        ZStack {
            Color(red: 0.04, green: 0.07, blue: 0.14).ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("NASIL OYNANIR?")
                            .font(.title2.weight(.black))
                            .tracking(1.5)
                        Spacer()
                        Button {
                            showHowToPlay = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .padding(.top, 8)

                    guideCard(
                        icon: "sparkles",
                        accent: turkuaz,
                        title: "Oyunun Mantığı",
                        items: [
                            "Her yarışmada 16 kelime ve toplam 4 dakika ana süre vardır.",
                            "Kelimeler harf başına 100 puan değerindedir. Harf aldıkça kelimenin puanı 100 azalır.",
                            "Cevabı bulduğunda Cevapla butonuna basarsın; ana süre durur ve 20 saniyelik tahmin sayacı başlar.",
                            "20 saniye içinde doğru bilirsen kalan harflerin puanını kazanırsın. Süre biter veya pas geçersen kelimenin puanı kadar ceza alırsın."
                        ]
                    )

                    guideCard(
                        icon: "keyboard.fill",
                        accent: turkuaz,
                        title: "Tek Kişilik (Solo)",
                        items: [
                            "Kendi hızında yarışır, rekor puanını kırmaya çalışırsın.",
                            "İhtiyaç duyduğunda Harf Al butonunu kullan, cevabı bulduğunda süreyi durdurup klavyeyle yaz."
                        ]
                    )

                    guideCard(
                        icon: "person.2.fill",
                        accent: pembe,
                        title: "Karşılıklı Düello (2 Kişi)",
                        items: [
                            "Aynı cihazda iki oyuncu isimlerini girerek karşılıklı yarışır.",
                            "Kelimeyi ilk bulan oyuncu kendi cevap butonuna basar, 20 saniye içinde klavyeyle yazar ve puan kendi hanesine yazılır."
                        ]
                    )

                    guideCard(
                        icon: "globe",
                        accent: altin,
                        title: "Online Oda (10 Kişiye Kadar)",
                        items: [
                            "Oda kurduğunda oluşan davet linkini arkadaşlarınla paylaşabilirsin; telefon veya bilgisayardan anında katılırlar.",
                            "Herkes aynı anda kelimeyi görür; Cevap Ver butonuna ilk basan 20 saniye içinde yanıtlar.",
                            "Oyun sonunda canlı liderlik tablosu otomatik oluşur."
                        ]
                    )
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func guideCard(icon: String, accent: Color, title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(accent)
                    .frame(width: 32, height: 32)
                    .background(accent.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(items, id: \.self) { text in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(accent)
                            .frame(width: 5, height: 5)
                            .padding(.top, 6)
                        Text(text)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(accent.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var soloSetupSheet: some View {
        ZStack {
            Color(red: 0.05, green: 0.08, blue: 0.16).ignoresSafeArea()

            VStack(spacing: 18) {
                Text("TEK KİŞİLİK YARIŞ")
                    .font(.title3.weight(.black))
                    .tracking(1.5)
                    .padding(.top, 8)

                Text("Toplam 4 dakikan ve 16 kelimen var. İhtiyaç duyduğunda harf alabilir, cevabı bulduğunda süreyi durdurup 20 saniye içinde klavyeyle yazarak puan toplayabilirsin.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22)

                Button {
                    showSoloSetup = false
                    engine.startNewGame(mode: .soloKeyboard)
                } label: {
                    Label("Yarışmaya Başla", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(LinearGradient(colors: [turkuaz, mor], startPoint: .leading, endPoint: .trailing))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .padding(.horizontal, 20)

                Spacer()
            }
            .padding(.top, 14)
        }
        .preferredColorScheme(.dark)
    }

    private var twoPlayerSetupSheet: some View {
        let p1Clean = player1NameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let p2Clean = player2NameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let canStart = !p1Clean.isEmpty && !p2Clean.isEmpty

        return ZStack {
            Color(red: 0.05, green: 0.08, blue: 0.16).ignoresSafeArea()

            VStack(spacing: 18) {
                Text("KARŞILIKLI DÜELLO")
                    .font(.title3.weight(.black))
                    .tracking(1.5)
                    .padding(.top, 8)

                Text("Aynı cihazda iki kişi yarışın. Hangi oyuncu kendi butonuna basarsa 20 saniye içinde klavyeyle cevap verir ve puan kendi hanesine yazılır.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. OYUNCU ADI")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(turkuaz)
                        TextField("Örn: Esra", text: $player1NameInput)
                            .textFieldStyle(.plain)
                            .font(.headline)
                            .padding(14)
                            .background(.white.opacity(0.09))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(turkuaz.opacity(0.6), lineWidth: 1.2))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .autocorrectionDisabled()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("2. OYUNCU ADI")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(pembe)
                        TextField("Örn: Zeynep", text: $player2NameInput)
                            .textFieldStyle(.plain)
                            .font(.headline)
                            .padding(14)
                            .background(.white.opacity(0.09))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(pembe.opacity(0.6), lineWidth: 1.2))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .autocorrectionDisabled()
                    }
                }
                .padding(.horizontal, 20)

                Button {
                    showTwoPlayerSetup = false
                    engine.startNewGame(mode: .twoPlayerLocal, playerNames: [p1Clean, p2Clean])
                } label: {
                    Label("Yarışmayı Başlat", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            canStart
                            ? AnyShapeStyle(LinearGradient(colors: [turkuaz, mor], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color.white.opacity(0.15))
                        )
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .disabled(!canStart)
                .padding(.horizontal, 20)

                Spacer()
            }
            .padding(.top, 14)
        }
        .preferredColorScheme(.dark)
    }

    private func gamePlayView(screenWidth: CGFloat) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Button {
                    showExitAlert = true
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(.white.opacity(0.1))
                        .clipShape(Circle())
                }

                Spacer()

                statPill(icon: "number", text: engine.questionNumberText, tint: .white)
                statPill(
                    icon: "clock.fill",
                    text: formattedTime(engine.mainTimeRemaining),
                    tint: engine.mainTimeRemaining <= 30 ? pembe : .white
                )

                if engine.controlMode != .twoPlayerLocal {
                    statPill(icon: "star.fill", text: "\(engine.score)", tint: turkuaz)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)

            GeometryReader { geo in
                let progress = engine.words.isEmpty ? 0 : CGFloat(engine.currentIndex + 1) / CGFloat(engine.words.count)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule()
                        .fill(LinearGradient(colors: [turkuaz, mor, pembe], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * progress)
                        .animation(.easeInOut(duration: 0.35), value: engine.currentIndex)
                }
            }
            .frame(height: 5)
            .padding(.horizontal, 18)

            if engine.controlMode == .twoPlayerLocal && engine.localPlayers.count == 2 {
                HStack(spacing: 10) {
                    twoPlayerScoreCard(
                        player: engine.localPlayers[0],
                        accent: turkuaz,
                        isAnswering: engine.phase == .answering && engine.activeLocalPlayerIndex == 0
                    )
                    twoPlayerScoreCard(
                        player: engine.localPlayers[1],
                        accent: pembe,
                        isAnswering: engine.phase == .answering && engine.activeLocalPlayerIndex == 1
                    )
                }
                .padding(.horizontal, 16)
            }

            if let word = engine.currentWord {
                VStack(spacing: 10) {
                    HStack {
                        Text(word.category.uppercased())
                            .font(.caption2.weight(.heavy))
                            .tracking(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(mor.opacity(0.35))
                            .clipShape(Capsule())

                        Spacer()

                        Text("\(word.letterCount) HARF")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.65))

                        Text("+\(engine.currentPotentialPoints)")
                            .font(.caption.weight(.black).monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(turkuaz.opacity(0.22))
                            .foregroundStyle(turkuaz)
                            .clipShape(Capsule())
                    }

                    Text(word.clue)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .padding(16)
                .background(.white.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.14), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 16)
                .id("clue_\(word.id)")
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

                Spacer(minLength: 4)

                hexagonBoard(for: word, availableWidth: screenWidth - 28)
                    .id("board_\(word.id)")
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92).combined(with: .opacity),
                        removal: .opacity
                    ))

                if engine.phase == .revealingResult {
                    resultToast
                        .padding(.horizontal, 24)
                        .transition(.scale.combined(with: .opacity))
                }

                Spacer(minLength: 4)
            }

            controlPanel
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: engine.currentIndex)
    }

    private func twoPlayerScoreCard(player: LocalPlayer, accent: Color, isAnswering: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                if isAnswering {
                    Text("Cevaplıyor...")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                }
            }
            Spacer()
            Text("\(player.score)")
                .font(.title3.weight(.black).monospacedDigit())
                .foregroundStyle(accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(isAnswering ? accent.opacity(0.2) : .white.opacity(0.07))
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .stroke(isAnswering ? accent : .white.opacity(0.14), lineWidth: isAnswering ? 1.8 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 15))
    }

    private func hexagonBoard(for word: WordItem, availableWidth: CGFloat) -> some View {
        let rows = characterRows(for: word)
        let maxCols = max(rows.map(\.count).max() ?? 4, 4)
        let spacing: CGFloat = maxCols >= 9 ? 3 : 6
        let rawWidth = (availableWidth - spacing * CGFloat(maxCols - 1)) / CGFloat(maxCols)
        let tileWidth = min(max(rawWidth, 26), 54)
        let tileHeight = tileWidth * 1.14
        let fontSize = tileWidth * 0.46

        return VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: spacing) {
                    ForEach(row, id: \.index) { item in
                        let isRevealed = engine.revealedIndices.contains(item.index)
                        ZStack {
                            HexagonShape()
                                .fill(
                                    isRevealed
                                    ? LinearGradient(colors: [turkuaz, geceTurkuazi], startPoint: .top, endPoint: .bottom)
                                    : LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom)
                                )
                                .overlay(
                                    HexagonShape()
                                        .stroke(isRevealed ? Color.white.opacity(0.85) : Color.white.opacity(0.26), lineWidth: 1.5)
                                )
                                .shadow(color: isRevealed ? turkuaz.opacity(0.5) : .clear, radius: 7, y: 2)

                            Text(isRevealed ? String(item.char) : "")
                                .font(.system(size: fontSize, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(width: tileWidth, height: tileHeight)
                        .rotation3DEffect(.degrees(isRevealed ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                        .animation(.spring(response: 0.35, dampingFraction: 0.72), value: isRevealed)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func characterRows(for word: WordItem) -> [[(index: Int, char: Character)]] {
        var rows: [[(index: Int, char: Character)]] = [[]]
        for (index, char) in word.displayCharacters.enumerated() {
            if char == " " {
                if !rows.last!.isEmpty { rows.append([]) }
            } else {
                rows[rows.count - 1].append((index: index, char: char))
            }
        }
        return rows.filter { !$0.isEmpty }
    }

    @ViewBuilder
    private var controlPanel: some View {
        switch engine.phase {
        case .playing:
            VStack(spacing: 10) {
                if engine.controlMode == .twoPlayerLocal && engine.localPlayers.count == 2 {
                    HStack(spacing: 10) {
                        Button {
                            engine.pressAnswerButton(forPlayerIndex: 0)
                        } label: {
                            VStack(spacing: 3) {
                                Text(engine.localPlayers[0].name)
                                    .font(.headline)
                                    .lineLimit(1)
                                Label("Cevapla (20 sn)", systemImage: "hand.raised.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(LinearGradient(colors: [turkuaz, geceTurkuazi], startPoint: .leading, endPoint: .trailing))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }

                        Button {
                            engine.pressAnswerButton(forPlayerIndex: 1)
                        } label: {
                            VStack(spacing: 3) {
                                Text(engine.localPlayers[1].name)
                                    .font(.headline)
                                    .lineLimit(1)
                                Label("Cevapla (20 sn)", systemImage: "hand.raised.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(LinearGradient(colors: [mor, pembe], startPoint: .leading, endPoint: .trailing))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    }
                } else {
                    Button {
                        engine.pressAnswerButton()
                    } label: {
                        Label("Süreyi Durdur & Cevapla (20 sn)", systemImage: "hand.raised.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(LinearGradient(colors: [mor, pembe], startPoint: .leading, endPoint: .trailing))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }

                Button {
                    engine.revealRandomLetter()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.max.fill").foregroundStyle(altin)
                        Text("Harf Al (-100 Puan)")
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(.white.opacity(0.1))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.2), lineWidth: 1))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                }
            }

        case .answering:
            VStack(spacing: 12) {
                VStack(spacing: 6) {
                    HStack {
                        if let activePlayer = engine.activeLocalPlayer {
                            Label("\(activePlayer.name) cevaplıyor", systemImage: "keyboard.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(engine.activeLocalPlayerIndex == 0 ? turkuaz : pembe)
                        } else {
                            Label("Tahmin Süresi", systemImage: "timer")
                                .font(.subheadline.weight(.bold))
                        }
                        Spacer()
                        Text("\(engine.answerTimeRemaining) sn")
                            .font(.title3.weight(.black).monospacedDigit())
                            .foregroundStyle(engine.answerTimeRemaining <= 5 ? pembe : turkuaz)
                    }

                    GeometryReader { geo in
                        let ratio = CGFloat(engine.answerTimeRemaining) / CGFloat(engine.answerDurationSeconds)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.12))
                            Capsule()
                                .fill(engine.answerTimeRemaining <= 5 ? pembe : turkuaz)
                                .frame(width: geo.size.width * max(0, ratio))
                                .animation(.linear(duration: 0.95), value: engine.answerTimeRemaining)
                        }
                    }
                    .frame(height: 7)
                }

                if engine.feedback == .wrongTryAgain {
                    Label("Yanlış tahmin, süre bitmeden tekrar dene!", systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.orange)
                }

                TextField("Cevabını yaz...", text: $engine.userInput)
                    .textFieldStyle(.plain)
                    .font(.headline)
                    .padding(14)
                    .background(.white.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(turkuaz.opacity(0.6), lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters)
                    .focused($isAnswerFocused)
                    .submitLabel(.send)
                    .onSubmit { engine.submitAnswer() }

                HStack(spacing: 12) {
                    Button {
                        engine.giveUpAnswering()
                    } label: {
                        Text("Pas Geç")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(pembe.opacity(0.25))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button {
                        engine.submitAnswer()
                    } label: {
                        Text("Gönder")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(turkuaz)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(16)
            .background(.black.opacity(0.38))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.15), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 20))

        case .revealingResult:
            HStack(spacing: 8) {
                ProgressView()
                    .tint(turkuaz)
                    .scaleEffect(0.85)
                Text("Sıradaki kelimeye geçiliyor...")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var resultToast: some View {
        switch engine.feedback {
        case .correct(let points, let playerName):
            let text = playerName != nil ? "\(playerName!) +\(points) PUAN" : "+\(points) PUAN"
            Label(text, systemImage: "checkmark.seal.fill")
                .font(.title3.weight(.black))
                .foregroundStyle(turkuaz)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(turkuaz.opacity(0.18))
                .clipShape(Capsule())
        case .failed(let penalty, let playerName):
            let text = playerName != nil ? "\(playerName!) -\(penalty) PUAN" : "-\(penalty) PUAN"
            Label(text, systemImage: "xmark.octagon.fill")
                .font(.title3.weight(.black))
                .foregroundStyle(pembe)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(pembe.opacity(0.18))
                .clipShape(Capsule())
        case .allLettersOpened:
            Label("0 PUAN", systemImage: "eye.fill")
                .font(.title3.weight(.black))
                .foregroundStyle(altin)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(altin.opacity(0.18))
                .clipShape(Capsule())
        default:
            EmptyView()
        }
    }

    private var summaryView: some View {
        VStack(spacing: 16) {
            HStack {
                Button {
                    engine.returnToMenu()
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
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if engine.controlMode == .twoPlayerLocal && engine.localPlayers.count == 2 {
                let p1 = engine.localPlayers[0]
                let p2 = engine.localPlayers[1]
                let winnerText: String = {
                    if p1.score > p2.score { return "KAZANAN: \(p1.name.uppercased())" }
                    if p2.score > p1.score { return "KAZANAN: \(p2.name.uppercased())" }
                    return "BERABERE!"
                }()

                VStack(spacing: 12) {
                    Text(winnerText)
                        .font(.title2.weight(.black))
                        .foregroundStyle(LinearGradient(colors: [turkuaz, pembe], startPoint: .leading, endPoint: .trailing))

                    HStack(spacing: 12) {
                        twoPlayerScoreCard(player: p1, accent: turkuaz, isAnswering: p1.score >= p2.score)
                        twoPlayerScoreCard(player: p2, accent: pembe, isAnswering: p2.score >= p1.score)
                    }
                    .padding(.horizontal, 16)
                }
            } else {
                VStack(spacing: 6) {
                    Text("YARIŞMA BİTTİ")
                        .font(.caption.weight(.black))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.6))

                    if isNewSoloRecord {
                        Label("YENİ REKOR!", systemImage: "crown.fill")
                            .font(.caption.weight(.black))
                            .tracking(1.2)
                            .foregroundStyle(altin)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5)
                            .background(altin.opacity(0.18))
                            .clipShape(Capsule())
                    }

                    Text("\(engine.score) Puan")
                        .font(.system(size: 46, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [turkuaz, pembe], startPoint: .leading, endPoint: .trailing))

                    let correctCount = engine.history.filter(\.isCorrect).count
                    Text("\(engine.history.count) kelimeden \(correctCount) doğru")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

            List(engine.history) { record in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(TurkishText.uppercase(record.word.word))
                                .font(.headline)
                            if let pName = record.playerName {
                                Text("• \(pName)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(turkuaz)
                            }
                        }
                        Text(record.word.clue)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(record.scoreDelta >= 0 ? "+\(record.scoreDelta)" : "\(record.scoreDelta)")
                        .font(.subheadline.weight(.black).monospacedDigit())
                        .foregroundStyle(record.scoreDelta > 0 ? turkuaz : (record.scoreDelta < 0 ? pembe : .secondary))
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
            .scrollContentBackground(.hidden)

            HStack(spacing: 12) {
                Button {
                    engine.returnToMenu()
                } label: {
                    Text("Ana Menü")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.white.opacity(0.12))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                Button {
                    engine.restartCurrentMode()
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
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .overlay {
            if showSummaryConfetti {
                ContentView()
            }
        }
    }

    private func statPill(icon: String, text: String, tint: Color) -> some View {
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

#Preview {
    ContentView()
}

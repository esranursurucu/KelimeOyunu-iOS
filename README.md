# Kelime Oyunu (iOS)

SwiftUI ve Firebase Firestore ile geliştirilmiş, tek kişilik, 2 kişilik yerel düello ve 10 kişiye kadar gerçek zamanlı online oda destekli Türkçe Kelime Oyunu mobil uygulaması.

## Özellikler
- **Tek Kişilik (Solo) Mod:** 4 dakikalık ana süre, harf alma (-100 puan), 20 saniyelik tahmin sayacı ve yerel rekor takibi.
- **2 Kişilik Yerel Düello:** Aynı cihaz üzerinden iki oyuncunun karşılıklı yarışması.
- **Gerçek Zamanlı Online Oda (10 Kişiye Kadar):** Firebase Firestore altyapısı ile iOS ve web tarayıcıları arasında çapraz platform canlı yarış.
- **Yarışma Adaleti:** Yanlış tahmin veya pas durumunda oyuncu o kelime için kilitlenir; oda kurucusu cevabı gizli olarak görebilir, soruyu geçebilir ve puanları yönetebilir.
- **540 Kelimelik Havuz:** 4'ten 11 harfe kadar kategorize edilmiş, oturumlar boyunca tekrar etmeyen kelime seçimi (`words.json`).
- **Oyun Sonu Efektleri:** Liderlik tablosu ve zafer konfeti animasyonu.

## Teknolojiler
- **Dil & Arayüz:** Swift, SwiftUI ,HTML(`@Observable`, `@AppStorage`)
- **Backend & Senkronizasyon:** Firebase Firestore
- **Veri:** Yerel JSON kelime havuzu

## Kurulum
1. Repoyu klonla ve `KelimeOyunu.xcodeproj` dosyasını Xcode ile aç.
2. Firebase Console üzerinden kendi iOS uygulaman için `GoogleService-Info.plist` dosyasını indirip projeye ekle (güvenlik nedeniyle bu dosya repoya dahil edilmemiştir).
3. **Cmd + R** ile simülatörde veya gerçek cihazda çalıştır

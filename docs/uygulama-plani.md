# Ses Ver uygulama ve doğrulama planı

18–19 Aralık 2026 · Başlangıç sürümü `df154bd` · F0 açık

[BLUEPRINT §6](../BLUEPRINT.md#6-fazlar-ve-kapılar) fazları ve [tasarım incelemesi](design/handoff.md) birlikte izlenir. Aşağıdaki sıra, aynı cihazın iki rolü eşzamanlı üstlenmesini ve ölçülmemiş verinin kullanıcıya ulaşmasını öncelikle ele alır.

## İş sırası ve kabul testleri

| Sıra | İş | Tekrar edilebilir kontrol | Cihazda ayrıca aranacak kanıt |
|---|---|---|---|
| 1 | Yayın oturumu ve Signal v1 | Ayrılmış kimlikler reddedilir. Etkinleştirmede kimlik seçilir, aynı oturumda korunur. İlk dokunuş bilinmiyor. 16 zaman dilimi, pil kodları, %20 ve 6/24/72 saat sınırları kontrol edilir. | İki cihazda ayrı yayın, kişi ve yaralı değişimi, dokunuş sonrası bir sonraki çerçeve, düşük pil, saat değişimi |
| 2 | Alıcı ve doğrulama | Sıfır, gürültü, eksik blok, geçersiz sembol ve kimlik, rastgele başlangıç, ardışık iki çerçeve, tekrar ve zaman aşımı. 55 referans vektörle kodlayıcı karşılaştırması. | iOS → Android ve Android → iOS, aynı platform çiftleri, üç eşzamanlı sinyal, saha gürültüsünde yanlış alarm sayısı |
| 3 | Hazırlık ve aktif yayın | Ses başlatılamazsa etkin gösterilmez. Deneme canlı kimlik taşımaz. Durdurma ve geçici sessizlik ayrı tutulur. | Kilitli başlatma, sekme değiştirme, uygulamaya dönüş, çağrı, Siri, kulaklık, süreç sonlandırma, üç saniyeden önce bırakma |
| 4 | Dinle ve ölçüm ekranları | Örnek işaret, sabit SNR ve pil bilgisi yok. Mikrofon kapalıyken dinleme gösterilmez. Doğrulanmamış işaretten harita açılamaz. | İzin ret/geri alma, mikrofon kesintisi, sessiz ortam, konum yetersizliği, ışık ve takip kaybı |
| 5 | Erişilebilirlik ve görsel kabul | TR/EN kaynak ve biçim parametreleri, küçük ekran, AX3 ve AX5, hareket azaltma, renk dışı durum göstergeleri | İzinli GUI oturumunda VoiceOver ve TalkBack ile başlatma, iptal, durdurma ve odak sırası. Karanlıkta ve eldivenle kullanım |
| 6 | Yedek yayın, BLE ve pil | İzin yokken yedek süresi gösterilmez. İptalden sonra bekleyen bildirim kalmaz. | BLE ve bildirim izinleri açık/kapalı, kritik yetki yokluğu, ekran kapalıyken pil ve yayın süresi |
| 7 | Konum ve ileri özellikler | SNR alanı için sentetik ölçüm, belirsiz durumda yön göstermeme. İki yönlü mesafe, AR ve Gece Nöbeti ayrı deneylerdir. | F2 ve F3 eşikleri için konum hatası dağılımı, takip kaybı ve yanlış tetik sıklığı |

## Yerel regresyon

Proje kökünden çalıştırılır. Android için JDK 17 ve SDK 35 kullanılır. Derleme ve birim testleri saha kabulü sağlamaz.

```sh
research/.venv/bin/python -m pytest research/ -q
swift test --package-path Packages
swiftlint --strict
(cd App && xcodegen && xcodebuild -project SesVer.xcodeproj -scheme SesVer -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO)
(cd android && ./gradlew testDebugUnitTest assembleDebug lintDebug)
git diff --check
```

## Saha kabulü

- [F0-2 cihaz senaryoları](field/spikes/F0-2-plan.md) ve [kanıt şablonu](field/spikes/RESULT_TEMPLATE.md) ile kilitli tetik ve kesintiler kaydedilir.
- [Akustik deney](field/F0-4_F0-6_saha-rehberi.md) için kalibre ölçüm, gerçekçi derinlikte duyulma ve insan menziline göre en az iki kat algılama aranır.
- [Pil deneyi](field/F0-5_pil-tezgahi.md) sonucunda en az 72 saat canlı yayın veya yedek katmanda en az 24 saat ek kapsama aranır.
- [Başlatma deneyi](field/F0-7_baslatma-kullanilabilirligi.md) için [onam](field/F0-6_F0-7_onam.md) ve 10 kişiden en az 9'unun 10 saniye içinde başarı ölçümü planlanır.
- F0 kanıtı, bağımsız güvenlik incelemesi ve ilgili faz kabulü olmadan saha sürümü ilan edilmez. Dış başvuru ve yayın ayrı onay gerektirir.

## 19 Aralık uygulama kaydı

- **Yayın** · Android oturum kimliği etkinleştirmede seçilir. İki platform da pil seviyesini ve son dokunuş dilimini hesaplar. Pil okunamazsa Signal v1 ayrı bir bilinmiyor kodu sunmadığı için kod 0 ve düşük pil zamanlaması kullanılır. iOS kişi ve yaralı bilgileri bir sonraki yayında güncellenir.
- **Deneme** · iOS denemesi kimlik taşıyan çerçeve yerine tek düşen chirp üretir. Denemenin kapanması aktif yayın oturumunu durdurmaz.
- **Dinleme** · İki uygulamadaki örnek kartlar kaldırıldı. Alıcılar 48 kHz mono PCM örnekleri üzerinde çalışıyor. Gerçek mikrofon bağlantısı, yeniden örnekleme ve saha kalibrasyonu bekliyor. Dinle sekmesinde henüz canlı veri yok.
- **Tasarım** · Pil dilimleri, 7+ kişi, doğrulama kontrastı ve 1,2–3,0 kHz gösterimi tasarım belgelerinde güncellendi. Yeni ekranlar ve görsel kabul F0 sonrasında.
- **Açık** · Bluetooth keşif uyumu, kritik bildirim zinciri, rota değişimleri, hoparlör ölçümleri, konum ve saha kabulü tamamlanmadı. Süre veya menzil sonucu henüz verilemez.

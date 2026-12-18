<p align="center">
  <img src="Kokpit/Assets.xcassets/AppIcon.appiconset/icon_128.png" width="84" alt="">
</p>

<h1 align="center">Kokpit</h1>

<p align="center">
  <strong>Claude Code ile kod yaz, Git farkını incele ve uygulamayı aynı pencerede dene.</strong>
</p>

<p align="center">
  <a href="#macos-kurulumu">Kurulum</a> ·
  <a href="#patika">12 saniyelik tanıtım</a> ·
  <a href="README.md">English</a> ·
  <a href="docs/releases/v0.1.0.md#turkce">Sürüm notları</a>
</p>

[![Kokpit’te Claude Code oturumu ve yanında Patika uygulamasının yerel önizlemesi](docs/media/browser.png)](docs/media/browser.png)

**macOS 26+** · **SwiftUI** · **Türkçe arayüz** · **MIT**

Kokpit, terminal ve Claude Code sekmelerini proje bazında düzenler. Bir sekmede
geliştirme sunucusu çalışırken diğerinde Claude’a bir görev verebilirsin.
Değişen satırları Git panelinde inceleyip sonucu dahili tarayıcıda görürsün.
Terminal ve Git araçlarını Claude hesabı olmadan da kullanabilirsin.

## Patika

Kurgu yürüyüş uygulaması Patika’daki rota kartına yükselti bilgisi ve kaydetme
düğmesi ekliyoruz. Önce kod farkına bakıyor, ardından testleri ikinci terminalde
çalıştırıp kartın son halini tarayıcıda açıyoruz.

![Kokpit’te bir istek yazılıyor, değişen satırlar inceleniyor, testler çalıştırılıyor ve rota kartı tarayıcıda açılıyor.](docs/media/kokpit.gif)

*Çekimler ayrı bir Kokpit kopyasında yapıldı. Projeler, hesaplar, kullanım
oranları ve terminal çıktıları tanıtım için hazırlandı. Git farkı ve yerel
web sayfası bu örnek projeye ait.*

| [![Yan yana terminaller](docs/media/split.png)](docs/media/split.png) | [![Git farkı](docs/media/changes.png)](docs/media/changes.png) | [![Dal ve commit geçmişi](docs/media/history.png)](docs/media/history.png) |
| --- | --- | --- |
| **Yan yana** · <kbd>⌘</kbd> <kbd>&#92;</kbd><br>Testleri konuşmanın yanında izle. | **Değişiklikler** · **⌘D**<br>Tek bir turda değişen satırlara bak. | **Geçmiş** · **⌘Y**<br>Bir dalı ve commit ayrıntılarını incele. |

- **Paralel çalış.** **⇧⌘T** ile yeni görev için ayrı bir Git çalışma kopyası aç. **⌘K** ile açık sekmelerde, eski konuşmalarda ve kayıtlı istemlerde ara.
- **Hesapları ayır.** Projeye varsayılan bir Claude hesabı ata. Aynı projede farklı bir hesapla sekme açıp hesapları renklerinden ayırt edebilirsin.
- **Önizlemeyi paylaş.** **⌘B** ile tarayıcıyı aç. Bir sayfa öğesini seçip Claude’a gönder. İstediğin anda tarayıcının kontrolünü geri al.
- **Kaldığın yere dön.** Proje sekmelerini yeniden açıp Claude konuşmalarını sürdürebilirsin. Kabuk sekmeleri yeni bir süreç başlatır. İsteğe bağlı kayıt, eski çıktıyı salt okunur olarak gösterir.

## macOS kurulumu

macOS 26 veya üzeri, macOS 26 SDK’sını ya da daha yenisini içeren tam Xcode,
Git ve XcodeGen gerekir. Xcode’u bir kez açıp araçların kurulumunu tamamla.
Terminal ve Git için ücretli geliştirici hesabına veya Claude’a ihtiyacın yok.

Depoyu klonla ya da kaynak arşivini aç. XcodeGen kurulu değilse
`brew install xcodegen` çalıştır. Ardından depo kökünde şu komutları çalıştır.

```sh
./setup.sh
open Kokpit.xcodeproj
```

1. **Kokpit** şemasını ve **My Mac** hedefini seç. **⌘B** ile derle.
2. Xcode **SwiftTermBuildInfoPlugin** için onay isterse derleme uyarısını aç.
   [Eklentiyi ve kod üreticisini](README.md#dependency-review) incele. Sürüme
   güveniyorsan eklentiyi etkinleştirip tekrar derle.
3. **⌘R** ile başlat. **⌘O** ile bir proje klasörü, **⌥⌘T** ile terminal aç.
   Claude Code kuruluysa **⌘T** ile Claude oturumu başlatabilirsin.

Mac testleri için `./setup.sh --test` çalıştır. Betik geçici bir kullanıcı
klasörü ve çalışma alanı oluşturur. Uygulamayı Xcode’dan normal başlatmak
mevcut Kokpit verilerini kullanabilir.

<a id="gorev-sayaci"></a>

## İlk deneme

Depo kökünde `./Examples/create-demo.sh` çalıştır. Betik geçici bir Git deposu
oluşturup yolunu yazdırır. İlk commit için kurgu bir kimlik kullanır. Bu küçük
görev sayacı, görsellerdeki Patika projesinden bağımsızdır.

1. Kokpit’te **⌘O** ve ardından **⇧⌘G** tuşlarına bas. Yazdırılan yolu yapıştırıp klasörü aç.
2. **⌥⌘T** ile terminal aç. `./count.sh` komutu iki açık görev için `2` yazdırır.
3. `printf '%s\n' '[ ] Write a test' >> tasks.txt` komutunu bir kez çalıştır.
   `./count.sh` artık `3` yazdırır.
4. **⌘D** ile **Değişiklikler** panelini açıp `tasks.txt` dosyasını seç.
   Eklenen tek satırı terminalde `git diff -- tasks.txt` ile karşılaştır.
5. Claude Code kuruluysa ve giriş yaptıysan **⌘T** ile bir oturum açıp
   “Dosyaları değiştirmeden count.sh görevleri nasıl sayıyor, açıkla” diye
   sorabilirsin. Bu istek hesabının limitinden düşebilir.

Bitince örneği kenar çubuğundan kaldırıp geçici klasörü Finder’dan silebilirsin.
Her çalıştırmada yeni bir örnek oluşturulur.

## Kendi projelerini açmadan önce

Yeni kurulumlarda terminal kaydı, yeni hesapla ayar paylaşımı, canlı limit
sorgusu ve telefondan erişim kapalıdır. Aynı hesabı kullanan projeler tarayıcı
verilerini paylaşır. Çerez aktarımı, Claude’a oturum açtığın sitelerde işlem
yapma yetkisi verebilir. [Verilerin nerede saklandığını ve nasıl silindiğini incele.](PRIVACY.md)

**Deneysel iPhone uygulaması** Mac’te komut çalıştırabilir. Ayrı derleme,
Mac’te Tailscale ve komut satırı aracı, telefonda da aynı ağa erişim gerekir.
TLS uyumluluğu için iki uygulamayı birlikte güncelle. Mac sürümü için iPhone
bileşenlerini kurman gerekmez.

## Katkı ve güvenlik

Hata bildirirken sürüm, işletim sistemi ve kurgu verilerle tekrarlama adımlarını
ekle. Terminal geçmişi, hesap bilgileri, çerez veya eşleştirme kodu paylaşma.

[Katkı rehberi](CONTRIBUTING.md) · [Özel güvenlik bildirimi](SECURITY.md) · [Bağımlılık incelemesi](README.md#dependency-review) · [MIT](LICENSE) · [Üçüncü taraf lisansları](THIRD_PARTY_NOTICES) · [Yol haritası](ROADMAP.md) · [Davranış kuralları](CODE_OF_CONDUCT.md)

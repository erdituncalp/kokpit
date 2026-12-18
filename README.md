# Kokpit

Kokpit is a macOS workspace for terminals, Claude Code sessions and Git worktrees.
This source preview targets **macOS 26 or later**. The interface is in Turkish.
You can use the shell and Git panels without a Claude account.
The iPhone companion is experimental and requires a separate device build.
Update both apps together for the TLS connection. The Mac needs Tailscale
and its CLI for phone access. See [privacy and pairing](PRIVACY.md).

[English setup](#macos-quick-start) · [Türkçe kurulum](#macos-kurulumu) · [Dependency review](#dependency-review) · [Gizlilik ve erişim](PRIVACY.md)

[Try the demo](#try-the-demo) · [İlk deneme](#ilk-deneme) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## macOS quick start

Use macOS 26 or later, full Xcode with the macOS 26 SDK or newer, Git and
XcodeGen. Open Xcode once to finish installing its tools. The test scripts use
`/usr/bin/python3`. The macOS target does not require Go, TailscaleKit, a paid
developer account or a Claude login. Install and sign in to Claude Code separately
to use Claude sessions.

From the repository root, install XcodeGen if needed, then generate the project.

```sh
brew install xcodegen
./setup.sh
open Kokpit.xcodeproj
```

1. Select the **Kokpit** scheme and **My Mac**. Build with **⌘B**.
2. If Xcode pauses at **SwiftTermBuildInfoPlugin**, open the build issue and
   review the [plug-in and generator](#dependency-review). Enable the plug-in
   for SwiftTerm if you trust that revision, then build again. A new revision
   can require a new approval.
3. Run with **⌘R**. Choose a project folder with **⌘O**. Use the arrow beside
   **+** and choose **Terminal** for a shell. **⌘T** starts Claude Code.

To run the Mac suite with normal Xcode plug-in validation, use
`./setup.sh --test`. If validation stops the build, approve the reviewed
plug-in in Xcode first. The script uses a temporary test home and workspace.
It does not install Kokpit in Applications. Running the app normally from
Xcode can share local data with an existing installation.

## Try the demo

From the source directory, run `./Examples/create-demo.sh`. It prints the path
of a new temporary Git repository with a task counter and a local baseline
commit. It uses a fictional author and has no remote.

1. In Kokpit, press **⌘O**, then **⇧⌘G** and paste the printed path. Open the folder.
2. Press **⌥⌘T** and run `./count.sh`. It should print `2`.
3. Run `printf '%s\n' '[ ] Write a test' >> tasks.txt` once. Run `./count.sh`
   again. The result should be `3`.
4. Press **⌘D** for **Değişiklikler** and select `tasks.txt`. You should see
   one added line. In the terminal, `git diff -- tasks.txt` shows the same change.
5. Optional with Claude Code installed and signed in, press **⌘T**. Ask
   “Explain how count.sh counts tasks without changing any files.”
   This uses your Claude account and may consume usage.

For a fresh copy, run the script again. Remove the demo project from the
sidebar and delete its temporary folder in Finder when finished.

## macOS kurulumu

macOS 26 veya üzeri, macOS 26 veya daha yeni bir SDK içeren tam Xcode, Git
ve XcodeGen gerekir. Xcode’u ilk kez açıp araçların kurulumunu tamamlayın.
Mac hedefini derlemek için iOS bileşenlerini kurmanız gerekmez.

1. XcodeGen kurulu değilse `brew install xcodegen` çalıştırın.
2. Depo kökünde `./setup.sh` çalıştırın. Betik Xcode projesini üretir ve
   sabitlenmiş paketleri indirir.
3. `open Kokpit.xcodeproj` komutuyla projeyi açın. **Kokpit** şemasını ve
   **My Mac** hedefini seçip **⌘B** ile derleyin.
4. Xcode **SwiftTermBuildInfoPlugin** için onay isterse derleme uyarısını açın.
   [Eklentiyi ve kod üreticisini](#dependency-review) inceleyin. Sürüme
   güveniyorsanız SwiftTerm eklentisini etkinleştirip tekrar derleyin.
5. **⌘R** ile başlatın. **⌘O** ile bir proje klasörü açın. Kabuk için
   **+** yanındaki oktan **Terminal** seçin. Claude Code kuruluysa
   **⌘T** ile Claude oturumu açabilirsiniz.

Mac testlerini standart Xcode doğrulamasıyla çalıştırmak için
`./setup.sh --test` kullanın. Betik geçici bir test kullanıcısı klasörü ve
çalışma alanı oluşturur. Uygulamayı normal başlatmak mevcut Kokpit verilerini
kullanabilir. Kurulu sürümü değiştirmeden deneme yapmak için test komutunu
ayrı bir kaynak kopyasında çalıştırın.

## İlk deneme

Kaynak klasöründe `./Examples/create-demo.sh` çalıştırın. Betik geçici bir Git
deposu oluşturur ve yolunu yazdırır. İlk commit için kurgu bir kimlik kullanır.
Kendi projeniz ve Git ayarlarınız değişmez.

1. Kokpit’te **⌘O** ve ardından **⇧⌘G** tuşlarına basın. Yazdırılan yolu yapıştırıp klasörü açın.
2. **⌥⌘T** ile terminal açın. `./count.sh` komutu iki açık görev için `2` yazdırır.
3. `printf '%s\n' '[ ] Write a test' >> tasks.txt` komutunu bir kez çalıştırın.
   `./count.sh` artık `3` yazdırır.
4. **⌘D** ile **Değişiklikler** panelini açıp `tasks.txt` dosyasını seçin.
   Eklenen tek satırı terminalde `git diff -- tasks.txt` ile karşılaştırın.
5. Claude Code kuruluysa ve giriş yaptıysanız **⌘T** ile bir oturum açıp
   “Dosyaları değiştirmeden count.sh görevleri nasıl sayıyor, açıkla” diye
   sorabilirsiniz. Bu isteğin hesabınızın limitinden düşebileceğini unutmayın.

Bitince örneği kenar çubuğundan kaldırıp geçici klasörü Finder’dan silebilirsiniz.
Her çalıştırmada yeni bir örnek oluşturulur.

İlk önizleme Mac kaynak koduna odaklanıyor. iPhone desteği deneysel.
Telefon bağlantısı için Mac’te Tailscale ve komut satırı aracı gerekir.
TLS uyumluluğu için iki uygulamayı birlikte güncelleyin.

## Dependency review

[SwiftTerm 1.99.6](https://github.com/migueldeicaza/SwiftTerm/tree/2ac12e98beadedc67cd56e622285a38f369075b8)
provides the terminal emulator. Its
[build plug-in](https://github.com/migueldeicaza/SwiftTerm/blob/2ac12e98beadedc67cd56e622285a38f369075b8/Plugins/SwiftTermBuildInfoPlugin/plugin.swift)
runs a [generator](https://github.com/migueldeicaza/SwiftTerm/tree/2ac12e98beadedc67cd56e622285a38f369075b8/Sources/SwiftTermBuildInfoGenerator)
that reads SwiftTerm Git metadata and terminal capability definitions.
It generates `SwiftTermBuildInfo.swift` and `SwiftTermTerminfo.swift` at build time.

- [project.yml](project.yml) pins SwiftTerm. [Package.resolved](Package.resolved)
  pins all four Git revisions. Run `./setup.sh` after regenerating the project
  or changing branches. It restores the lock inside the ignored Xcode project.
- [Mac CI](.github/workflows/macos.yml) runs `./setup.sh --test-reviewed`.
  This explicit mode checks the lock digest, checkout set, revisions and working
  trees before passing `-skipPackagePluginValidation` to **one build command**.
  The flag applies to **all** package plug-ins in that build. It does not change
  Xcode preferences. Use normal validation if you have not reviewed the code.
- To update a dependency, review the package manifests, plug-ins, generator
  sources and license changes. Resolve the new graph in a separate copy.
  Update the root lock, test with normal approval, then update the digest in
  [the verifier](Scripts/check-reviewed-packages.py) using
  `shasum -a 256 Package.resolved`. Review these changes together.
- If verification fails, try a clean checkout and investigate any differences.
  Do not disable plug-in validation globally.

## License

[MIT](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES)

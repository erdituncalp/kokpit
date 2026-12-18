import Foundation
import Testing
@testable import Kokpit

@Suite("Claude'un sorusu")
struct QuestionTests {
    private let input = #"{"questions":[{"question":"Aralık ne olsun?","header":"Kayıt aralığı","multiSelect":false,"options":[{"label":"10 sn","description":"Sık"},{"label":"60 sn","description":"Seyrek"}]},{"question":"Sürekli konum kaydı kişisel veri. Hukuk onayı gelene kadar kayıt nasıl davransın?","header":"KVKK","multiSelect":false,"options":[{"label":"Testte açık, canlıda kapalı (Önerilen)","description":"Canlıda bayrak kapalı kalır."},{"label":"Hukuk onayı alındı, hep açık","description":"Hemen açılır."}]}]}"#

    private func questions() throws -> [AskedQuestion] {
        AskedQuestion.parse(try #require(try JSONSerialization.jsonObject(with: Data(input.utf8)) as? [String: Any]))
    }

    /// Kullanıcının görüntüsündeki ekran: sekme başlıkları, artık yazı ve yazı satırında duran imleç.
    private let screen = """
    ────────────────────────────────────────
    Ask  Kayıt aralığı ✔   KVKK   Submit
    ı.
    Sürekli konum kaydı kişisel veri. Hukuk onayı gelene kadar
    kayıt nasıl davransın?

      1. Testte açık, canlıda kapalı (Önerilen)
         Canlıda bayrak kapalı kalır.
      2. Hukuk onayı alındı, hep açık
         Hemen açılır.
    ❯ 3. kvkk
    ────────────────────────────────────────
      4. Chat about this

    Enter to select · Esc to cancel
    """

    @Test func ekrandakiSoruKayittakiHaliyleGosterilir() throws {
        let read = try #require(PromptReader.read(screen: screen))
        #expect(read.selected == "3")
        let prompt = AskedQuestion.merge(try questions(), into: read)
        #expect(prompt.text == "Sürekli konum kaydı kişisel veri. Hukuk onayı gelene kadar kayıt nasıl davransın?")
        #expect(prompt.header == "KVKK" && prompt.step == 2 && prompt.steps == 2)
        #expect(prompt.options.map(\.key) == ["1", "2", "3", "4"])
        #expect(prompt.options[0].detail == "Canlıda bayrak kapalı kalır.")
        #expect(prompt.customKey == "3")
    }

    @Test func seceneklerOrtusmuyorsaDugmelerEkrandakiGibiKalir() throws {
        let review = try #require(PromptReader.read(screen: "Aralık ne olsun? → 10 sn\n\nReady to submit your answers?\n\n❯ 1. Submit answers\n  2. Cancel"))
        let merged = AskedQuestion.merge(try questions(), into: review)
        #expect(merged == review && merged.step == nil)
        #expect(merged.options.map(\.label) == ["Submit answers", "Cancel"])
    }

    @Test func yalnizcaYanitlanmamisSoruOkunur() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "kokpit-soru-\(UUID().uuidString).jsonl")
        let ask = #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"AskUserQuestion","input":\#(input)}]}}"# + "\n"
        try ask.write(to: file, atomically: true, encoding: .utf8)
        #expect(AskedQuestion.pending(in: file).count == 2)
        try (ask + #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":"ok"}]}}"# + "\n").write(to: file, atomically: true, encoding: .utf8)
        #expect(AskedQuestion.pending(in: file).isEmpty)
    }

    @MainActor @Test func kartIzinVeSoruyuAyirir() throws {
        let bash = try #require(PromptReader.read(screen: " Bash command\n\n   rm -rf build\n\n Do you want to proceed?\n ❯ 1. Yes\n   2. No"))
        #expect(QuestionCard.isPermission(prompt: bash, message: "Claude needs your permission to use Bash"))
        #expect(QuestionCard.split(bash.text).question == "Do you want to proceed?")
        #expect(QuestionCard.split(bash.text).detail.contains("rm -rf build"))
        #expect(!QuestionCard.isPermission(prompt: RemotePrompt(text: "Hangisi?", options: [.init(key: "1", label: "A"), .init(key: "2", label: "B")]), message: "Claude needs your permission"))
        #expect(QuestionCard.label("Testte açık (Önerilen)") == ("Testte açık", true))
        #expect(PromptReader.option(in: "❯ 1. [✔] Elma") == .init(key: "1", label: "Elma", isChecked: true))
    }

    @Test func eskiSurumunSorusuCozulur() throws {
        let old = try JSONDecoder().decode(RemotePrompt.self, from: Data(#"{"text":"Soru?","options":[{"key":"1","label":"A"}]}"#.utf8))
        #expect(old.options.first?.label == "A" && old.step == nil)
    }
}

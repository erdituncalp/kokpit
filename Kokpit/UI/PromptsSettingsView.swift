import SwiftUI

struct PromptsSettingsView: View {
    let store: WorkspaceStore
    @State private var title = ""
    @State private var text = ""

    var body: some View {
        Form {
            Section {
                ForEach(store.prompts) { prompt in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(prompt.title).fontWeight(.semibold)
                            Spacer()
                            Button("Sil", role: .destructive) { store.removePrompt(prompt.id) }
                        }
                        Text(prompt.text).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
                if store.prompts.isEmpty {
                    Label("İlk istemini aşağıdan ekle.", image: "kp-prompts").foregroundStyle(.secondary)
                }
            } header: {
                Text("Kayıtlı istemler")
            } footer: {
                Text("⌘K paletinden seçilen istem etkin sekmeye yazılır ama gönderilmez; göndermek için Return'e sen basarsın.")
            }
            Section("İstem ekle") {
                TextField("Ad", text: $title, prompt: Text("Testleri çalıştır"))
                TextField("Metin", text: $text, prompt: Text("Testleri çalıştır ve kırılanları düzelt."), axis: .vertical)
                    .lineLimit(3...8)
                Button("İstemi kaydet") {
                    store.addPrompt(title: title.trimmingCharacters(in: .whitespaces), text: text.trimmingCharacters(in: .whitespacesAndNewlines))
                    title = ""
                    text = ""
                }
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .formStyle(.grouped)
        .frame(width: 604, height: 620)
    }
}

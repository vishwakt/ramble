import SwiftUI

/// Window for the personal dictionary: words to spell your way, and what Ramble types instead.
struct DictionaryView: View {
    @EnvironmentObject var state: AppState
    @State private var newTerm = ""
    @State private var newHeardAs = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add names, jargon or any word Ramble gets wrong. Under **Heard as**, list what Ramble types instead, separated by commas. It is optional: the word alone already helps Ramble recognize it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow {
                    Text("Word or phrase").font(.caption.bold())
                    Text("Heard as (optional)").font(.caption.bold())
                    Text("")
                }
                ForEach($state.dictionary) { $entry in
                    GridRow {
                        TextField("Word", text: $entry.term)
                        TextField("e.g. cloud code", text: Binding(
                            get: { entry.heardAs.joined(separator: ", ") },
                            set: { entry.heardAs = Self.split($0) }))
                        Button {
                            state.dictionary.removeAll { $0.id == entry.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove")
                    }
                }
                GridRow {
                    TextField("e.g. Claude Code", text: $newTerm).onSubmit(add)
                    TextField("e.g. cloud code, clod code", text: $newHeardAs).onSubmit(add)
                    Button(action: add) { Image(systemName: "plus.circle.fill") }
                        .buttonStyle(.borderless)
                        .disabled(newTerm.trimmingCharacters(in: .whitespaces).isEmpty)
                        .help("Add")
                }
            }
            .textFieldStyle(.roundedBorder)

            if state.dictionary.isEmpty {
                Text("Your dictionary is empty.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(minWidth: 520, minHeight: 260, alignment: .topLeading)
    }

    private func add() {
        let term = newTerm.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { return }
        state.dictionary.append(DictionaryEntry(term: term, heardAs: Self.split(newHeardAs)))
        newTerm = ""
        newHeardAs = ""
    }

    static func split(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

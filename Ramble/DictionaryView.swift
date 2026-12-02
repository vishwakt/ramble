import SwiftUI

/// Window for the personal dictionary: words to spell your way, and what Ramble types instead.
struct DictionaryView: View {
    @EnvironmentObject var state: AppState
    @State private var newTerm = ""
    @State private var newHeardAs = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add names, jargon or any word Ramble gets wrong. Under **Heard as**, list everything Ramble types instead, separated by commas. It is optional: the word alone already helps Ramble recognize it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Label("Avoid everyday phrases under Heard as, such as \"we show\": Ramble replaces them wherever they appear.",
                  systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.secondary)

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
                            set: { entry.heardAs = PersonalDictionary.splitVariants($0) }))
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
        .frame(minWidth: 520, maxWidth: .infinity, minHeight: 260, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Adding a word that is already listed adds the new variants to that row instead of a second row.
    private func add() {
        let term = newTerm.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { return }
        state.dictionary = PersonalDictionary.merged(
            state.dictionary + [DictionaryEntry(term: term, heardAs: PersonalDictionary.splitVariants(newHeardAs))])
        newTerm = ""
        newHeardAs = ""
    }
}

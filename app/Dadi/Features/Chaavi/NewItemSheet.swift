import SwiftUI

/// A new Chaavi item, as a popover in the agent sheet's language. It opens on the types Chaavi makes as tiles (login, secure
/// note, card, identity, bank account, driver's license, passport, SSH key); a tile opens that type's form in near-white
/// cards: the name; a login's website, username, a password Chaavi generates (make another, longer or shorter, with or
/// without symbols, or type your own) and an optional one-time-code key; a note's text; or the type's own fields as
/// Chaavi's schema lists them, secrets in secure fields with an eye and a card's number, expiry and code checked as Chaavi
/// checks them; then the folder and the star, and notes. Save writes it with POST /v1/items and closes; Chaavi's refusal
/// shows here. Holding the header chooses another type; a swipe down cancels. There is no Done.
struct NewItemSheet: View {
    let store: ChaaviStore

    /// Chaavi's shortest and longest generated passwords.
    private static let lengths = 12...64

    @Environment(\.dismiss) private var dismiss
    /// The type being made; nil while the tiles are up.
    @State private var type: String?
    @State private var name = ""
    @State private var website = ""
    @State private var username = ""
    @State private var password = ""
    @State private var showing = false
    @State private var length = 20
    @State private var symbols = true
    @State private var totp = ""
    @State private var values: [String: String] = [:]
    @State private var folderId: String?
    @State private var favorite = false
    @State private var notes = ""
    @State private var generating = false
    @State private var saving = false
    @State private var problem: String?
    @State private var saved = 0
    @State private var made = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                if let type { form(type) } else { picker }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x6)
            .padding(.bottom, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .popoverPresentation()
        .tint(.sageDeep)
        .sensoryFeedback(.done, trigger: saved)
        .sensoryFeedback(.arrive, trigger: made)
    }

    /// The types Chaavi makes, as tiles two to a row.
    private var picker: some View {
        VStack(spacing: Spacing.x3) {
            PopoverHeader(symbol: "plus", title: "New item")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.x2), GridItem(.flexible(), spacing: Spacing.x2)], spacing: Spacing.x2) {
                ForEach(NewItemField.types, id: \.self) { kind in
                    Button { choose(kind) } label: {
                        HStack(spacing: Spacing.x3) {
                            ChaaviTypeTile(type: kind)
                            Text(ChaaviItem.kindName(kind)).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(Spacing.x3)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .background(.thinMaterial, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5) }
                        .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func form(_ type: String) -> some View {
        HoldCell(menu: [[HoldItem(title: "Choose another type", symbol: "square.grid.2x2") { choose(nil) }]]) {
            PopoverHeader(symbol: ChaaviTypeIcon.symbol(type), title: "New \(ChaaviItem.kindName(type).lowercased())")
        }
        PopoverCard { NewItemFieldRow(label: "Name", value: $name, problem: name.count > 200 ? "At most 200 characters." : nil) }
        switch type {
        case "login":
            PopoverCard {
                NewItemFieldRow(label: "Website", value: $website, input: .url)
                Hairline()
                NewItemFieldRow(label: "Username or email", value: $username, input: .email)
            }
            passwordCard
            PopoverCard { NewItemFieldRow(label: "One-time code key", value: $totp, input: .multiline) }
        case "note":
            PopoverCard(title: "Note") {
                TextField("What to keep safe", text: $notes, axis: .vertical).lineLimit(6...14).padding(.vertical, Spacing.x3)
            }
        default:
            let fields = NewItemField.fields(of: type)
            PopoverCard {
                ForEach(fields) { field in
                    let value = Binding { values[field.key, default: ""] } set: { values[field.key] = $0 }
                    NewItemFieldRow(label: field.label, value: value, secret: field.secret, input: field.input, problem: field.problem(value.wrappedValue.trimmed, type: type))
                    if field.key != fields.last?.key { Hairline() }
                }
            }
        }
        PopoverCard {
            Picker("Folder", selection: $folderId) {
                Text("None").tag(String?.none)
                ForEach(store.folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { folder in
                    Text(folder.name).tag(String?.some(folder.id))
                }
            }
            .frame(minHeight: 44)
            Hairline()
            Toggle("Favorite", isOn: $favorite).frame(minHeight: 44)
        }
        if type != "note" {
            PopoverCard(title: "Notes") {
                TextField("Anything else", text: $notes, axis: .vertical).lineLimit(2...6).padding(.vertical, Spacing.x3)
            }
        }
        if let problem { ProblemLabel(problem) }
        Button(action: save) {
            Group { if saving { ProgressView() } else { Text("Save").fontWeight(.semibold) } }.frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(!ready(type))
    }

    /// The password: shown in full or as dots, made again on a tap, sized by the stepper and with or without symbols, each
    /// change making a new one.
    private var passwordCard: some View {
        PopoverCard(title: "Password", count: password.isEmpty ? nil : "\(password.count) characters") {
            HStack(spacing: Spacing.x3) {
                Group {
                    if showing { TextField("Password", text: $password) } else { SecureField("Password", text: $password) }
                }
                .font(.body.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                Button { showing.toggle() } label: { Image(systemName: showing ? "eye.slash" : "eye") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showing ? "Hide password" : "Show password")
                Button { Task { await generate() } } label: {
                    if generating { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                }
                .buttonStyle(.plain)
                .disabled(generating)
                .accessibilityLabel("Make another password")
            }
            .foregroundStyle(.sageDeep)
            .frame(minHeight: 44)
            Hairline()
            Stepper(value: $length, in: Self.lengths, step: 2) {
                LabeledContent("Length") { Text("\(length)").monospacedDigit().contentTransition(.numericText()) }
            }
            .frame(minHeight: 44)
            .onChange(of: length) { Task { await generate() } }
            Hairline()
            Toggle("Symbols", isOn: $symbols)
                .frame(minHeight: 44)
                .onChange(of: symbols) { Task { await generate() } }
        }
    }

    /// Whether the form can be saved: a name, no field Chaavi would refuse, and what the type cannot be without (a login's
    /// password, a note's text).
    private func ready(_ type: String) -> Bool {
        guard !name.trimmed.isEmpty, name.count <= 200, !saving else { return false }
        switch type {
        case "login": return !password.isEmpty
        case "note": return !notes.trimmed.isEmpty
        default: return NewItemField.fields(of: type).allSatisfy { $0.problem(values[$0.key, default: ""].trimmed, type: type) == nil }
        }
    }

    /// Opens `kind`'s form (a login asks Chaavi for a password at once), or the tiles again.
    private func choose(_ kind: String?) {
        type = kind
        problem = nil
        if kind == "login", password.isEmpty { Task { await generate() } }
    }

    /// Asks Chaavi for a new password at the chosen length and mix.
    private func generate() async {
        generating = true
        defer { generating = false }
        do {
            password = try await store.generate(length: length, symbols: symbols)
            made += 1
            problem = nil
        } catch is CancellationError {
            return
        } catch {
            problem = "Couldn't make a password: \(error.localizedDescription)"
        }
    }

    private func save() {
        guard let type else { return }
        var item = ChaaviNewItem(type: type, name: name.trimmed)
        item.folderId = folderId
        item.favorite = favorite ? true : nil
        item.notes = notes.trimmed.isEmpty ? nil : notes.trimmed
        switch type {
        case "login":
            item.login = ChaaviNewItem.Login(
                username: username.trimmed.isEmpty ? nil : username.trimmed,
                password: password,
                totp: totp.trimmed.isEmpty ? nil : totp.trimmed,
                uris: website.trimmed.isEmpty ? nil : [ChaaviNewItem.Uri(uri: website.trimmed)]
            )
        case "note":
            break
        default:
            item.fields = values.mapValues(\.trimmed)
        }
        saving = true
        problem = nil
        Task {
            defer { saving = false }
            do {
                try await store.create(item)
                saved += 1
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

private extension String {
    /// The string without leading or trailing whitespace.
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

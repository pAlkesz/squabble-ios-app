import FactoryKit
import PhotosUI
import SwiftUI

/// The `+` sheet on home: a picture, a name (or a preset) and a currency. People are added
/// once the squabble exists, except from a person's page, where they're in it from the start
/// and the sheet shows them. Without a photo, creating works offline; a photo has to be
/// uploaded first.
struct NewSquabbleView: View {
    let onCreate: (String) -> Void

    @Injected(\.connectivityMonitor) private var connectivity
    @Injected(\.squabbleCreatedSound) private var createdSound
    @Environment(GroupsStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @State private var draft: NewSquabbleDraft
    /// What the sheet opened with, so it can tell whether anything would be lost.
    @State private var original: NewSquabbleDraft
    @State private var isConfirmingDiscard = false
    @State private var photoPreview: CGImage?
    @State private var path: [Page] = []
    @State private var isShowingLibrary = false
    @State private var isShowingCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isPreparingPhoto = false
    @State private var isCreating = false
    @State private var isOnline = true
    @State private var failure: String?
    @FocusState private var isNameFocused: Bool

    private static var pageBackground: some View { Color.backdropDeep.ignoresSafeArea() }

    private enum Page: Hashable {
        case currency
        case drawing
    }

    /// `name` starts the field filled in, as a person's "Squabble with them" does; it counts as
    /// what the sheet opened with, so closing it straight away asks nothing. `companion` is that
    /// person, a member from the start.
    init(creator: UserProfile, currencyCode: String, name: String = "", companion: Person? = nil, onCreate: @escaping (String) -> Void) {
        self.onCreate = onCreate
        let member = companion.map { GroupMember(id: $0.id, displayName: $0.displayName, handle: $0.handle, avatar: $0.avatar) }
        var draft = NewSquabbleDraft(creator: creator, currencyCode: currencyCode, companion: member)
        draft.setName(name)
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack(path: $path) {
            form
                .background { Self.pageBackground }
                .navigationDestination(for: Page.self) { page in
                    Group {
                        switch page {
                        case .currency:
                            SquabbleCurrencyPicker(selection: $draft.currencyCode)
                        case .drawing:
                            SquabbleDrawingPicker(artwork: draft.artwork, background: $draft.background) { artwork in
                                draft.setArtwork(artwork)
                                photoPreview = nil
                            }
                        }
                    }
                    // Pushed pages don't show the sheet's presentation background through, so
                    // every page paints the same one itself.
                    .background { Self.pageBackground }
                }
        }
        .photosPicker(isPresented: $isShowingLibrary, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await loadPicked(item) }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker { jpeg in
                isShowingCamera = false
                guard let jpeg else { return }
                Task { await setPhoto(jpeg) }
            }
            .ignoresSafeArea()
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure ?? "")
        }
        .task { await createdSound.prepare() }
        .task {
            for await isOnline in connectivity.updates() {
                self.isOnline = isOnline
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: 28) {
                imageMenu
                    .padding(.top, 8)
                nameSection
                if let companion = draft.companion {
                    membersRow(with: companion)
                }
                currencyRow
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar (and here above the button); iOS 27 no longer
        // defaults to it.
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.white)
        .tint(Color.accent)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .cancel) {
                    if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                }
                .confirmationDialog(
                    Text("Discard this squabble?", comment: "Create squabble: title of the prompt when cancelling with something entered."),
                    isPresented: $isConfirmingDiscard,
                    titleVisibility: .visible
                ) {
                    Button(role: .destructive) {
                        dismiss()
                    } label: {
                        Text("Discard", comment: "Create squabble: button in the cancel prompt that throws the entries away.")
                    }
                    Button(role: .cancel) {} label: {
                        Text("Keep editing", comment: "Create squabble: button in the cancel prompt that goes back to the sheet.")
                    }
                } message: {
                    Text("Peace wins this round. Everything you entered goes.", comment: "Create squabble: message in the cancel prompt.")
                }
            }
        }
        .safeAreaBar(edge: .bottom) { createButton }
        // Keyboard and scrolling make an accidental swipe-down easy, so once something's
        // entered only the cancel button closes the sheet.
        .interactiveDismissDisabled(isCreating || hasChanges)
    }

    private var hasChanges: Bool {
        draft != original
    }

    /// A nod to the song; the same white capsule as onboarding's Continue.
    private var createButton: some View {
        Button {
            Task { await create() }
        } label: {
            if isCreating {
                ProgressView().tint(.backdropDeep)
            } else {
                Text("Squabble Up", comment: "Create squabble: the button that creates it. A nod to the song title; keep it as is if there's no punchier local equivalent.")
            }
        }
        .buttonStyle(.squabblePrimary)
        .disabled(!draft.canCreate || isPreparingPhoto || isCreating)
        .padding(.horizontal, 24)
        .padding(.top, 16)
        // Keeps clear air between the button and the keyboard when it's up.
        .padding(.bottom, 20)
        .frame(maxWidth: 560)
    }

    // MARK: - Picture

    private var imageMenu: some View {
        SquabblePictureMenu(
            content: previewContent,
            hasPhoto: draft.photoJPEG != nil,
            isPreparing: isPreparingPhoto,
            onLibrary: { isShowingLibrary = true },
            onCamera: { isShowingCamera = true },
            onDrawing: { push(.drawing) },
            onRemovePhoto: {
                draft.removePhoto()
                photoPreview = nil
            }
        )
        .disabled(isPreparingPhoto || isCreating)
    }

    private var previewContent: SquabbleImageView.Content {
        if let photoPreview { return .local(photoPreview) }
        return .image(draft.drawing)
    }

    // MARK: - Name

    private var nameSection: some View {
        SquabbleNameField(
            name: draft.name,
            selectedPreset: draft.selectedPreset,
            onChange: { draft.setName($0) },
            onChoose: { draft.choose($0) },
            isFocused: $isNameFocused
        )
    }

    private var title: Text {
        if let companion = draft.companion {
            Text("Squabble with \(Self.firstName(companion.displayName))", comment: "Create squabble sheet: title when made from a person's page; their first name.")
        } else {
            Text("Create squabble", comment: "Create squabble sheet: title.")
        }
    }

    private static func firstName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    // MARK: - Members

    /// Laid out like the currency row, so it reads as part of the new squabble: who's in it
    /// from the start.
    private func membersRow(with companion: GroupMember) -> some View {
        let name = Self.firstName(companion.displayName)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                HStack(spacing: -14) {
                    AvatarView(draft.creator.avatar, size: 44)
                    AvatarView(companion.avatar, size: 44)
                        .overlay { Circle().stroke(Color.backdropDeep, lineWidth: 3) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Members", comment: "Create squabble: label on the members row, shown when made from a person's page.")
                        .font(.body.weight(.semibold))
                    Text("You & \(name)", comment: "Create squabble: who's in the new squabble from the start; the person's first name.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .accessibilityElement(children: .combine)
            Label {
                Text("\(name) is in from the start, no invitation needed. You've squabbled before.", comment: "Create squabble: note under the members row; the person's first name.")
            } icon: {
                Image(systemName: "person.crop.circle.badge.checkmark")
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Currency

    private var currencyRow: some View {
        let option = CurrencyOption(code: draft.currencyCode)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                push(.currency)
            } label: {
                HStack(spacing: 14) {
                    CurrencyFlag(option: option, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Squabble currency", comment: "Create squabble: label on the currency row.")
                            .font(.body.weight(.semibold))
                        Text(verbatim: "\(option.code) · \(option.name)")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text("Change", comment: "Create squabble: button on the currency row that opens the currency list.")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.white.opacity(0.12), in: .capsule)
                }
                .padding(16)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Inset like a grouped list's section footer, as on the payment details page.
            Label {
                Text("Everyone's balance shows up in this currency.", comment: "Create squabble: note under the currency row.")
            } icon: {
                Image(systemName: "info.circle")
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Actions

    /// Drops the keyboard first: left up across a push, it comes back over the create
    /// button instead of under it.
    private func push(_ page: Page) {
        isNameFocused = false
        path.append(page)
    }

    private func loadPicked(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw ProfileError.invalidImage }
            await setPhoto(data)
        } catch {
            failure = error.localizedDescription
        }
    }

    private func setPhoto(_ data: Data) async {
        isPreparingPhoto = true
        defer { isPreparingPhoto = false }
        guard let (jpeg, preview) = await SquabblePhoto.prepare(data) else {
            failure = ProfileError.invalidImage.localizedDescription
            return
        }
        draft.setPhoto(jpeg)
        photoPreview = preview
    }

    private func create() async {
        guard !isCreating else { return }
        if draft.photoJPEG != nil, !isOnline {
            failure = GroupError.photoNeedsInternet.localizedDescription
            return
        }
        isCreating = true
        defer { isCreating = false }
        do {
            let id = try await groups.create(draft)
            Task { await createdSound.play() }
            dismiss()
            onCreate(id)
        } catch {
            AppLog.error(error, "Squabble creation failed")
            failure = error.localizedDescription
        }
    }
}

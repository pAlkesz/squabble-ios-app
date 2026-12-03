import FactoryKit
import PhotosUI
import SwiftUI

/// The Edit tile on a squabble's info page: its name and picture, as on creation. Any member
/// can. Without a new photo, saving works offline; a new photo is uploaded first.
struct SquabbleEditView: View {
    let group: SquabbleGroup

    @Injected(\.connectivityMonitor) private var connectivity
    @Environment(GroupsStore.self) private var groups
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SquabbleDetailsDraft
    @State private var original: SquabbleDetailsDraft
    @State private var isConfirmingDiscard = false
    @State private var photoPreview: CGImage?
    @State private var isPickingDrawing = false
    @State private var isShowingLibrary = false
    @State private var isShowingCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isPreparingPhoto = false
    @State private var isSaving = false
    @State private var isOnline = true
    @State private var failure: String?
    @FocusState private var isNameFocused: Bool

    private static var pageBackground: some View { Color.backdropDeep.ignoresSafeArea() }

    init(group: SquabbleGroup) {
        self.group = group
        let draft = SquabbleDetailsDraft(group: group)
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            form
                .background { Self.pageBackground }
                .navigationDestination(isPresented: $isPickingDrawing) {
                    SquabbleDrawingPicker(artwork: draft.artwork, background: $draft.background) { artwork in
                        draft.setArtwork(artwork)
                        photoPreview = nil
                    }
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
        .task {
            for await isOnline in connectivity.updates() {
                self.isOnline = isOnline
            }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: 28) {
                SquabblePictureMenu(
                    content: previewContent,
                    hasPhoto: draft.hasPhoto,
                    isPreparing: isPreparingPhoto,
                    onLibrary: { isShowingLibrary = true },
                    onCamera: { isShowingCamera = true },
                    onDrawing: {
                        isNameFocused = false
                        isPickingDrawing = true
                    },
                    onRemovePhoto: {
                        draft.removePhoto()
                        photoPreview = nil
                    }
                )
                .disabled(isPreparingPhoto || isSaving)
                .padding(.top, 8)
                SquabbleNameField(
                    name: draft.name,
                    selectedPreset: draft.selectedPreset,
                    onChange: { draft.setName($0) },
                    onChoose: { draft.choose($0) },
                    isFocused: $isNameFocused
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.white)
        .tint(Color.accent)
        .navigationTitle(Text("Edit squabble", comment: "Edit squabble sheet: title."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .cancel) {
                    if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                }
                .confirmationDialog(
                    Text("Discard your changes?", comment: "Edit squabble: title of the prompt when cancelling with changes made."),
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
                }
            }
        }
        .safeAreaBar(edge: .bottom) { saveButton }
        .interactiveDismissDisabled(isSaving || hasChanges)
    }

    private var hasChanges: Bool {
        draft != original
    }

    private var previewContent: SquabbleImageView.Content {
        if let photoPreview { return .local(photoPreview) }
        return .image(draft.image)
    }

    private var saveButton: some View {
        Button {
            Task { await save() }
        } label: {
            if isSaving {
                ProgressView().tint(.backdropDeep)
            } else {
                Text("Save", comment: "Edit squabble: the button that saves the name and picture.")
            }
        }
        .buttonStyle(.squabblePrimary)
        .disabled(draft.validName == nil || !hasChanges || isPreparingPhoto || isSaving)
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: 560)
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

    private func save() async {
        guard !isSaving else { return }
        if draft.photoJPEG != nil, !isOnline {
            failure = GroupError.newPhotoNeedsInternet.localizedDescription
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await groups.saveDetails(draft, of: group)
            dismiss()
        } catch {
            AppLog.error(error, "Squabble edit failed")
            failure = error.localizedDescription
        }
    }
}

import AuthenticationServices
import FactoryKit
import PhotosUI
import SwiftUI

/// The profile and account screen, pushed from the home avatar like any other page, so the
/// photo picker and payment editor open as a single sheet instead of one on top of another.
/// Its editing pages (`AccountPage`) are pushed on the same stack; home registers them and
/// gives every page its backdrop. The profile shows as a `MembershipCard`; tapping its photo
/// opens a menu: after onboarding the only avatar change is to upload a photo or remove it.
struct AccountView: View {
    @Environment(AuthSession.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @Environment(GroupsStore.self) private var groups
    @Environment(\.showAccountPage) private var showAccountPage
    @State private var isShowingLibrary = false
    @State private var isShowingCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isUpdatingAvatar = false
    @State private var isConfirmingDelete = false
    @State private var isReauthenticating = false
    @State private var isDeleting = false
    @State private var failure: AccountFailure?
    @State private var paymentMethods: [PaymentMethod] = []
    @Injected(\.profileRepository) private var profiles

    var body: some View {
        root
            // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
            .scrollEdgeEffectStyle(.soft, for: .top)
            .navigationTitle(Text("Membership", comment: "Account screen: inline navigation title above the membership card."))
            .navigationBarTitleDisplayMode(.inline)
            .task(id: session.user?.id) { await observePaymentMethods() }
            .foregroundStyle(.white)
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
        .sheet(isPresented: $isReauthenticating) {
            DeleteAccountSheet(isDeleting: isDeleting, onConfirm: deleteAccount)
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            presenting: failure
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
    }

    private var root: some View {
        ScrollView {
            VStack(spacing: 28) {
                if let profile = session.profile {
                    header(for: profile)
                    settings(for: profile)
                }
                if !groups.archivedGroups.isEmpty {
                    archive
                }
                accountActions
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Header

    private func header(for profile: UserProfile) -> some View {
        MembershipCard(profile: profile, paymentMethod: paymentMethods.first) {
            avatarMenu(for: profile)
        }
        // Inset from the rows below, so it reads as a card lying on the page.
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private func avatarMenu(for profile: UserProfile) -> some View {
        Menu {
            Button("Choose from library", systemImage: "photo.on.rectangle") {
                isShowingLibrary = true
            }
            if CameraPicker.isAvailable {
                Button("Take a photo", systemImage: "camera") {
                    isShowingCamera = true
                }
            }
            if profile.avatar.photoPath != nil {
                Button("Remove photo", systemImage: "trash", role: .destructive) {
                    ProfileEditor().removePhoto(from: profile)
                }
            }
        } label: {
            AvatarView(profile.avatar, size: 88, cornerRadius: 12)
                .overlay {
                    if isUpdatingAvatar {
                        RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.35))
                        ProgressView().tint(.white)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(isUpdatingAvatar)
        // On the menu, not in its label: the menu morphs its label clipped to the label's
        // bounds, which cut the overhanging badge for a frame on every open and close.
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "camera.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.receiptInk, in: .circle)
                .offset(x: 6, y: 6)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(Text("Change photo", comment: "Account screen: accessibility label of the avatar menu."))
    }

    // MARK: - Rows

    private func settings(for profile: UserProfile) -> some View {
        VStack(spacing: 0) {
            link("Display name", systemImage: "person.text.rectangle", to: .displayName) {
                Text(verbatim: profile.displayName)
            }
            divider
            link("Payment details", systemImage: "banknote", to: .paymentDetails)
            divider
            link("Default currency", systemImage: "dollarsign.arrow.circlepath", to: .homeCurrency) {
                Text(verbatim: preferences.homeCurrencyCode)
            }
        }
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    /// Only while there are some: archiving says this is where they go.
    private var archive: some View {
        link("Archived squabbles", systemImage: "archivebox", to: .archivedSquabbles) {
            Text(groups.archivedGroups.count, format: .number)
        }
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private var accountActions: some View {
        VStack(spacing: 0) {
            row("Sign out", systemImage: "rectangle.portrait.and.arrow.right", action: signOut)
            divider
            row("Delete account", systemImage: "trash", role: .destructive) {
                isConfirmingDelete = true
            }
            // On the row, not the page: iOS 26+ shows the dialog as a popover growing out
            // of the view it's attached to.
            .confirmationDialog("Delete your account?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Continue", role: .destructive) { isReauthenticating = true }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This wipes your account and everything in it. Your friends will still owe you money — that part's between you and them.")
            }
        }
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private var divider: some View {
        Divider()
            .overlay(.white.opacity(0.12))
            .padding(.leading, 52)
    }

    private func link(
        _ title: LocalizedStringKey,
        systemImage: String,
        to page: AccountPage,
        @ViewBuilder value: () -> some View = { EmptyView() }
    ) -> some View {
        Button {
            showAccountPage(page)
        } label: {
            HStack(spacing: 12) {
                Label(title, systemImage: systemImage)
                    .labelStyle(AccountRowLabelStyle())
                    .layoutPriority(1)
                Spacer(minLength: 0)
                value()
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func row(
        _ title: LocalizedStringKey,
        systemImage: String,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(AccountRowLabelStyle())
                .foregroundStyle(role == .destructive ? Color.red : .white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(minHeight: 54)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// For the card only; a failure just leaves the joke line in its place.
    private func observePaymentMethods() async {
        guard let uid = session.user?.id else { return }
        do {
            for try await methods in profiles.paymentMethodChanges(for: uid) {
                paymentMethods = methods
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Payment methods listener failed")
        }
    }

    // MARK: - Avatar

    private func loadPicked(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw ProfileError.invalidImage }
            await setPhoto(data)
        } catch {
            failure = AccountFailure(message: error.localizedDescription)
        }
    }

    private func setPhoto(_ data: Data) async {
        guard let profile = session.profile else { return }
        isUpdatingAvatar = true
        defer { isUpdatingAvatar = false }
        // Shrinks and crops off the main thread; a camera or library original can be huge.
        let jpeg = await Task.detached(priority: .userInitiated) {
            AvatarImageProcessor.squareJPEG(from: data)
        }.value
        do {
            guard let jpeg else { throw ProfileError.invalidImage }
            try await ProfileEditor().setPhoto(jpeg, on: profile)
        } catch {
            AppLog.error(error, "Avatar photo change failed")
            failure = AccountFailure(message: error.localizedDescription)
        }
    }

    // MARK: - Account

    private func signOut() {
        do {
            try session.signOut()
        } catch {
            failure = AccountFailure(message: error.localizedDescription)
        }
    }

    private func deleteAccount(_ result: Result<AppleSignInResult, Error>) {
        Task {
            isDeleting = true
            defer { isDeleting = false }
            do {
                try await session.deleteAccount(confirmingWith: result.get())
                isReauthenticating = false
            } catch {
                isReauthenticating = false
                failure = AccountFailure(message: error.localizedDescription)
            }
        }
    }
}

private struct AccountRowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.icon
                .font(.body.weight(.medium))
                .frame(width: 22)
            configuration.title
        }
    }
}

private struct AccountFailure: Identifiable {
    let id = UUID()
    let message: String
}

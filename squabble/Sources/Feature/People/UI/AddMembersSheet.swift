import FactoryKit
import SwiftUI
import UIKit

/// Adds people to a squabble (docs/specs/groups.md, "Adding people"), opened from + on the
/// members page and laid out like Revolut's: the title and a line under it, a search field,
/// the invite link to show, copy or share, then the user's People list and an exact handle
/// lookup for anyone else. People on the list go straight in; someone found by handle gets an
/// invitation.
struct AddMembersSheet: View {
    let groupID: String

    @Environment(GroupsStore.self) private var groups
    @Environment(PeopleStore.self) private var people
    @Environment(AuthSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Injected(\.inviteRepository) private var invites
    @Injected(\.profileRepository) private var profiles
    @State private var query = ""
    @State private var lookup = Lookup.idle
    /// Members when the sheet opened: anyone added since stays on the list, marked Added.
    @State private var startingMembers: Set<String>?
    @State private var adding: Set<String> = []
    @State private var added: Set<String> = []
    @State private var isShowingQRCode = false
    @State private var fetchedCode: String?
    @State private var failure: String?
    @State private var toast: SquabbleToast?

    private enum Lookup: Equatable {
        case idle
        case searching
        case found(UserProfile)
        case nobody(Handle)
        case failed
    }

    var body: some View {
        NavigationStack {
            Group {
                if let group = groups.group(id: groupID) {
                    content(group)
                }
            }
            .navigationTitle(Text("Add members", comment: "Add members sheet: title, and the members page's + button for VoiceOver."))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .foregroundStyle(.white)
        .presentationBackground(Color.backdropDeep)
        .onAppear {
            if startingMembers == nil, let group = groups.group(id: groupID) {
                startingMembers = Set(group.memberIds)
            }
        }
        .task(id: handleToLookUp) { await lookUp(handleToLookUp) }
        .task {
            guard groups.group(id: groupID)?.inviteCode == nil else { return }
            fetchedCode = try? await invites.inviteCode(for: groupID)
        }
        .sheet(isPresented: $isShowingQRCode) {
            SquabbleInviteSheet(groupID: groupID)
        }
        .squabbleToast($toast)
        .alert(
            Text("Couldn't add them", comment: "Add people sheet: title of the alert when adding someone failed."),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: failure ?? "")
        }
    }

    private var handleToLookUp: Handle? {
        PeopleSearch.handleToLookUp(query, in: people.people)
    }

    private func content(_ group: SquabbleGroup) -> some View {
        let candidates = PeopleSearch.filter(people.people, query: query)
            .filter { !(startingMembers ?? Set(group.memberIds)).contains($0.id) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Invite anyone, even if they're not on Squabble yet", comment: "Add people sheet: under the title.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                    SquabbleSearchField(
                        text: $query,
                        prompt: Text("Name or @handle", comment: "Add people sheet: placeholder of the search field.")
                    )
                }
                if handleToLookUp != nil {
                    card { lookupRow(group) }
                }
                // Searching is about finding someone; the link is for when you're not.
                if query.isEmpty {
                    shareSection(group)
                }
                // While a handle is being looked up, "nobody by that name" only gets in the way.
                if !(candidates.isEmpty && handleToLookUp != nil) {
                    peopleSection(candidates, in: group)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private func card(@ViewBuilder rows: () -> some View) -> some View {
        VStack(spacing: 0) {
            rows()
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private func section(_ title: Text, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SquabbleSectionHeader(title)
            card(rows: rows)
        }
    }

    /// Show QR, Copy link and Share, as round buttons in one row, like Revolut's.
    private func shareSection(_ group: SquabbleGroup) -> some View {
        let url = (group.inviteCode ?? fetchedCode).flatMap(InviteLink.url(code:))
        return section(Text("Share with anyone", comment: "Add people sheet: header above the invite link's QR, copy and share buttons.")) {
            HStack(alignment: .top, spacing: 8) {
                shareButton(Text("Show QR", comment: "Add people sheet: opens the invite QR code."), systemImage: "qrcode") {
                    isShowingQRCode = true
                }
                shareButton(Text("Copy link", comment: "Add people sheet: copies the invite link."), systemImage: "link") {
                    guard let url else { return }
                    // SwiftUI has no pasteboard API of its own.
                    UIPasteboard.general.url = url
                    toast = .copied
                }
                .disabled(url == nil)
                Group {
                    if let url {
                        ShareLink(
                            item: url,
                            subject: Text(verbatim: group.name),
                            message: Text("Join “\(group.name)” on Squabble. Bring your wallet.", comment: "Invite share sheet: the message that goes with the link; the squabble's name.")
                        ) {
                            shareLabel(Text("Share", comment: "Add people sheet: opens the share sheet with the invite link."), systemImage: "square.and.arrow.up")
                        }
                    } else {
                        shareLabel(Text("Share", comment: "Add people sheet: opens the share sheet with the invite link."), systemImage: "square.and.arrow.up")
                            .opacity(0.4)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
        }
    }

    private func shareButton(_ title: Text, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            shareLabel(title, systemImage: systemImage)
        }
        .buttonStyle(.plain)
    }

    private func shareLabel(_ title: Text, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3.weight(.medium))
                .frame(width: 52, height: 52)
                .background(.white.opacity(0.12), in: .circle)
            title
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func peopleSection(_ candidates: [Person], in group: SquabbleGroup) -> some View {
        section(Text("People you've squabbled with", comment: "Add people sheet: header above the user's People list.")) {
            if candidates.isEmpty {
                message(
                    query.isEmpty
                        ? String(localized: "Nobody yet. Find someone by their @handle, or share the link.", comment: "Add people sheet: the People list is empty.")
                        : String(localized: "Nobody by that name. Try their exact @handle.", comment: "Add people sheet: the search matched nobody on the People list.")
                )
            } else {
                ForEach(candidates) { person in
                    row(
                        id: person.id,
                        name: person.displayName,
                        handle: person.handle,
                        avatar: person.avatar,
                        isKnown: true,
                        in: group
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func lookupRow(_ group: SquabbleGroup) -> some View {
        switch lookup {
        case .idle, .searching:
            ProgressView()
                .tint(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.vertical, 12)
        case .found(let profile):
            row(id: profile.id, name: profile.displayName, handle: profile.handle, avatar: profile.avatar, isKnown: false, in: group)
        case .nobody(let handle):
            message(String(localized: "Nobody goes by \(handle.description). Check the spelling, or send them the link.", comment: "Add people sheet: no user holds the handle typed; the handle with its @."))
        case .failed:
            message(String(localized: "Couldn't look that up. Handles need an internet connection.", comment: "Add people sheet: the handle lookup failed, usually offline."))
        }
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.6))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
    }

    /// `isKnown`: on the People list, so adding puts them straight in rather than inviting.
    private func row(id: String, name: String, handle: Handle?, avatar: Avatar, isKnown: Bool, in group: SquabbleGroup) -> some View {
        HStack(spacing: 14) {
            AvatarView(avatar, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                if let handle {
                    Text(verbatim: handle.description)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing(for: id, isKnown: isKnown, in: group)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func trailing(for uid: String, isKnown: Bool, in group: SquabbleGroup) -> some View {
        if uid == session.user?.id {
            status(Text("That's you", comment: "Add people sheet: the handle looked up is the user's own."))
        } else if group.isMember(uid) || added.contains(uid) {
            status(Text("Added", comment: "Add people sheet: the person is now in the squabble."), systemImage: "checkmark")
        } else if group.invited[uid] != nil {
            status(Text("Invited", comment: "Add people sheet: the person has an open invitation to the squabble."), systemImage: "envelope")
        } else if adding.contains(uid) {
            ProgressView().tint(.white)
        } else {
            Button {
                Task { await add(uid, to: group) }
            } label: {
                Group {
                    if isKnown {
                        Text("Add", comment: "Add people sheet: button that adds someone from the People list to the squabble.")
                    } else {
                        Text("Invite", comment: "Add people sheet: button that invites someone found by handle, who then accepts or declines.")
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.backdropDeep)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.white, in: .capsule)
            }
            .buttonStyle(.plain)
        }
    }

    private func status(_ title: Text, systemImage: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            title
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white.opacity(0.6))
    }

    private func add(_ uid: String, to group: SquabbleGroup) async {
        adding.insert(uid)
        defer { adding.remove(uid) }
        do {
            if try await invites.addMember(uid, to: group.id) == .added {
                added.insert(uid)
            }
            // An invitation shows up through the group's own listener.
        } catch {
            failure = error.localizedDescription
        }
    }

    /// Waits for the typing to settle before asking the server.
    private func lookUp(_ handle: Handle?) async {
        guard let handle else {
            lookup = .idle
            return
        }
        lookup = .searching
        do {
            try await Task.sleep(for: .milliseconds(400))
            let profile = try await profiles.profile(forHandle: handle)
            guard !Task.isCancelled else { return }
            lookup = profile.map(Lookup.found) ?? .nobody(handle)
        } catch {
            guard !Task.isCancelled else { return }
            lookup = .failed
        }
    }
}

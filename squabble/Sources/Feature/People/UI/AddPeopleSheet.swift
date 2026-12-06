import FactoryKit
import SwiftUI

/// Adds people to a squabble (docs/specs/groups.md, "Adding people"): the user's People list,
/// searchable, an exact handle lookup for anyone else, and the invite link at the bottom.
/// People on the list go straight in; someone found by handle gets an invitation.
struct AddPeopleSheet: View {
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
    @State private var isShowingLink = false
    @State private var failure: String?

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
                    list(group)
                }
            }
            .navigationTitle(Text("Add people", comment: "Add people sheet: title."))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .foregroundStyle(.white)
        .presentationBackground { ProfileBackdrop() }
        .onAppear {
            if startingMembers == nil, let group = groups.group(id: groupID) {
                startingMembers = Set(group.memberIds)
            }
        }
        .task(id: handleToLookUp) { await lookUp(handleToLookUp) }
        .sheet(isPresented: $isShowingLink) {
            SquabbleInviteSheet(groupID: groupID)
        }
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

    private func list(_ group: SquabbleGroup) -> some View {
        let candidates = PeopleSearch.filter(people.people, query: query)
            .filter { !(startingMembers ?? Set(group.memberIds)).contains($0.id) }
        return List {
            if handleToLookUp != nil {
                Section {
                    lookupRow(group)
                }
            }
            // While a handle is being looked up, "nobody by that name" only gets in the way.
            if !(candidates.isEmpty && handleToLookUp != nil) {
                peopleSection(candidates, in: group)
            }
            Section {
                Button {
                    isShowingLink = true
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "qrcode")
                            .font(.callout.weight(.medium))
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.1), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Invite with a link", comment: "Add people sheet: row that opens the invite link and QR code.")
                                .font(.body.weight(.semibold))
                            Text("For anyone not on Squabble yet", comment: "Add people sheet: under 'Invite with a link'.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.white.opacity(0.08))
            }
        }
        .scrollContentBackground(.hidden)
        // As in the currency pickers: cancelling the search animates the list's update inside
        // UIKit's cancel animation unless its updates never animate.
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text("Name or @handle", comment: "Add people sheet: placeholder of the search field.")
        )
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }

    private func peopleSection(_ candidates: [Person], in group: SquabbleGroup) -> some View {
        Section {
            if candidates.isEmpty {
                emptyPeople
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
        } header: {
            Text("People you've squabbled with", comment: "Add people sheet: header above the user's People list.")
        }
    }

    private var emptyPeople: some View {
        Text(verbatim:
            query.isEmpty
                ? String(localized: "Nobody yet. Find someone by their @handle, or send them the link.", comment: "Add people sheet: the People list is empty.")
                : String(localized: "Nobody by that name. Try their exact @handle.", comment: "Add people sheet: the search matched nobody on the People list.")
        )
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.6))
        .listRowBackground(Color.white.opacity(0.08))
    }

    @ViewBuilder
    private func lookupRow(_ group: SquabbleGroup) -> some View {
        switch lookup {
        case .idle, .searching:
            HStack {
                Spacer()
                ProgressView().tint(.white)
                Spacer()
            }
            .listRowBackground(Color.white.opacity(0.08))
        case .found(let profile):
            row(id: profile.id, name: profile.displayName, handle: profile.handle, avatar: profile.avatar, isKnown: false, in: group)
        case .nobody(let handle):
            lookupMessage(String(localized: "Nobody goes by \(handle.description). Check the spelling, or send them the link.", comment: "Add people sheet: no user holds the handle typed; the handle with its @."))
        case .failed:
            lookupMessage(String(localized: "Couldn't look that up. Handles need an internet connection.", comment: "Add people sheet: the handle lookup failed, usually offline."))
        }
    }

    private func lookupMessage(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.6))
            .listRowBackground(Color.white.opacity(0.08))
    }

    /// `isKnown`: on the People list, so adding puts them straight in rather than inviting.
    private func row(id: String, name: String, handle: Handle?, avatar: Avatar, isKnown: Bool, in group: SquabbleGroup) -> some View {
        HStack(spacing: 14) {
            AvatarView(avatar, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                if let handle {
                    Text(verbatim: handle.description)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing(for: id, isKnown: isKnown, in: group)
        }
        .listRowBackground(Color.white.opacity(0.08))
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

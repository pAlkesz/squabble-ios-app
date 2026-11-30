import SwiftUI

/// Every squabble the user is in, most recently active first, laid out like Revolut's
/// conversation list: one card, big pictures, the date on the right. Pushed from home's tile.
/// Its `+` presents the create sheet from this page rather than from home: presented from home,
/// the zoom out of a pushed page's toolbar button only sometimes happened.
struct SquabbleListView: View {
    let currencyCode: String
    let onCreated: (String) -> Void

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @State private var isCreating = false
    @Namespace private var transitions

    private static let newSquabbleSource = "newSquabble"

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups.groups) { group in
                    NavigationLink(value: HomeRoute.squabble(id: group.id)) {
                        SquabbleRow(group: group, secondaryOpacity: 0.8)
                    }
                    .buttonStyle(.plain)
                    .transition(SquabbleRow.arrival)
                }
            }
            .animation(SquabbleRow.reorder, value: groups.groups.map(\.id))
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text("Squabbles", comment: "Home: title of the tile listing the user's squabbles."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // A styled label: toolbar buttons take the accent colour and ignore `.tint`.
                Button {
                    isCreating = true
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(.white)
                }
                .disabled(session.profile == nil)
                .accessibilityLabel("New squabble")
            }
            .matchedTransitionSource(id: Self.newSquabbleSource, in: transitions)
        }
        .sheet(isPresented: $isCreating) {
            if let profile = session.profile {
                NewSquabbleView(creator: profile, currencyCode: currencyCode, onCreate: onCreated)
                    .presentationBackground(Color.backdropDeep)
                    .tint(.white)
                    .navigationTransition(.zoom(sourceID: Self.newSquabbleSource, in: transitions))
            }
        }
    }
}

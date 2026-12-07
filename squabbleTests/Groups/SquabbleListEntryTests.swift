import Foundation
import Testing
@testable import squabble

struct SquabbleListEntryTests {
    private func group(_ id: String, at seconds: TimeInterval?) -> SquabbleGroup {
        SquabbleGroup(
            id: id, name: id, currencyCode: "EUR", createdBy: "pal",
            updatedAt: seconds.map { Date(timeIntervalSince1970: $0) }, memberIds: ["pal"], members: [:]
        )
    }

    private func invitation(_ id: String, at seconds: TimeInterval?) -> SquabbleInvitation {
        SquabbleInvitation(
            id: id, name: id, image: .default(for: id), invitedBy: "zoli", invitedByName: "Zoli",
            invitedAt: seconds.map { Date(timeIntervalSince1970: $0) }
        )
    }

    @Test func invitationsSortAmongSquabblesByWhenTheyArrived() {
        let entries = SquabbleListEntry.merging(
            [group("old", at: 1), group("busy", at: 30)],
            [invitation("new", at: 20), invitation("sent", at: nil)]
        )
        #expect(entries.map(\.id) == ["invitation-sent", "group-busy", "invitation-new", "group-old"])
    }

    @Test func anInvitationToASquabbleAlreadyJoinedIsLeftOut() {
        let entries = SquabbleListEntry.merging([group("flat", at: 1)], [invitation("flat", at: 2)])
        #expect(entries.map(\.id) == ["group-flat"])
    }
}

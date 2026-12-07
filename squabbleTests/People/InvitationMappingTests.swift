import Foundation
import Testing
@testable import squabble

struct InvitationMappingTests {
    @Test func aPersonOnTheListIsRead() {
        let shared = Date(timeIntervalSince1970: 1_000)
        let person = Person(id: "anna", firestoreData: [
            "displayName": "Anna", "handle": "annie",
            "avatar": ["kind": "persona", "persona": "bigSpender", "color": "coral"],
            "firstSharedAt": shared, "lastSharedAt": shared,
        ])
        #expect(person == Person(
            id: "anna", displayName: "Anna", handle: try? Handle(validating: "annie"),
            avatar: .persona(.bigSpender, .coral), firstSharedAt: shared, lastSharedAt: shared
        ))
    }

    @Test func anUnreadablePersonStillShowsWithTheBird() {
        let person = Person(id: "anna", firestoreData: ["avatar": ["kind": "hologram"]])
        #expect(person.displayName.isEmpty)
        #expect(person.avatar == .preset(.default(for: "anna")))
    }

    @Test func anInvitationIsRead() {
        let invitation = SquabbleInvitation(id: "g1", firestoreData: [
            "name": "Housewarming", "invitedBy": "zoli", "invitedByName": "Zoli",
            "image": ["kind": "artwork", "artwork": "trio", "background": "sunrise"], "memberCount": 3,
        ])
        #expect(invitation?.name == "Housewarming")
        #expect(invitation?.image == .artwork(.trio, .sunrise))
        #expect(invitation?.invitedByName == "Zoli")
        #expect(invitation?.invitedByAvatar == nil)
        #expect(invitation?.memberCount == 3)
    }

    @Test func anInvitationWithoutANameOrInviterIsSkipped() {
        #expect(SquabbleInvitation(id: "g1", firestoreData: ["invitedBy": "zoli"]) == nil)
        #expect(SquabbleInvitation(id: "g1", firestoreData: ["name": "Trip"]) == nil)
    }

    @Test func aGroupReadsItsOpenInvitations() throws {
        let invitedAt = Date(timeIntervalSince1970: 2_000)
        let group = try SquabbleGroup(id: "g1", firestoreData: [
            "name": "Flat", "currency": "EUR", "createdBy": "pal", "memberIds": ["pal"],
            "invited": [
                "zoli": ["displayName": "Zoli", "handle": "zoli", "invitedBy": "pal", "invitedAt": invitedAt],
                "broken": 1,
            ],
        ])
        #expect(group.invited.keys.sorted() == ["zoli"])
        #expect(group.invitedPeople.first?.invitedBy == "pal")
        #expect(!group.isFull)
    }

    @Test func invitationsTakePlacesToo() throws {
        let members = (0..<49).map { "m\($0)" }
        let group = try SquabbleGroup(id: "g1", firestoreData: [
            "name": "Big", "currency": "EUR", "createdBy": "m0", "memberIds": members,
            "invited": ["zoli": ["displayName": "Zoli"]],
        ])
        #expect(group.isFull)
    }
}

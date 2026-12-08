import Foundation
import Testing
@testable import squabble

struct SquabbleSettingsTests {
    private func member(_ uid: String, joined seconds: TimeInterval?) -> GroupMember {
        GroupMember(id: uid, displayName: uid, handle: nil, avatar: .preset(.meadow), joinedAt: seconds.map(Date.init(timeIntervalSince1970:)))
    }

    private func group(
        memberIds: [String],
        joined: [String: TimeInterval] = [:],
        pending: Set<String> = [],
        createdBy: String = "anna",
        balances: [String: Int64]? = nil,
        chapter: Int = 0
    ) -> SquabbleGroup {
        var members: [String: GroupMember] = [:]
        for uid in memberIds { members[uid] = member(uid, joined: pending.contains(uid) ? nil : joined[uid] ?? 0) }
        return SquabbleGroup(
            id: "g", name: "Flat", currencyCode: "EUR", createdBy: createdBy,
            memberIds: memberIds, members: members, balances: balances, chapter: chapter
        )
    }

    @Test func theEarliestToJoinTakesOver() {
        let flat = group(memberIds: ["anna", "bela", "cili"], joined: ["anna": 1, "bela": 30, "cili": 20])
        #expect(flat.successor(to: "anna") == "cili")
    }

    @Test func tiesGoByMemberOrderAndUnknownJoinsComeLast() {
        let tie = group(memberIds: ["anna", "bela", "cili"], joined: ["bela": 5, "cili": 5])
        #expect(tie.successor(to: "anna") == "bela")
        let pending = group(memberIds: ["anna", "bela", "cili"], joined: ["cili": 50], pending: ["bela"])
        #expect(pending.successor(to: "anna") == "cili")
    }

    @Test func nobodyTakesOverWhenNobodyStays() {
        #expect(group(memberIds: ["anna"]).successor(to: "anna") == nil)
    }

    @Test func entriesOfEarlierChaptersAreClosed() {
        let flat = group(memberIds: ["anna"], chapter: 2)
        #expect(flat.isClosed(chapter: 1))
        #expect(!flat.isClosed(chapter: 2))
        #expect(!flat.isClosed(chapter: nil))
    }

    @Test func everyoneSettledMeansEveryBalanceIsZero() {
        #expect(group(memberIds: ["anna"]).isEveryoneSettled)
        #expect(group(memberIds: ["anna"], balances: ["anna": 0]).isEveryoneSettled)
        #expect(!group(memberIds: ["anna", "bela"], balances: ["anna": 5, "bela": -5]).isEveryoneSettled)
    }

    @Test func archivedSquabblesLeaveTheOpenList() {
        let groups = [
            SquabbleGroup(id: "open", name: "Open", currencyCode: "EUR", createdBy: "a", memberIds: ["a"], members: [:]),
            SquabbleGroup(id: "old", name: "Old", currencyCode: "EUR", createdBy: "a", archivedAt: .now, memberIds: ["a"], members: [:]),
        ]
        #expect(groups.filter { !$0.isArchived }.map(\.id) == ["open"])
    }
}

struct SquabbleDetailsDraftTests {
    private func group(_ image: SquabbleImage) -> SquabbleGroup {
        SquabbleGroup(id: "g", name: "Flat", currencyCode: "EUR", image: image, createdBy: "a", memberIds: ["a"], members: [:])
    }

    private let photo = SquabbleImage.photo(path: "groupImages/a/p.jpg", url: URL(filePath: "/p.jpg"))

    @Test func startsAsTheSquabbleIs() {
        let draft = SquabbleDetailsDraft(group: group(.artwork(.trio, .sky)))
        #expect(draft.name == "Flat")
        #expect(draft.image == .artwork(.trio, .sky))
        #expect(!draft.hasPhoto)
    }

    @Test func keepsAPhotoUntilItsReplaced() {
        var draft = SquabbleDetailsDraft(group: group(photo))
        #expect(draft.image == photo)
        #expect(draft.hasPhoto)
        draft.setName("Flat 2")
        #expect(draft.image == photo)
        draft.setArtwork(.trio)
        #expect(draft.image == .artwork(.trio, .mint))
        #expect(!draft.hasPhoto)
    }

    @Test func aNewPhotoReplacesTheKeptOne() {
        var draft = SquabbleDetailsDraft(group: group(photo))
        draft.setPhoto(Data([1]))
        #expect(draft.photoJPEG == Data([1]))
        #expect(draft.keptPicture == nil)
    }

    @Test func anOldEmojiPictureStaysUntilChangedButIsntAPhoto() {
        let emoji = SquabbleImage.emoji("🍕", .coral)
        var draft = SquabbleDetailsDraft(group: group(emoji))
        #expect(draft.image == emoji)
        #expect(!draft.hasPhoto)
        draft.removePhoto()
        #expect(draft.image == .artwork(.trio, .mint))
    }

    @Test func namesAreTrimmedAndCapped() {
        var draft = SquabbleDetailsDraft(group: group(.artwork(.trio, .sky)))
        draft.setName("   ")
        #expect(draft.validName == nil)
        draft.setName(String(repeating: "x", count: 80))
        #expect(draft.name.count == SquabbleGroup.maxNameLength)
    }
}

struct SquabbleSettingsMappingTests {
    @Test func totalsAndChapterAreRead() throws {
        let group = try SquabbleGroup(id: "g", firestoreData: [
            "name": "Flat", "currency": "EUR", "createdBy": "a", "memberIds": ["a"],
            "totals": ["spentMinor": Int64(1500), "shares": ["a": Int64(500)]],
            "chapter": 2,
        ])
        #expect(group.totals == SquabbleTotals(spentMinor: 1500, shares: ["a": 500]))
        #expect(group.totals?.share(of: "b") == 0)
        #expect(group.chapter == 2)
    }

    @Test func squabblesFromBeforeAreInTheFirstChapterWithoutTotals() throws {
        let group = try SquabbleGroup(id: "g", firestoreData: ["name": "Flat", "currency": "EUR", "createdBy": "a", "memberIds": ["a"]])
        #expect(group.totals == nil)
        #expect(group.chapter == 0)
    }

    @Test func pinsRoundTripAndEmptyIsNoField() {
        let preferences = UserPreferences(homeCurrencyCode: nil, pinnedGroupIDs: ["a", "b"], pinnedPersonIDs: ["anna"])
        #expect(UserPreferences(firestoreData: preferences.firestoreData) == preferences)
        #expect(UserPreferences(pinnedGroupIDs: []).firestoreData.isEmpty)
    }

    @Test func atMostFiftyPinsAreStoredKeepingTheLatest() {
        let ids = (0..<55).map { "g\($0)" }
        let stored = UserPreferences(pinnedGroupIDs: ids).firestoreData["pinnedGroupIds"] as? [String]
        #expect(stored?.count == UserPreferences.maxPinned)
        #expect(stored?.last == "g54")
    }

    @Test func aBillsChapterIsRead() {
        let data: [String: Any] = [
            "title": "Dinner", "date": "2026-11-25", "currency": "EUR", "totalMinor": Int64(1000), "paidBy": "a",
            "shares": ["a": Int64(1000)], "createdBy": "a", "chapter": 1,
        ]
        #expect(Bill(id: "b", firestoreData: data)?.chapter == 1)
    }
}

import Foundation
import Testing
@testable import squabble

struct ChatEventTests {
    private let group = SquabbleGroup(
        id: "g",
        name: "Flat",
        currencyCode: "EUR",
        createdBy: "emma",
        memberIds: ["emma"],
        members: ["emma": GroupMember(profile: GroupTestData.profile("emma"))]
    )

    @Test func readsAMembershipLineAndSkipsUnknownEvents() {
        let line = ChatMessage(id: "e", firestoreData: [
            "kind": "event", "event": "invited", "authorId": "emma", "subjectId": "zoli", "subjectName": "Zoli",
        ])
        #expect(line?.event == ChatEvent(kind: .invited, subjectID: "zoli", subjectName: "Zoli"))
        #expect(ChatMessage(id: "e", firestoreData: ["kind": "event", "event": "teleported", "authorId": "emma", "subjectId": "zoli"]) == nil)
    }

    @Test func linesBreakRuns() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let entries: [ChatEntry] = [
            .message(ChatMessage(id: "1", authorID: "emma", createdAt: now, text: "hi")),
            .message(ChatMessage(id: "2", authorID: "emma", createdAt: now + 1, text: "", event: ChatEvent(kind: .joined, subjectID: "emma", subjectName: "Emma"))),
            .message(ChatMessage(id: "3", authorID: "emma", createdAt: now + 2, text: "again")),
        ]
        let rows = ChatTimeline.rows(for: entries, now: now)
        guard rows.count == 4, case .message(_, _, let firstEnds, _) = rows[1], case .event = rows[2],
              case .message(_, let lastStarts, _, let showsName) = rows[3]
        else {
            Issue.record("Unexpected rows: \(rows)")
            return
        }
        #expect(firstEnds && lastStarts && showsName)
    }

    @Test func onlyMembershipLinesLeaveTheTimelineEmpty() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let started = ChatEntry.message(ChatMessage(id: "1", authorID: "zoli", createdAt: now, text: "", event: ChatEvent(kind: .started, subjectID: "zoli", subjectName: "Zoli")))
        let invited = ChatEntry.message(ChatMessage(id: "2", authorID: "zoli", createdAt: now + 1, text: "", event: ChatEvent(kind: .invited, subjectID: "emma", subjectName: "Emma")))
        let hello = ChatEntry.message(ChatMessage(id: "3", authorID: "zoli", createdAt: now + 2, text: "hi"))
        #expect(ChatEntry.timeline([started, invited]).isEmpty)
        #expect(ChatEntry.timeline([started, invited, hello]) == [started, invited, hello])
    }

    @Test func namesFallBackToTheStoredOneThenSomeone() {
        let removed = ChatEvent(kind: .removed, subjectID: "anna", subjectName: "Anna")
        #expect(ChatEventText.text(for: removed, by: "emma", in: group, me: "zoli") == "Emma showed Anna the door")
        #expect(ChatEventText.text(for: removed, by: "emma", in: group, me: "emma") == "You showed Anna the door")
        let gone = ChatEvent(kind: .declined, subjectID: "anna", subjectName: "")
        #expect(ChatEventText.text(for: gone, by: "anna", in: group, me: "emma") == "Someone passed. Their loss.")
        let invitedMe = ChatEvent(kind: .invited, subjectID: "zoli", subjectName: "Zoli")
        #expect(ChatEventText.text(for: invitedMe, by: "emma", in: group, me: "zoli") == "Emma invited you")
    }
}

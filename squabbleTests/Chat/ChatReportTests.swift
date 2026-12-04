import Testing
@testable import squabble

struct ChatReportTests {
    @Test func keepsATrimmedNoteOnlyForTheVagueReasons() {
        #expect(ChatReport(reason: .other, note: "  Weird vibes \n").note == "Weird vibes")
        #expect(ChatReport(reason: .technical, note: "Pizza counted twice").note == "Pizza counted twice")
        #expect(ChatReport(reason: .spam, note: "Buy now").note == nil)
        #expect(ChatReport(reason: .other, note: "   ").note == nil)
        #expect(ChatReport(reason: .other, note: String(repeating: "a", count: 600)).note?.count == ChatReport.maxNoteLength)
    }

    @Test func storesTheNoteOnlyWhenThereIsOne() {
        #expect(ChatReport(reason: .scam).firestoreFields.keys.sorted() == ["reason"])
        #expect(ChatReport(reason: .other, note: "Hmm").firestoreFields["note"] as? String == "Hmm")
    }

    @Test func theTechnicalReasonIsForSquabblesOnly() {
        #expect(!ChatReportReason.reasons(for: .message).contains(.technical))
        #expect(ChatReportReason.reasons(for: .squabble).first == .technical)
        #expect(Set(ChatReportReason.reasons(for: .squabble)) == Set(ChatReportReason.allCases))
    }
}

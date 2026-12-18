import SwiftUI

/// After the verdict: the three questions, the right answer to each, and what each player said.
struct DuelReviewView: View {
    let duel: Duel
    let reveal: DuelReveal
    let group: SquabbleGroup
    let uid: String
    let language: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(Text("The evidence", comment: "Objection! sheet: heading over the questions once the duel is decided."))
            ForEach(Array(reveal.questions.enumerated()), id: \.element.id) { index, question in
                if let text = question.text(in: language) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: text.question)
                            .font(.subheadline.weight(.semibold))
                        if text.choices.indices.contains(question.correct) {
                            Label {
                                Text(verbatim: "\(DuelText.letter(question.correct)): \(text.choices[question.correct])")
                            } icon: {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                            .font(.subheadline)
                        }
                        ForEach([duel.challengerID, duel.defenderID], id: \.self) { player in
                            answerRow(player, index: index)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                }
            }
        }
    }

    @ViewBuilder
    private func answerRow(_ player: String, index: Int) -> some View {
        let answer = reveal.answers[player].flatMap { $0.indices.contains(index) ? $0[index] : nil }
        HStack(spacing: 8) {
            AvatarView(BillText.avatar(of: player, in: group), size: 22)
            Text(verbatim: BillText.name(of: player, in: group, me: uid))
                .lineLimit(1)
            Spacer(minLength: 8)
            if let choice = answer?.choice {
                Text(verbatim: DuelText.letter(choice))
                    .fontWeight(.bold)
            } else {
                Text("No answer", comment: "Objection! sheet: a player didn't answer a question in time.")
                    .foregroundStyle(.white.opacity(0.6))
            }
            Image(systemName: answer?.isCorrect == true ? "checkmark" : "xmark")
                .foregroundStyle(answer?.isCorrect == true ? Color.accentColor : Color.onboardingRed)
                .accessibilityLabel(answer?.isCorrect == true
                    ? Text("Right", comment: "Objection! sheet: VoiceOver, a right answer.")
                    : Text("Wrong", comment: "Objection! sheet: VoiceOver, a wrong answer."))
            if let answer {
                Text(verbatim: DuelScore(correct: 0, milliseconds: answer.milliseconds).formattedTime)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .font(.subheadline)
    }
}

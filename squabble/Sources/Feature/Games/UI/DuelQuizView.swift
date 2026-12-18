import SwiftUI

/// One question of an Objection! quiz: the countdown, the question and four answers. A tap
/// sends the answer; when the clock runs out it sends none. After an answer it shows how it went
/// until the sheet moves on.
struct DuelQuizView: View {
    struct Feedback: Equatable {
        /// Nil when the clock ran out.
        let choice: Int?
        let result: DuelAnswerResult
    }

    let question: DuelQuestion
    let feedback: Feedback?
    let isBusy: Bool
    let onAnswer: (Int?) -> Void

    /// When this question's time is up, by this phone's clock.
    @State private var deadline: Date = .now
    @State private var picked: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Question \(question.index + 1) of \(question.count)", comment: "Objection! quiz: which question this is; its number, then how many there are.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    countdownLabel
                }
                countdownBar
                Text(verbatim: question.question)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 10) {
                    ForEach(question.choices.indices, id: \.self) { index in
                        choice(index)
                    }
                }
                if let feedback {
                    verdict(feedback)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .animation(.snappy, value: feedback)
        .sensoryFeedback(trigger: feedback) { _, new in
            guard let new else { return nil }
            return new.result.isCorrect ? .success : .error
        }
        .task(id: question) {
            picked = nil
            deadline = .now.addingTimeInterval(question.remaining.seconds)
            try? await Task.sleep(for: question.remaining)
            guard !Task.isCancelled, feedback == nil, picked == nil else { return }
            onAnswer(nil)
        }
    }

    private var countdownLabel: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            Text(verbatim: "\(Int(max(deadline.timeIntervalSince(context.date), 0).rounded(.up))) s")
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(isRunningOut(at: context.date) ? Color.onboardingRed : .white)
                .opacity(feedback == nil ? 1 : 0.4)
        }
        .accessibilityHidden(true)
    }

    private var countdownBar: some View {
        TimelineView(.animation(paused: feedback != nil)) { context in
            let left = max(deadline.timeIntervalSince(context.date), 0) / max(question.timeLimit.seconds, 1)
            Capsule()
                .fill(.white.opacity(0.12))
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(isRunningOut(at: context.date) ? Color.onboardingRed : Color.nudge)
                            .frame(width: proxy.size.width * left)
                    }
                }
                .frame(height: 8)
        }
        .accessibilityHidden(true)
    }

    private func isRunningOut(at date: Date) -> Bool {
        deadline.timeIntervalSince(date) < 5
    }

    private func choice(_ index: Int) -> some View {
        Button {
            guard picked == nil, feedback == nil, !isBusy else { return }
            picked = index
            onAnswer(index)
        } label: {
            HStack(spacing: 12) {
                Text(verbatim: DuelText.letter(index))
                    .font(.headline.weight(.heavy))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.15), in: .circle)
                Text(verbatim: question.choices[index])
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if picked == index, feedback == nil {
                    ProgressView().tint(.white)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill(for: index), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .contentShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(DuelText.letter(index)): \(question.choices[index])"))
    }

    private func fill(for index: Int) -> Color {
        guard let feedback else { return picked == index ? .white.opacity(0.22) : .white.opacity(0.1) }
        if index == feedback.result.correctChoice { return Color.accent.opacity(0.85) }
        if index == feedback.choice { return Color.onboardingRed.opacity(0.85) }
        return .white.opacity(0.06)
    }

    private func verdict(_ feedback: Feedback) -> some View {
        let right = DuelText.letter(feedback.result.correctChoice)
        return Group {
            if feedback.result.isCorrect {
                Text("Right. Noted for the record.", comment: "Objection! quiz: after a right answer.")
            } else if feedback.choice == nil || feedback.result.ranOut {
                Text("Too slow. It was \(right).", comment: "Objection! quiz: the clock ran out; the letter of the right answer.")
            } else {
                Text("Wrong. It was \(right).", comment: "Objection! quiz: after a wrong answer; the letter of the right answer.")
            }
        }
        .font(.headline)
        .frame(maxWidth: .infinity)
    }
}

private extension Duration {
    var seconds: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}

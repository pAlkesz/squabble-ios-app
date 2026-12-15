import FactoryKit
import PhotosUI
import SwiftUI

/// Photograph a receipt and have it read (docs/specs/receipt-scanning.md, "The flow"): the cloud
/// unless the user picks the phone's own reader as a backup, a photo taken or chosen, then the
/// lines checked on the review page. Pushed inside the bill form's sheet; hands the checked
/// receipt back, and `next` (the split page) is pushed on top of the review, so going back from
/// it lands on the lines again. Nothing is saved here.
struct ReceiptScanView: View {
    /// A receipt in a currency the reader doesn't recognise, or one bills can't be in, is read
    /// in this one.
    let currencyCode: String
    /// Those a bill may be in.
    let currencies: Set<String>
    /// The bill already has items, so using the scan asks first.
    var replacesItems = false
    /// Whether to go on to `next`; if not, the form takes the scan pages off itself.
    let onUse: (ScannedReceipt) -> Bool
    let next: () -> AnyView

    @Injected(\.connectivityMonitor) private var connectivity
    @Injected(\.onDeviceReceiptReader) private var onDeviceReader
    @Injected(\.cloudReceiptReader) private var cloudReader
    @Injected(\.receiptUsageRepository) private var usageRepository

    @State private var isOnline = true
    /// Unknown until read, and then the page says nothing about the limit.
    @State private var usage: ReceiptScanUsage?
    /// Only for this scan: the next one starts on the cloud again.
    @State private var pickedReader: ReceiptReaderKind?
    @State private var isScanningWithCamera = false
    @State private var pickedPhoto: PhotosPickerItem?
    /// The photographed receipt, kept to read again with the other reader when one fails.
    @State private var page: ReceiptPage?
    @State private var reading: ReceiptReaderKind?
    @State private var readTask: Task<Void, Never>?
    @State private var review: ReceiptReview?
    @State private var reviewedBy: ReceiptReaderKind = .cloud
    @State private var readStartedAt = Date.now
    @State private var readSeconds = 0
    @State private var triedOther = false
    @State private var failure: ReceiptReadError?
    /// Which reader the failure came from.
    @State private var failedReader: ReceiptReaderKind = .cloud
    @State private var isConfirmingReplace = false
    @State private var isShowingNext = false
    /// The review as last handed over: back on the lines and Done again without a change, the
    /// bill (who had what included) is left as it is.
    @State private var usedReview: ReceiptReview?
    @State private var isConfirmingDiscard = false
    /// The photo as taken, before it's prepared for a reader: preparing it can be what fails.
    @State private var photos: [Data] = []
    /// Shown on the failure screen, so the user sees what the reader saw.
    @State private var failedPhoto: CGImage?
    @State private var isFailureContentShown = false

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        readingCover(failureAlert(failureCover(choosePage), isActive: review == nil && !isShowingFailureScreen))
            .background { Color.backdropDeep.ignoresSafeArea() }
            .navigationDestination(item: reviewBinding) { _ in
                readingCover(failureAlert(reviewPage, isActive: review != nil), hasOwnBackButton: true)
                    .background { Color.backdropDeep.ignoresSafeArea() }
            }
            .fullScreenCover(isPresented: $isScanningWithCamera) {
                DocumentScanner(
                    onScan: { pages in
                        isScanningWithCamera = false
                        start(with: pages)
                    },
                    onCancel: { isScanningWithCamera = false }
                )
                .ignoresSafeArea()
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                pickedPhoto = nil
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self) else {
                        failure = .notAReceipt
                        return
                    }
                    start(with: [data])
                }
            }
            .task {
                for await online in connectivity.updates() { isOnline = online }
            }
            .task {
                usage = await usageRepository.todaysUsage()
            }
    }

    private var reviewPage: some View {
        ReceiptReviewView(
            review: Binding(get: { review ?? placeholderReview }, set: { review = $0 }),
            onUse: {
                if review == usedReview { isShowingNext = true }
                else if replacesItems { isConfirmingReplace = true }
                else { use() }
            }
        )
        // Back throws the reading away, and getting it back means reading the photo again (one of
        // the day's cloud reads), so it asks first, unless the bill already has it. No swipe back,
        // which couldn't ask.
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    if review == usedReview { review = nil } else { isConfirmingDiscard = true }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(Text("Back", comment: "Receipt review: the back button, for VoiceOver."))
                // On the button, so it grows out of it.
                .confirmationDialog(
                    Text("Throw this reading away?", comment: "Receipt review: title of the prompt when going back would discard what was read."),
                    isPresented: $isConfirmingDiscard,
                    titleVisibility: .visible
                ) {
                    Button(role: .destructive) {
                        review = nil
                    } label: {
                        Text("Throw it away", comment: "Receipt review: discards the reading and goes back to the scan page.")
                    }
                    Button(role: .cancel) {} label: {
                        Text("Keep checking", comment: "Receipt review: stays on the review page.")
                    }
                } message: {
                    Text("Your fixes go with it, and the receipt would have to be read again.", comment: "Receipt review: what going back loses.")
                }
            }
        }
        .navigationDestination(isPresented: $isShowingNext) { next() }
        .confirmationDialog(
            Text("Replace the items?", comment: "Bill form: title of the prompt when a new scan would replace items already on the bill."),
            isPresented: $isConfirmingReplace,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                use()
            } label: {
                Text("Replace them", comment: "Bill form: puts the new scan's items in place of the old ones.")
            }
            Button(role: .cancel) {} label: {
                Text("Keep the old ones", comment: "Bill form: keeps the items already on the bill.")
            }
        } message: {
            Text("This bill already has items, and who had what goes with them.", comment: "Bill form: why replacing the items matters.")
        }
    }

    /// When the photo was the problem: a screen that shows it, over the scan page, in place like
    /// the reading cover it takes over from. Connection and limit failures keep the alert: the
    /// tiles prevent them, so they only happen when something changes mid-read.
    private var isShowingFailureScreen: Bool {
        guard review == nil, let failure else { return false }
        return Self.isAboutThePhoto(failure)
    }

    private static func isAboutThePhoto(_ error: ReceiptReadError) -> Bool {
        switch error {
        case .notAReceipt, .tooLong, .failed: true
        case .unavailable, .needsInternet, .dailyLimit: false
        }
    }

    private func failureCover(_ content: some View) -> some View {
        content
            .overlay {
                if isShowingFailureScreen, let failure { failureScreen(failure) }
            }
            .animation(.easeOut(duration: 0.25), value: isShowingFailureScreen)
    }

    /// The photo's size on screen: fitted into a fixed box by its own proportions, so the frame
    /// is the photo's own and the badge lands on its corner whether it's a long receipt or a wide one.
    private static func fittedSize(of image: CGImage, in box: CGSize) -> CGSize {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        guard width > 0, height > 0 else { return box }
        let scale = min(box.width / width, box.height / height)
        return CGSize(width: width * scale, height: height * scale)
    }

    /// The photo carries the screen, with an error badge on its corner; no bird, which next to
    /// the photo was one picture too many.
    private func failureScreen(_ error: ReceiptReadError) -> some View {
        ZStack {
            Color.backdropDeep.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                failedPhotoView
                    .padding(.bottom, 32)
                VStack(spacing: 6) {
                    failureTitle
                        .font(.title3.weight(.bold))
                    Text(verbatim: Self.message(for: error))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                Spacer(minLength: 24)
                failureActions
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 560)
            .opacity(isFailureContentShown ? 1 : 0)
        }
        // Appears at once, as solid as the reading cover it replaces in the same moment: a fade-in
        // let the scan page flash through between the two. Only the content fades in.
        .transition(.asymmetric(insertion: .identity, removal: .opacity))
        .onAppear {
            withAnimation(.easeOut(duration: 0.3)) { isFailureContentShown = true }
        }
        .onDisappear { isFailureContentShown = false }
    }

    @ViewBuilder private var failedPhotoView: some View {
        if let failedPhoto {
            let size = Self.fittedSize(of: failedPhoto, in: CGSize(width: 240, height: 300))
            Image(decorative: failedPhoto, scale: 1)
                .resizable()
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: 12))
                .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                // Half off the corner, so it reads as a mark on the photo rather than part of it.
                .overlay(alignment: .topTrailing) {
                    errorBadge
                        .offset(x: 18, y: -18)
                }
                .accessibilityLabel(Text("The photo of the receipt", comment: "Receipt scan: VoiceOver label of the photo on the failure screen."))
        } else {
            errorBadge
                .scaleEffect(1.6)
                .padding(16)
        }
    }

    private var errorBadge: some View {
        Image(systemName: "exclamationmark")
            .font(.system(size: 22, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(Color.balanceRedTop, in: .circle)
            .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 3) }
            .accessibilityHidden(true)
    }

    /// Another photo first: a reader that couldn't read it, the other one rarely does better from
    /// the same photo.
    private var failureActions: some View {
        VStack(spacing: 12) {
            Button {
                failure = nil
            } label: {
                Text("Try another photo", comment: "Receipt scan: on the failure screen, back to the scan page to take or choose another photo.")
            }
            .buttonStyle(.squabblePrimary)
            Button {
                dismiss()
            } label: {
                Text("Type it in instead", comment: "Receipt scan: on the failure screen, back to the bill form.")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 4)
    }

    /// While a receipt is read, over whichever page started it, with no way back but Cancel.
    private func readingCover(_ content: some View, hasOwnBackButton: Bool = false) -> some View {
        content
            .overlay {
                // Fades in; leaves at once, so the failure screen or the review takes over without
                // the scan page showing through in between.
                ZStack {
                    if reading != nil {
                        readingOverlay
                            .transition(.asymmetric(insertion: .opacity, removal: .identity))
                    }
                }
                .animation(.easeOut(duration: 0.3), value: reading != nil)
            }
            .navigationBarBackButtonHidden(reading != nil || hasOwnBackButton)
    }

    /// On the page in front only: the review page's retry can fail too, and an alert from a page
    /// underneath it wouldn't show.
    private func failureAlert(_ content: some View, isActive: Bool) -> some View {
        content.alert(
            failureTitle,
            isPresented: Binding(get: { isActive && failure != nil }, set: { if !$0 { failure = nil } }),
            presenting: failure
        ) { error in
            if page != nil, let other = otherReader(after: error) {
                Button {
                    read(with: other, isRetry: true)
                } label: {
                    Text("Try the other reader", comment: "Receipt scan: in the failure alert, reads the same photo with the other reader.")
                }
            }
            Button(role: .cancel) {} label: {
                Text("OK", comment: "Receipt scan: closes the failure alert.")
            }
        } message: { error in
            Text(verbatim: Self.message(for: error))
        }
    }

    // MARK: - Choosing

    private var choosePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    cloudCard
                    // Only while the badge counts down, so the limit never comes as a surprise.
                    if unavailability(of: .cloud) == nil, usage?.warning(on: .now) != nil {
                        Text("Cloud scans cost us real money, so everyone gets \(ReceiptScanUsage.dailyLimit) a day.", comment: "Receipt scan: note under the cloud reader while few of its scans are left, why there's a daily limit. The number is the limit.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.horizontal, Self.tileInset)
                    }
                }
                // A phone that can never run it doesn't need to hear about it.
                if !Self.isOnDeviceReaderMissing {
                    VStack(alignment: .leading, spacing: 10) {
                        SquabbleSectionHeader(Text("Backup", comment: "Receipt scan: header above the on-device reader, offered only as a fallback."))
                        backupRow
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .foregroundStyle(.white)
        .navigationTitle(Text("Scan a receipt", comment: "Receipt scan: title of the sheet, and the button that opens it."))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .bottom) { sourceButtons }
    }

    /// The cloud unless the user picked the phone, or the cloud can't run right now. A pick that
    /// stopped working (the connection dropped) gives way too.
    private var chosenReader: ReceiptReaderKind {
        if let pickedReader, unavailability(of: pickedReader) == nil { return pickedReader }
        return unavailability(of: .cloud) == nil ? .cloud : .onDevice
    }

    private static var isOnDeviceReaderMissing: Bool {
        OnDeviceReceiptReader.unavailability == .deviceNotEligible
    }

    /// The recommended reader, as the page's hero: bigger, with a badge in its corner. The check
    /// mark is the card's last column, so nothing else runs past it, and lines up with the backup's.
    private var cloudCard: some View {
        let reason = unavailability(of: .cloud)
        let isChosen = chosenReader == .cloud
        return Button {
            pickedReader = .cloud
        } label: {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "cloud.fill")
                        .font(.title2)
                        .frame(width: 52, height: 52)
                        .background(Color.accent, in: .circle)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: Self.name(of: .cloud))
                            .font(.title3.weight(.bold))
                        Text(verbatim: reason.map(Self.reasonText) ?? Self.description(of: .cloud))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                checkMark(isChosen: isChosen)
            }
            .padding(.vertical, 20)
            .padding(.horizontal, Self.tileInset)
            .background(.white.opacity(isChosen ? 0.14 : 0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .overlay { selectionOutline(isChosen: isChosen) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(reason != nil)
        // Outside the button: a disabled button greys out everything in it, and the badge then
        // says why.
        .overlay(alignment: .topTrailing) {
            cloudBadge(reason: reason)
                .padding(20)
                .allowsHitTesting(false)
        }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// One slot for whatever matters most about the cloud reader: why it can't run, how few scans
    /// are left, or else that it's the one to use.
    @ViewBuilder private func cloudBadge(reason: ReceiptReadError?) -> some View {
        if let reason {
            badge(
                reason == .needsInternet
                    ? Text("Offline", comment: "Receipt scan: badge on the cloud reader when it's greyed out for want of a connection.")
                    : Text("Back tomorrow", comment: "Receipt scan: badge on the cloud reader when the day's scans are used up."),
                ink: .white.opacity(0.75),
                fill: .white.opacity(0.12)
            )
        } else if let left = usage?.warning(on: .now) {
            badge(
                Text("\(left) left today", comment: "Receipt scan: badge on the cloud reader when few of the day's scans are left (1 to 5)."),
                ink: Color.backdropDeep,
                fill: Self.countdownColor(left)
            )
        } else {
            badge(
                Text("Recommended", comment: "Receipt scan: badge on the cloud reader, the one to use."),
                ink: Color.backdropDeep,
                fill: .white
            )
        }
    }

    /// Counts down like a traffic light, in the colours amounts and onboarding already use.
    private static func countdownColor(_ left: Int) -> Color {
        switch left {
        case 1: .balanceRedTop
        case 2...3: .balanceAmberTop
        default: .nudge
        }
    }

    private func badge(_ text: Text, ink: Color, fill: Color) -> some View {
        text
            .font(.caption.weight(.bold))
            .textCase(.uppercase)
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(fill, in: .capsule)
    }

    /// The phone's own reader, kept small and quiet: for when the cloud can't, not instead of it.
    private var backupRow: some View {
        let reason = unavailability(of: .onDevice)
        let isChosen = chosenReader == .onDevice
        return Button {
            pickedReader = .onDevice
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "iphone")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.08), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: Self.name(of: .onDevice))
                        .font(.subheadline.weight(.semibold))
                    Text(verbatim: reason.map(Self.reasonText) ?? Self.description(of: .onDevice))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                checkMark(isChosen: isChosen)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, Self.tileInset)
            .background(.white.opacity(isChosen ? 0.1 : 0.05), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .overlay { selectionOutline(isChosen: isChosen) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(reason == nil ? 1 : 0.5)
        .disabled(reason != nil)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The tiles' side insets, the same for both, so their check marks line up.
    private static let tileInset: CGFloat = 18

    /// The same size and column width on both tiles, so the marks line up.
    private func checkMark(isChosen: Bool) -> some View {
        Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(isChosen ? Color.accent : .white.opacity(0.4))
            .frame(width: 28)
    }

    private func selectionOutline(isChosen: Bool) -> some View {
        RoundedRectangle(cornerRadius: SquabbleMetrics.cornerRadius)
            .strokeBorder(Color.accent, lineWidth: isChosen ? 2 : 0)
    }

    @ViewBuilder private var sourceButtons: some View {
        if unavailability(of: chosenReader) == nil {
            photoButtons
        } else {
            Text("Nothing can read it right now, so it's back to typing it in.", comment: "Receipt scan: at the bottom of the page when neither reader can run.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
                .frame(maxWidth: 560)
        }
    }

    private var photoButtons: some View {
        VStack(spacing: 12) {
            if DocumentScanner.isSupported {
                Button {
                    isScanningWithCamera = true
                } label: {
                    Label {
                        Text("Take a photo", comment: "Receipt scan: opens the camera.")
                    } icon: {
                        Image(systemName: "camera.fill")
                    }
                }
                .buttonStyle(.squabblePrimary)
            }
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                Label {
                    Text("Choose from photos", comment: "Receipt scan: opens the photo library.")
                } icon: {
                    Image(systemName: "photo.on.rectangle")
                }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    // MARK: - Reading

    /// Solid, so the page underneath doesn't show through: reading is a moment on this page,
    /// not a page of its own (nothing to go back to, and Cancel is the only way out).
    private var readingOverlay: some View {
        ZStack {
            Color.backdropDeep.ignoresSafeArea()
            VStack(spacing: 0) {
                // The app's loading bird, as in the chat: the thinking one means nothing's there.
                HoppingBirdView()
                    .frame(width: 84)
                    .padding(.bottom, 24)
                // The line and the reader belong together, so they sit close; the bird and
                // Cancel get room around them.
                VStack(spacing: 6) {
                    // Moves on every few seconds, so a slow read doesn't look stuck.
                    TimelineView(.periodic(from: readStartedAt, by: 1)) { context in
                        let line = Self.readingLine(after: context.date.timeIntervalSince(readStartedAt))
                        Text(verbatim: line)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.4), value: line)
                    }
                    if let reading {
                        Label {
                            Text(verbatim: Self.name(of: reading))
                        } icon: {
                            Image(systemName: reading == .cloud ? "cloud.fill" : "iphone")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                    }
                }
                .padding(.bottom, 32)
                Button {
                    readTask?.cancel()
                    readTask = nil
                    reading = nil
                } label: {
                    Text("Cancel", comment: "Receipt scan: stops reading the receipt.")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 24)
                        .frame(height: 44)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .foregroundStyle(.white)
            .padding(32)
        }
        .transition(.opacity)
    }

    private static func readingLine(after seconds: TimeInterval) -> String {
        switch seconds {
        case ..<6:
            String(localized: "Squinting at the small print…", comment: "Receipt scan: shown while a receipt is being read.")
        case ..<14:
            String(localized: "Still squinting. Long receipt?", comment: "Receipt scan: replaces the reading line after about 6 seconds.")
        case ..<25:
            String(localized: "Decoding the abbreviations…", comment: "Receipt scan: replaces the reading line after about 14 seconds; receipts shorten item names.")
        default:
            String(localized: "Nearly there. Probably.", comment: "Receipt scan: replaces the reading line after about 25 seconds.")
        }
    }

    private func start(with photos: [Data]) {
        guard !photos.isEmpty else { return }
        self.photos = photos
        page = nil
        failedPhoto = nil
        triedOther = false
        let kind = chosenReader
        reading = kind
        readStartedAt = .now
        readTask = Task {
            do throws(ReceiptReadError) {
                let prepared = try await ReceiptPhotoProcessor.page(from: photos)
                guard !Task.isCancelled else { return }
                page = prepared
                await finishReading(prepared, with: kind)
            } catch {
                finish(failing: error, kind: kind)
            }
        }
    }

    /// The same photo through another reader, from the review page or the failure alert.
    private func read(with kind: ReceiptReaderKind, isRetry: Bool) {
        guard let page else { return }
        if isRetry { triedOther = true }
        reading = kind
        readStartedAt = .now
        readTask = Task { await finishReading(page, with: kind) }
    }

    private func finishReading(_ page: ReceiptPage, with kind: ReceiptReaderKind) async {
        do {
            let scan = try await reader(kind).read(page)
            if kind == .cloud { usage = usage?.addingScan(on: .now) }
            guard !Task.isCancelled else { return }
            readSeconds = Int(Date.now.timeIntervalSince(readStartedAt).rounded())
            withAnimation(.snappy) {
                review = ReceiptReview(scan: scan, fallbackCurrency: currencyCode, currencies: currencies)
                reviewedBy = kind
                reading = nil
            }
        } catch {
            finish(failing: error, kind: kind)
        }
    }

    private func finish(failing error: ReceiptReadError, kind: ReceiptReaderKind) {
        if error == .dailyLimit { usage = .exhausted(on: .now) }
        guard !Task.isCancelled else { return }
        reading = nil
        failedReader = kind
        if review == nil, Self.isAboutThePhoto(error) {
            failedPhoto = photos.first.flatMap(ReceiptImage.image)
        }
        failure = error
        AppLog.event(.receiptReadFailed, ["reader": kind.rawValue, "reason": Self.reasonCode(error)])
    }

    private func reader(_ kind: ReceiptReaderKind) -> ReceiptReader {
        kind == .onDevice ? onDeviceReader : cloudReader
    }

    private func unavailability(of kind: ReceiptReaderKind) -> ReceiptReadError? {
        switch kind {
        case .onDevice: OnDeviceReceiptReader.unavailability.map(ReceiptReadError.unavailable)
        case .cloud:
            if !isOnline { .needsInternet }
            else if usage?.scansLeft(on: .now) == 0 { .dailyLimit }
            else { nil }
        }
    }

    /// The other reader, when it can run.
    private func otherReader(after error: ReceiptReadError) -> ReceiptReaderKind? {
        let other = failedReader.other
        return unavailability(of: other) == nil ? other : nil
    }

    private func use() {
        guard let review, let receipt = review.makeReceipt() else { return }
        AppLog.event(.receiptScanned, [
            "reader": reviewedBy.rawValue,
            "seconds": readSeconds,
            "lines": review.lineCount,
            "adds_up": review.addsUp,
            "edited_rows": review.editedRowCount,
            "tried_other": triedOther,
        ])
        if onUse(receipt) {
            usedReview = review
            isShowingNext = true
        }
    }

    private var reviewBinding: Binding<String?> {
        Binding(get: { review == nil ? nil : "review" }, set: { if $0 == nil { review = nil } })
    }

    private var placeholderReview: ReceiptReview {
        ReceiptReview(scan: ReceiptScan(lines: [], extras: []), fallbackCurrency: currencyCode, currencies: currencies)
    }

    // MARK: - Text

    private var failureTitle: Text {
        Text("Couldn't read that", comment: "Receipt scan: title of the failure screen, and of the alert when reading fails.")
    }

    static func name(of kind: ReceiptReaderKind) -> String {
        switch kind {
        case .onDevice: String(localized: "On this phone", comment: "Receipt scan: the on-device reader's name.")
        case .cloud: String(localized: "Cloud", comment: "Receipt scan: the cloud reader's name. Deliberately doesn't name the AI provider.")
        }
    }

    private static func description(of kind: ReceiptReaderKind) -> String {
        switch kind {
        case .onDevice:
            String(localized: "For when there's no signal. Free and private, but it makes more mistakes.", comment: "Receipt scan: what the on-device backup reader is like.")
        case .cloud:
            String(localized: "Gets crumpled, faded and long receipts right. The photo is read by an AI service and isn't kept.", comment: "Receipt scan: what the recommended cloud reader is like, and what happens to the photo. Deliberately doesn't name the AI provider.")
        }
    }

    private static func reasonText(_ error: ReceiptReadError) -> String {
        switch error {
        case .unavailable(.deviceNotEligible):
            String(localized: "This phone can't. Apple Intelligence needs a newer one.", comment: "Receipt scan: why the on-device reader is greyed out.")
        case .unavailable(.appleIntelligenceOff):
            String(localized: "Turn on Apple Intelligence in Settings first.", comment: "Receipt scan: why the on-device reader is greyed out.")
        case .unavailable(.modelDownloading):
            String(localized: "Still downloading. Try again in a bit.", comment: "Receipt scan: why the on-device reader is greyed out.")
        case .needsInternet:
            String(localized: "Needs a connection.", comment: "Receipt scan: why the cloud reader is greyed out.")
        case .dailyLimit:
            String(localized: "You've used all \(ReceiptScanUsage.dailyLimit) of today's scans. Each one costs us real money, so see you tomorrow.", comment: "Receipt scan: why the cloud reader is greyed out once the day's scans are used up. The number is the daily limit.")
        default:
            message(for: error)
        }
    }

    static func message(for error: ReceiptReadError) -> String {
        switch error {
        case .unavailable:
            reasonText(error)
        case .tooLong:
            String(localized: "This receipt is longer than this phone's reader can manage. The other one has a bigger appetite.", comment: "Receipt scan: the on-device reader ran out of room.")
        case .needsInternet:
            String(localized: "No connection, so the cloud can't see it. Try the phone's reader, or type it in.", comment: "Receipt scan: the cloud reader couldn't be reached.")
        case .dailyLimit:
            String(localized: "That's a lot of receipts for one day. Try again tomorrow, or use this phone's reader.", comment: "Receipt scan: the daily limit of cloud scans is used up.")
        case .notAReceipt:
            String(localized: "That doesn't look like a receipt. Try a sharper photo with the whole thing in it.", comment: "Receipt scan: nothing readable was found.")
        case .failed:
            String(localized: "Something went wrong reading it. Try again, or type it in like it's 2009.", comment: "Receipt scan: reading failed for another reason.")
        }
    }

    private static func reasonCode(_ error: ReceiptReadError) -> String {
        switch error {
        case .unavailable: "unavailable"
        case .tooLong: "too_long"
        case .needsInternet: "offline"
        case .dailyLimit: "daily_limit"
        case .notAReceipt: "not_a_receipt"
        case .failed: "failed"
        }
    }
}

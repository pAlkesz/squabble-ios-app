import FactoryKit
import PhotosUI
import SwiftUI

/// Photograph a receipt and have it read (docs/specs/receipt-scanning.md, "The flow"): pick a
/// reader, take a photo or choose one, then check the lines on the review page. Hands the
/// checked receipt back; nothing is saved here.
struct ReceiptScanSheet: View {
    /// A receipt in a currency the reader doesn't recognise, or one bills can't be in, is read
    /// in this one.
    let currencyCode: String
    /// Those a bill may be in.
    let currencies: Set<String>
    let onUse: (ScannedReceipt) -> Void

    @Environment(\.dismiss) private var dismiss
    @Injected(\.connectivityMonitor) private var connectivity
    @Injected(\.onDeviceReceiptReader) private var onDeviceReader
    @Injected(\.cloudReceiptReader) private var cloudReader
    @AppStorage(ReceiptReaderKind.storageKey) private var readerChoice = ReceiptReaderKind.cloud.rawValue

    @State private var isOnline = true
    @State private var isScanningWithCamera = false
    @State private var pickedPhoto: PhotosPickerItem?
    /// The photographed receipt, kept for "Read it again with the other one".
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

    var body: some View {
        NavigationStack {
            choosePage
                .background { Color.backdropDeep.ignoresSafeArea() }
                .navigationDestination(item: reviewBinding) { _ in
                    ReceiptReviewView(
                        review: Binding(get: { review ?? placeholderReview }, set: { review = $0 }),
                        reader: reviewedBy,
                        canTryOther: page != nil && unavailability(of: reviewedBy.other) == nil,
                        isReading: reading != nil,
                        onTryOther: { read(with: reviewedBy.other, isRetry: true) },
                        onUse: use
                    )
                    .background { Color.backdropDeep.ignoresSafeArea() }
                }
        }
        .tint(.white)
        .overlay {
            if reading != nil { readingOverlay }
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
        .alert(
            failureTitle,
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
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
        .task {
            for await online in connectivity.updates() { isOnline = online }
        }
    }

    // MARK: - Choosing

    private var choosePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    SquabbleSectionHeader(Text("Who reads it", comment: "Receipt scan: header above the choice of reader."))
                    VStack(spacing: 10) {
                        ForEach(ReceiptReaderKind.allCases, id: \.self) { kind in
                            readerCard(kind)
                        }
                    }
                }
                Text("Testing phase: both readers are here so we can tell which one squints better. Tell us how it went.", comment: "Receipt scan: note under the readers while both are offered.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .foregroundStyle(.white)
        .navigationTitle(Text("Scan a receipt", comment: "Receipt scan: title of the sheet, and the button that opens it."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .cancel) { dismiss() }
            }
        }
        .safeAreaBar(edge: .bottom) { sourceButtons }
    }

    private var chosenReader: ReceiptReaderKind {
        ReceiptReaderKind(rawValue: readerChoice) ?? .cloud
    }

    private func readerCard(_ kind: ReceiptReaderKind) -> some View {
        let reason = unavailability(of: kind)
        let isChosen = chosenReader == kind
        return Button {
            readerChoice = kind.rawValue
        } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: kind == .onDevice ? "iphone" : "cloud")
                    .font(.title3)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.12), in: .circle)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Self.name(of: kind))
                        .font(.body.weight(.semibold))
                    Text(verbatim: reason.map(Self.reasonText) ?? Self.description(of: kind))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChosen ? Color.accent : .white.opacity(0.4))
            }
            .padding(16)
            .background(.white.opacity(isChosen ? 0.14 : 0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(reason == nil ? 1 : 0.5)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var sourceButtons: some View {
        let canRead = unavailability(of: chosenReader) == nil
        return VStack(spacing: 12) {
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
        .disabled(!canRead)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    // MARK: - Reading

    private var readingOverlay: some View {
        ZStack {
            // Solid enough that the cards and note underneath don't read through the text.
            Color.backdropDeep.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 18) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text("Squinting at the small print…", comment: "Receipt scan: shown while a receipt is being read.")
                    .font(.headline)
                if let reading {
                    Text(verbatim: Self.name(of: reading))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                }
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

    private func start(with photos: [Data]) {
        guard !photos.isEmpty else { return }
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
        guard !Task.isCancelled else { return }
        reading = nil
        failedReader = kind
        failure = error
        AppLog.event(.receiptReadFailed, ["reader": kind.rawValue, "reason": Self.reasonCode(error)])
    }

    private func reader(_ kind: ReceiptReaderKind) -> ReceiptReader {
        kind == .onDevice ? onDeviceReader : cloudReader
    }

    private func unavailability(of kind: ReceiptReaderKind) -> ReceiptReadError? {
        switch kind {
        case .onDevice: OnDeviceReceiptReader.unavailability.map(ReceiptReadError.unavailable)
        case .cloud: isOnline ? nil : .needsInternet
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
        onUse(receipt)
        dismiss()
    }

    private var reviewBinding: Binding<String?> {
        Binding(get: { review == nil ? nil : "review" }, set: { if $0 == nil { review = nil } })
    }

    private var placeholderReview: ReceiptReview {
        ReceiptReview(scan: ReceiptScan(lines: [], extras: []), fallbackCurrency: currencyCode, currencies: currencies)
    }

    // MARK: - Text

    private var failureTitle: Text {
        Text("Couldn't read that", comment: "Receipt scan: title of the alert when reading fails.")
    }

    static func name(of kind: ReceiptReaderKind) -> String {
        switch kind {
        case .onDevice: String(localized: "On this phone", comment: "Receipt scan: the on-device reader's name.")
        case .cloud: String(localized: "Claude (cloud)", comment: "Receipt scan: the cloud reader's name. Claude is a name; keep it.")
        }
    }

    private static func description(of kind: ReceiptReaderKind) -> String {
        switch kind {
        case .onDevice:
            String(localized: "Free, private, offline. Can be shaky on long receipts.", comment: "Receipt scan: what the on-device reader is like.")
        case .cloud:
            String(localized: "Sends the photo to Anthropic to read. Not kept.", comment: "Receipt scan: what the cloud reader does with the photo.")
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

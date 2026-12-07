/// Members' payment details in a squabble, `groups/{id}/payments/{uid}`: copied in by the Cloud
/// Functions from each member's own private document, and readable by members only
/// (docs/specs/groups.md, "Payment details in a squabble").
nonisolated protocol GroupPaymentRepository: Sendable {
    /// Each member's payment methods, by uid.
    func paymentMethods(in groupID: String) -> AsyncThrowingStream<[String: [PaymentMethod]], Error>
}

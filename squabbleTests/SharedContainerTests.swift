import Testing

/// Suites that register fakes on `Container.shared`. Swift Testing runs suites in parallel, so
/// one suite's registrations could replace another's mid-test; nested here, they run one at a time.
@Suite(.serialized)
@MainActor
struct SharedContainerTests {}

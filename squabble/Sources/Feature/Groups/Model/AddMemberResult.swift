/// What adding someone did: someone on the adder's People list goes straight in, anyone
/// else gets an invitation.
nonisolated enum AddMemberResult: Equatable, Sendable {
    case added
    case invited
}

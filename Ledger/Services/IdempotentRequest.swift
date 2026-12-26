import Foundation

/// A money operation and its Idempotency-Key, created together and immutable: every retry of this
/// value uses the same key, and a key can never be sent with a different body.
///
/// Keep the value to retry the same operation; create a new one for a new operation.
struct IdempotentRequest<Body: Encodable & Sendable>: Sendable {
    let key = UUID()
    let body: Body
}

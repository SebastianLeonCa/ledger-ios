import Foundation
import Observation

@MainActor
@Observable
final class TransferModel {
    let source: Account
    var destination = ""
    var amount = ""
    var code = ""
    private(set) var needsCode = false
    private(set) var isSending = false
    private(set) var errorMessage: String?
    private(set) var completed: Transfer?

    /// The operation in course. It is reused, with its key, until the server gives a final answer.
    private var pending: IdempotentRequest<TransferRequest>?
    private let service: LedgerService

    init(service: LedgerService, source: Account) {
        self.service = service
        self.source = source
    }

    var canSend: Bool {
        !isSending && !destination.isEmpty && !amount.isEmpty && (!needsCode || code.count == 6)
    }

    /// Editing the transfer makes it a different operation, which may not need a code.
    func transferEdited() {
        needsCode = false
        code = ""
        errorMessage = nil
    }

    func send() async {
        guard canSend, completed == nil, let body = validatedBody() else { return }
        isSending = true
        errorMessage = nil
        defer { isSending = false }

        let request = request(for: body)
        do {
            completed = try await service.transfer(request, totpCode: needsCode ? code : nil)
            pending = nil
        } catch {
            handle(error)
        }
    }

    private func validatedBody() -> TransferRequest? {
        guard let destinationID = UUID(uuidString: destination.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            errorMessage = "That isn't a valid account ID."
            return nil
        }
        guard destinationID != source.id else {
            errorMessage = "Choose a different destination account."
            return nil
        }
        guard let money = Money(userInput: amount, currency: source.currency) else {
            errorMessage = "Enter an amount like 10.50."
            return nil
        }
        return TransferRequest(
            fromAccountId: source.id,
            toAccountId: destinationID,
            amount: money.minorUnits,
            currency: money.currency
        )
    }

    /// The same transfer keeps its key; a different one gets a new key.
    private func request(for body: TransferRequest) -> IdempotentRequest<TransferRequest> {
        if let pending, pending.body == body { return pending }
        let request = IdempotentRequest(body: body)
        pending = request
        return request
    }

    private func handle(_ error: any Error) {
        if (error as? APIError)?.code == .stepUpRequired {
            // The first time we only ask for the code; after that, the code was wrong.
            errorMessage = needsCode ? "That code didn't work. Wait for a new one and try again." : nil
            needsCode = true
            code = ""
        } else if (error as? APIError)?.isWorthRetrying == true {
            errorMessage = "We couldn't confirm the transfer. Tap Send again: it won't be charged twice."
        } else {
            errorMessage = error.userMessage
        }
        if error.isFinalRejection {
            pending = nil
        }
    }
}

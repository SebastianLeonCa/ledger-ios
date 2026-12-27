# ledger-ios

[![CI](https://github.com/SebastianLeonCa/ledger-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/SebastianLeonCa/ledger-ios/actions/workflows/ci.yml)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![iOS 17+](https://img.shields.io/badge/iOS-17%2B-blue)

A minimal SwiftUI client for [ledger-api](https://github.com/SebastianLeonCa/ledger-api), my payments
backend with a double-entry ledger. It handles what a banking app has to get right: **token refresh
without races**, **transfers that are safe to retry**, and **errors the UI can act on**.
No third-party dependencies.

| Login | Accounts | Transfer | History | Dark mode |
| --- | --- | --- | --- | --- |
| <img src="docs/images/login.png" width="160" alt="Login screen with a wallet illustration"> | <img src="docs/images/accounts.png" width="160" alt="Accounts with their balances"> | <img src="docs/images/transfer.png" width="160" alt="Transfer form"> | <img src="docs/images/history.png" width="160" alt="Transactions grouped by day"> | <img src="docs/images/accounts-dark.png" width="160" alt="Accounts in dark mode"> |

## Try it

1. Open `Ledger.xcodeproj` in Xcode 27 and run the `Ledger` scheme on a simulator.
2. Tap **Use demo account**, then **Log in**. The money is fake.

The API runs on a free instance that sleeps when idle, so the first request can take a minute or two.
To try a transfer, paste this demo recipient: `d7706c7a-a01a-4217-817b-51aff0da973f` (PEN).

## What to look at

### One refresh, however many requests fail

The API rotates the refresh token on every use and revokes the whole session if an old one comes back,
which is how it detects theft. Two parallel refreshes would log the user out.

[`Session`](Ledger/Session/Session.swift) is an `actor` that shares a single refresh `Task`: requests
that get a 401 meanwhile wait for its result. A 401 that arrives late, after the token has already
changed, uses the new token instead of refreshing again.

```mermaid
sequenceDiagram
    participant R as 5 requests
    participant S as Session (actor)
    participant A as ledger-api
    R->>A: expired access token
    A-->>R: 401 × 5
    R->>S: need a new token
    S->>A: POST /auth/refresh (once)
    A-->>S: new tokens
    S-->>R: same new token for all
    R->>A: retry × 5
```

The refresh token lives in the Keychain; the access token, only in memory.

### Retrying never charges twice

After a timeout, the app can't know whether the money moved.
[`IdempotentRequest`](Ledger/Services/IdempotentRequest.swift) creates the body and its
`Idempotency-Key` together, as one immutable value, so every retry carries the same key and a key can't
be sent with a different body. The key is kept until the server gives a final answer: automatic retries,
a second tap on Send, and the two-factor step-up all reuse it.

### Errors by code, not by text

The API's `application/problem+json` responses decode into an
[`ErrorCode`](Ledger/Networking/APIError.swift) enum, and the UI decides by case: ask for a code, show
"Insufficient funds", or go back to the login. Codes the app doesn't know become `.unknown` instead of
breaking the decoding.

## Structure

| Folder | What it has |
| --- | --- |
| `Networking` | `APIClient`, typed endpoints, errors |
| `Session` | Tokens: the `Session` actor and the Keychain |
| `Services` | Operations the screens use, with safe retries |
| `Features` | One folder per screen: a SwiftUI view and its `@Observable` model |
| `Models` | API types and `Money` (integer minor units, never `Double`) |

It also supports Dynamic Type, VoiceOver and dark mode.

## Tests

Swift Testing with a fake server built on `URLProtocol`, so the real `URLSession` code runs. They cover
the concurrent and late 401s, key reuse across retries, error mapping, and the logic of each screen.

```sh
xcodebuild test -project Ledger.xcodeproj -scheme Ledger \
  -destination 'platform=iOS Simulator,name=iPhone 17e,OS=27.0'
```

## Limits

- Two-factor login and step-up are tested against the fake server only: the demo user can't turn on 2FA.
- There is no sign-up screen or recipient search. The API doesn't offer the search on purpose, because
  it would reveal who has an account.

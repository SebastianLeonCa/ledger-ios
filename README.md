# ledger-ios

[![CI](https://github.com/SebastianLeonCa/ledger-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/SebastianLeonCa/ledger-ios/actions/workflows/ci.yml)

A minimal SwiftUI client for [ledger-api](https://github.com/SebastianLeonCa/ledger-api), a payments
backend with a double-entry ledger. No third-party dependencies.

> Work in progress: login, accounts, history and transfers work; screenshots and a demo video come next.

## Requirements

- Xcode 27
- iOS 17 or later

## Run

Open `Ledger.xcodeproj` and run the `Ledger` scheme on a simulator.

## Test

```sh
xcodebuild test -project Ledger.xcodeproj -scheme Ledger \
  -destination 'platform=iOS Simulator,name=iPhone 17e,OS=27.0'
```

# Cutie

Cutie is a Swift package for queuing work durably with [Boutique](https://github.com/mergesort/Boutique). It supports iOS 18 and macOS 15 or later and uses Swift 6.2.

Create one `ActionQueue` per store. Enqueue a `PendingAction` before running it. Cutie records when an attempt starts, retains failed work for retry, and removes the action after the caller reports success.

The caller decides when a retry is safe. Reuse the action's UUID when the remote service supports idempotency. Cutie persists the action, but cannot prevent duplicate effects on a remote service by itself.

Run the package tests with `swift test`.

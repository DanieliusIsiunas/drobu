# `drobu` Command Gotchas

Learned building the bundled command. User-facing behaviour is in `docs/cli.md`.

## Never put a file called `drobu` next to `Drobu`

The default macOS volume ignores case, so `Contents/MacOS/drobu` overwrites the app
binary, and a SwiftPM product called `drobu` overwrites `Drobu` in `.build/release`.
Hence the product `DrobuCLI`, copied to `Contents/Helpers/drobu` by `build.sh`.

## `CFMessagePortCreateLocal` with a taken name: nil from another process, the SAME port within one

A second process gets nil. A second call in the same process gets the existing port
back and sets `shouldFreeInfo`, so a nil check alone reports success for a server whose
callback will never run. `RemoteControlServer` checks both.

## The channel must never return clipboard content

Any process in the login session can send a request, and there is no caller check. That
is acceptable only because no request returns private data. Adding items is fine;
reading history is not (`STRATEGY.md`: nothing leaves the Mac).

## `codesign --sign "<name>"` fails on macOS 27.3 when the name has a non-ASCII letter

`Developer ID Application: DANIELIUS ISIŪNAS (…): no identity found`, although
`security find-identity -v` lists the certificate as valid. Setting `LC_ALL` does not
help. The Team ID alone is ambiguous, because the Apple Distribution certificate shares
it. Sign by the SHA-1 fingerprint, as `build.sh` does.

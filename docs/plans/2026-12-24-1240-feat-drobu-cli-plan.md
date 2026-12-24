---
title: Drobu Command Line - Plan
type: feat
date: 2026-12-24
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-brainstorm
execution: code
---

# Drobu Command Line - Plan

## Goal Capsule

- **Objective:** A routine started by a coding agent or a script keeps the Mac awake for as long as it needs, without anyone remembering to switch Keep Awake on.
- **Means:** a `drobu` command shipped inside the app that controls the running app's Keep Awake session (KTD1, KTD2).
- **Authority:** Product Contract requirements win on behavior; KTDs win on mechanism.
- **Stop conditions:** stop and surface if the command cannot be signed inside the bundle without breaking the release checks, or if it would need to read clipboard history.
- **Execution profile:** one PR on a feature branch; `swift test` green at every commit; build, install and a live run at the end.
- **Finish and ship:** the executing agent carries the work through code review, live validation and the PR loop to merge. Publishing a release is not part of this work.
- **Open blockers:** none.

---

## Product Contract

### Summary

Add a `drobu` command that starts, extends, stops and reports Keep Awake in the running app. A caller states when the Mac must stay awake until, and repeating the request is harmless. The first version ships quietly: bundled and documented in the repo, not advertised in Settings or on the website.

### Problem Frame

The primary user runs a daily agent routine that re-checks its work every hour. The checks stop if the Mac falls asleep, and starting Keep Awake is a separate manual step that is easy to forget. On this Mac's log for late November to December, almost every session was a 10-hour Keep Awake started by hand, at times ranging from 07:22 to 14:00.

Drobu has no outside control today, so neither an agent nor a script can do that step.

### Key Decisions

- **Sleep first, clipboard later** (session-settled: user-directed — chosen over shipping `add` in the same release: use the command for real before widening it). Governs R1, R13.
- **Quiet first version** (session-settled: user-directed — chosen over a Settings row or a website launch: advertised command names are hard to change). Governs R14.
- **Requests set a minimum, never a replacement** (session-settled: user-approved — chosen over "start N hours": an hourly routine must not slide or shorten the session). Governs R2, R3.
- **A manual stop is not remembered** (session-settled: user-approved — chosen over remembering it: re-running also recovers a session lost when the app restarts). Governs R4.
- **A clock time that has passed is refused** (session-settled: user-approved — chosen over rolling to the next day: an evening run must not hold the Mac awake for 23 hours). Governs R6.
- **Closed Lid is reported, never controlled** (session-settled: user-approved — chosen over switching modes: Closed Lid needs Touch ID each time). Governs R8.

### Requirements

**Keep Awake**

- R1. `drobu awake <duration>` and `drobu awake --until <time>` make sure Keep Awake lasts at least that long.
- R2. If Keep Awake already lasts that long, the command changes nothing and says so.
- R3. Only `drobu stop` can shorten a session.
- R4. `drobu awake` after a manual stop starts a new session.
- R5. `drobu extend <duration>` adds time to a running Keep Awake session, and is refused when none is running.
- R6. `--until` takes a 24-hour clock time today, or `tomorrow` plus a clock time; a time that has already passed is refused with a message naming the `tomorrow` form.
- R7. `drobu stop` ends Keep Awake and succeeds when nothing was running; `drobu status` reports the mode and its end time.
- R8. When Closed Lid is on, no command starts, stops or changes either mode; the reply names Closed Lid and when it ends. `awake` succeeds only if Closed Lid already lasts long enough.

**Replies**

- R9. Every command prints one plain sentence with the resulting state, including the end time when a mode is on.
- R10. The exit code separates success, a refused request, a usage mistake, and an app that cannot be reached.

**App and access**

- R11. `drobu awake` opens Drobu in the background when it is not running; the other commands do not open it.
- R12. When the trial has expired or the license blocks use, `awake` and `extend` are refused; `stop` and `status` still work.
- R13. The command never returns clipboard content or history.
- R14. Nothing in Settings, onboarding or the website mentions the command.

### Acceptance Examples

- AE1. **Covers R2, R3.** Keep Awake ends at 21:00. `drobu awake --until 18:00` replies that it is already on until 21:00, exits 0, and the end time stays 21:00.
- AE2. **Covers R1, R2.** `drobu awake --until 18:00` at 09:00, 10:00 and 11:00 leaves one session ending at 18:00.
- AE3. **Covers R6.** At 19:00, `drobu awake --until 18:00` starts nothing and exits non-zero.
- AE4. **Covers R8.** Closed Lid ends at 15:00. `drobu awake --until 18:00` leaves it alone, says it ends at 15:00, and exits non-zero.
- AE5. **Covers R11.** Drobu is not running. `drobu status` says so without opening it; `drobu awake 1h` opens it and starts the session.

### Scope Boundaries

**Deferred for later**

- Adding text, images or files to the clipboard history, singly or as a stack.
- Running until a wrapped job finishes, a session reason shown in the menu, machine-readable output, and an MCP wrapper.
- A Settings row that installs the command, and any public launch.
- Making the command work in a Mac App Store build.

**Outside this product's identity**

- Reading clipboard history through the command (R13; `STRATEGY.md`, "Nothing leaves the Mac").

---

## Planning Contract

### Key Technical Decisions

- **KTD1. The command asks the running app; it holds no power assertion itself.** The menu bar badge, the Stop and Extend menu items and Closed Lid exclusion all read the app's own `CaffeinateService`. A second holder would be invisible to them.
- **KTD2. Transport is a named `CFMessagePort` with a JSON request and reply.** It is synchronous, needs no launchd registration, reports a missing app immediately, and refuses a second process that claims the name. A probe on macOS 27 confirmed all four, with the callback on the main thread. A URL scheme cannot reply and can be triggered by web pages. A Unix socket needs stale-file cleanup, framing and ownership rules for the same result.
- **KTD3. The bundled file is `Contents/Helpers/drobu`; the SwiftPM product is `DrobuCLI`.** The app executable is `Drobu`, and the default macOS file system ignores case, so `drobu` beside it in `Contents/MacOS` or `.build/release` would overwrite the app.
- **KTD4. Shared code lives in a new dependency-free `DrobuControl` target.** It holds the messages, argument and time parsing, and reply wording. `DrobuShared` is linked into the root daemon, which should not carry client code.
- **KTD5. The command turns a clock time into an absolute deadline before sending it.** The caller's time zone applies, and repeated requests carry the same deadline, which is what makes R2 hold.
- **KTD6. The app decides; the command only renders.** `RemoteControlHandler` applies R2–R8 and R12 against injected services, so every rule is unit-testable without a port.
- **KTD7. Any process in the user's login session can send requests.** The same process could already run the command or `caffeinate`, so a caller check would add nothing. This holds only while the channel cannot return private data, which R13 fixes.

### High-Level Technical Design

```mermaid
sequenceDiagram
  participant C as drobu (Helpers)
  participant P as Message port
  participant H as RemoteControlHandler
  participant K as CaffeinateService
  C->>C: parse arguments, resolve deadline
  C->>P: look up the port
  alt port missing and command is awake
    C->>C: open the app in the background, retry up to 10 s
  end
  C->>P: request (JSON)
  P->>H: decoded request, main thread
  H->>H: check license, Closed Lid, current end
  H->>K: start / extend / stop when needed
  H-->>C: outcome plus current mode and end time
  C->>C: print one sentence, set exit code
```

Exit codes: 0 done or already true, 1 refused, 2 usage mistake, 3 app not reachable. When a process check confirms Drobu is not running, `stop` exits 0 because Keep Awake ends with the app. Otherwise a missing port exits 3, because a sandboxed shell cannot look it up.

### Assumptions

- One request names at most 48 hours, which stops a mistyped duration from holding the Mac awake for weeks. The app accepts deadlines up to 49 hours away, because `tomorrow HH:MM` can be that far when the clocks go back.
- Durations are written `90m`, `2h` or `1h30m`; a bare number is refused because its unit is ambiguous.
- No version bump: a quiet addition rides the next release.

### Risks

- **An older app is still running after an update.** It owns no port, so opening the app does nothing. After the wait, the message tells the user to quit and reopen Drobu.
- **The helper breaks notarization.** It is signed before the outer bundle with hardened runtime and a timestamp. `codesign --verify --deep --strict` in `tools/verify-release.sh` covers the whole bundle.

---

## Implementation Units

### U1. Shared control library

- **Goal:** messages, parsing and wording, with no app dependencies.
- **Requirements:** R1, R5, R6, R9, R10; KTD4, KTD5.
- **Files:** `Package.swift`, `Sources/DrobuControl/ControlMessages.swift`, `Sources/DrobuControl/CommandLineParser.swift`, `Sources/DrobuControl/ReplyFormatter.swift`, `Sources/DrobuControl/ControlClient.swift`, `Tests/DrobuTests/ControlCommandLineTests.swift`.
- **Approach:** pure functions with injected `now` and `Calendar`.
- **Test scenarios:** `2h`, `90m`, `1h30m` parse; `0m`, `10`, `-1h`, `49h` and an empty value are usage mistakes. `--until 18:00` at 09:00 gives today 18:00; at 19:00 it is refused and names `tomorrow`. `tomorrow 07:30` works as one or two arguments. `25:00` and `6pm` are usage mistakes. Unknown commands, extra arguments and both a duration and `--until` are usage mistakes. Messages survive an encode and decode. Wording covers today, tomorrow and later dates, and each outcome maps to its exit code.
- **Verification:** the new suites pass.

### U2. Request handler in the app

- **Goal:** apply the product rules to the live services.
- **Requirements:** R1–R8, R12, R13; KTD6. Dependencies: U1.
- **Files:** `Sources/DrobuCore/Services/RemoteControlHandler.swift`, `Tests/DrobuTests/RemoteControlTests.swift`.
- **Approach:** closures or narrow protocols supply Closed Lid state and license state; `CaffeinateService` runs over `FakePowerAssertion`. Read the end state back from the service after acting, so a refused power assertion is reported as a failure.
- **Test scenarios:** AE1, AE2 and AE4. Closed Lid lasting long enough succeeds without touching Keep Awake. A shorter session is lengthened to the new deadline. `awake` after `stop` starts again. `extend` with nothing running is refused. A blocked license refuses `awake` and `extend` but allows `stop` and `status`. A refused power assertion is a failure. A past deadline and one beyond 49 hours are refused.
- **Verification:** the suite passes; breaking the "already long enough" check makes AE1 fail.

### U3. Port server and app wiring

- **Goal:** the running app answers requests.
- **Requirements:** R11, R13; KTD2. Dependencies: U2.
- **Files:** `Sources/DrobuCore/Services/RemoteControlServer.swift`, `Sources/DrobuCore/App/AppDelegate.swift`, `Tests/DrobuTests/RemoteControlTests.swift`.
- **Approach:** create the port in common run loop modes once the launch-time Closed Lid restore has returned, or after 2 seconds if the helper has not replied. Within one process a taken name returns the existing port, so treat unused callback info as taken too. If the name is taken, log and carry on. Malformed or unknown requests get a refusal, not a crash; no version field is needed because the command and the app ship together. Log the command and outcome.
- **Test scenarios:** a round trip through a uniquely named real port returns the handler's reply; malformed bytes return a refusal; a second server on the same name reports failure.
- **Verification:** the suite passes.

### U4. The command and the bundle

- **Goal:** a signed `drobu` in the app bundle.
- **Requirements:** R9–R11; KTD3. Dependencies: U1, U3.
- **Files:** `Package.swift`, `Sources/DrobuCLI/main.swift`, `build.sh`.
- **Approach:** the command finds its own bundle by resolving symlinks, and opens that copy in the background. Copy to `Contents/Helpers/drobu` and sign it before the outer bundle.
- **Test scenarios:** the bundle path is found from a resolved helper path, and is absent for a binary outside a bundle.
- **Verification:** `./build.sh --install` succeeds, strict deep verification passes, and AE1–AE3, AE5 and `drobu stop` with the app quit are run live through a symlink.

### U5. Documentation

- **Goal:** the command is usable from the repo docs.
- **Requirements:** R14. Dependencies: U4.
- **Files:** `docs/cli.md`, `CLAUDE.md`, `.claude/rules/cli-gotchas.md`.
- **Test expectation:** none -- documentation only.
- **Verification:** each documented command matches live behavior.

---

## Verification Contract

| Gate | Command | Proves |
|---|---|---|
| Unit tests | `swift test` | U1–U4 rules |
| Bundle | `./build.sh --install` | the helper builds, signs and installs |
| Signature | `codesign --verify --deep --strict /Applications/Drobu.app` | release checks will accept it |
| Live run | `drobu status`, `awake`, `extend`, `stop` against the installed app, with `pmset -g assertions` | the app holds and releases the session |

## Definition of Done

- Every requirement has a passing test or a recorded live check.
- Repeated `awake --until` calls leave one session with an unchanged end time, seen live.
- Review findings are fixed or declined with a reason, and the PR is merged with the `test` check green.
- No abandoned code or debug output remains in the diff.

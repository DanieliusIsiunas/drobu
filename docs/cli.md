# The `drobu` command

Controls Keep Awake in the running Drobu app, for coding agents and scripts. It ships inside the app but is not advertised yet, so command names may still change.

## Set up

Link the bundled command into a folder on your `PATH`:

```bash
ln -s /Applications/Drobu.app/Contents/Helpers/drobu ~/.local/bin/drobu
```

The link keeps working across updates. Remove it by hand if you uninstall Drobu.

## Commands

| Command | What it does |
|---|---|
| `drobu awake 2h` | Stay awake at least this long. Durations look like `90m`, `2h` or `1h30m`, up to 48 hours. |
| `drobu awake --until 18:00` | Stay awake at least until this time today. |
| `drobu awake --until tomorrow 07:30` | The same, for tomorrow. |
| `drobu extend 1h` | Add time to a running session. |
| `drobu stop` | End Keep Awake. |
| `drobu status` | Show what is on and until when. |

Every command prints one sentence. Success goes to standard output, everything else to standard error.

| Exit code | Meaning |
|---|---|
| 0 | Done, or already true |
| 1 | Refused, with the reason |
| 2 | Usage mistake |
| 3 | Drobu can't be reached |

## How it behaves

- **`awake` never shortens a session.** Only `stop` does.
- **Use `--until` in anything that repeats.** Repeating it changes nothing. A duration counts from each call, so an hourly `awake 10h` keeps moving the end later.
- **A stop isn't remembered.** The next `awake` starts a new session.
- **A time that has passed is refused.** `--until 18:00` at 19:00 does not mean tomorrow.
- **Closed Lid is reported, never changed.** Starting it needs Touch ID. While it is on, `awake` succeeds only if Closed Lid already lasts long enough.
- **`awake` opens Drobu if it isn't running,** without bringing it to the front. The other commands don't.
- **An expired trial or blocked license refuses `awake` and `extend`.** `stop` and `status` still work.
- **A sandboxed shell may not reach Drobu.** The command then says so and exits 3, even for `stop`.
- **It can't read your clipboard.** No command returns clipboard content or history.

## Use it from a Claude Code skill

This line runs when the skill loads, before Claude reads the instructions, and shows Claude the result:

```markdown
!`drobu awake --until 18:00 2>&1 || true`
```

`|| true` lets the skill load when the request is refused, for example after 18:00.

# Technical checks

These are the questions that could change the plan for Cropt, and what was observed. A check is **passed** only when the behaviour itself was seen.

Environment: macOS 26.7.3 (25G342), Apple Silicon, Swift 6.3.3, Command Line Tools without Xcode, ad-hoc signing. Date: 2026-12-27.

| Check | Result |
| --- | --- |
| Build, sign and test with only the Command Line Tools | Passed |
| App Sandbox and Hardened Runtime on, no network entitlement | Passed |
| `--sanitize=thread` without Xcode | Passed |
| `--sanitize=address` without Xcode | Passed |
| Register Option+Shift shortcuts inside the sandbox | Passed |
| Option+Shift shortcut fires inside the sandbox | Not observed: needs a person to press the keys |
| ScreenCaptureKit capture inside the sandbox | Not observed: needs the Screen Recording permission |

## Checks that need a person

`CroptProbe` is a small app signed with the same entitlements and options as Cropt. It is never shipped.

### ScreenCaptureKit

```sh
scripts/probe.sh capture
```

The first run asks for the permission and reports `NOT OBSERVED`. Turn on **CroptProbe** in System Settings > Privacy & Security > Screen & System Audio Recording, then run the same command again. It passes when the last line is `capture: PASSED`. The probe prints image sizes and a colour count, and never saves the image.

Do not add `--rebuild` between the two runs. With ad-hoc signing, a rebuild can lose the permission.

Observed so far, without the permission:

```text
mode: capture
sandbox: io.github.cristiano-pacheco.cropt.probe
screen recording permission: NOT GRANTED
capture: NOT OBSERVED
```

### Global shortcut

```sh
scripts/probe.sh hotkey
```

Press Option+Shift+4 within 30 seconds, with any app in front. It passes when the last line is `fired Option+Shift+4: PASSED`.

Observed so far, with nobody pressing keys:

```text
mode: hotkey
sandbox: io.github.cristiano-pacheco.cropt.probe
InstallEventHandler: 0
register Option+Shift+4: ok
register Option+Shift+5: ok
register Option+Shift+6: ok
ready: waiting 30 seconds for a shortcut
fired: NOT OBSERVED
```

## Sanitizers

`scripts/verify-sanitizers.sh` runs two tests with deliberate bugs and requires each sanitizer to report its bug. It then runs Cropt's own tests under both. Observed:

```text
WARNING: ThreadSanitizer: data race
ERROR: AddressSanitizer: heap-use-after-free
```

Cropt's tests passed under both.

## Signature

`scripts/bundle.sh` ends with `scripts/verify-bundle.sh`, which fails on a missing protection or an entitlement outside its short list. Observed on `dist/Cropt.app`:

```text
CodeDirectory v=20500 size=514 flags=0x10002(adhoc,runtime)
"com.apple.security.app-sandbox" => true
ok: App Sandbox on, Hardened Runtime on, no network entitlement
```

The script was also run on three copies signed the wrong way. It rejected the one without Hardened Runtime, the one without entitlements, and the one with `com.apple.security.network.client`.

## Menu bar

With `dist/Cropt.app` running, the macOS window list showed a new visible menu bar item on each of the three displays. macOS created the app's sandbox container. The app ended when it received a standard quit request. Nobody has clicked **Quit Cropt** in the menu yet; the automated test covers what the item does, not the click.

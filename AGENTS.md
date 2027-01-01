# Cropt

A native macOS app that takes screenshots and annotates them, so they are easier to share and to understand. Swift, Apple frameworks only.

- Before you commit, `scripts/check.sh` must pass. After a change the user can see, `scripts/e2e.sh` must pass too.
- Use the words of `GLOSSARY.md` in names, messages, tests and docs.
- Docs are in English. Write rules and reasons in them, and leave values and signatures in the code. Change a doc in the same commit that makes it untrue.

## Which doc to read

| Before you | Read |
| --- | --- |
| write Swift | `CONTRIBUTING.md` |
| look for a term in the code | `GLOSSARY-MAP.md` |
| add or change an Annotation or a tool | `docs/annotations.md` |
| change what a Redaction draws, or what an Annotation reads from beneath it | `docs/redaction.md` |
| change a window, a control, zoom, crop or pointer behaviour | `docs/design.md` |
| change copy, save, drag, Pins, closing, quitting or temporary files | `docs/exports.md` |
| add or change a setting | `docs/settings.md` |
| write a scenario or approve a picture | `docs/end-to-end.md` |
| change screen capture, permissions, global shortcuts, frame joining or memory use | `docs/technical-checks.md` |
| publish a new version, or repair a failed release | `docs/agents/release.md` |
| sign, build a DMG or edit a workflow | `docs/releasing.md`, `docs/signing.md` |
| use the issue tracker (Sofa workspace `personal`, `sofa` CLI) | `docs/agents/issue-tracker.md` |
| work on a ticket | `docs/agents/ticket-lifecycle.md` |

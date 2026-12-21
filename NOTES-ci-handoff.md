# CI handoff — what is ready and what needs someone with push access

Written 2026-12-21 for whoever picks this up.

## Ready

- **Source**: this tree is the merged one (based on `sawti-ci` `4c90154`). It builds with `bash build.sh`
  and produces a signed APK with the project key (`CN=Sawti, O=Mahmoud Hassan, C=EG`,
  SHA-256 `88:D3:B9:C1:39:96:DD:BD:32:C3:5C:89:C3:79:CA:FF:2B:20:EA:65:B8:0C:97:A8:CD:F1:0D:50:1D:90:40:34`).
- **Harness**: `ci/record-timer-check.sh` opens the record screen, reads the timer from the view tree,
  screenshots it, taps the record button by its content description, waits 6 s, reads the timer again,
  and writes PASS/FAIL to `timer-check.txt` plus `before.png` / `during.png`.
- **Workflow**: `.github/workflows/sawti20.yml` runs that check and then the 1.8 harness on
  `sawti-2.1.apk`, uploading the screenshots, `timer-check.txt` and `logcat.txt`.

## Needs someone with write access

1. Push this tree to `sawti-ci` (it is the single source of truth).
2. Run the workflow, then look at the two screenshots.
3. Create the GitHub release with the APK, and verify the download anonymously (size + md5).

The agent that wrote this tree has **read-only** GitHub access (`list-issues`, `search-code`,
`get-repo`, `create-issue`): it can neither push nor create a release. It also has no emulator:
`emulator -accel-check` reports `KVM requires a CPU that supports vmx or svm`, and every AVD refuses to
start with `requires 2 CPU cores to run. Only 1 cores are available`.

## Not work in progress

- **Phrase bank** (record repeated phrases once, assemble a line from them): a proposal only. It is not
  started and will not start before the user answers.
- **Cloning**: parked. See `NOTES-cloning-parked.md` for the licences that rule the free options out.

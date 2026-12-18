# macOS source preview

Run these checks on the exact revision proposed for release. Record the commit,
Xcode and macOS versions, results and any untested paths in the release notes.

## Candidate files

- [ ] Inspect the staged file list and `git diff --cached --check`. Review binary
  assets separately. Exclude personal projects, credentials, screenshots with
  real data, provisioning profiles and generated frameworks.
- [ ] Review the MIT license, asset provenance and third-party notices against the
  shipped code and package lock.
- [ ] Run `gitleaks dir --redact .` in a fresh source-only export and
  `gitleaks git --redact .` on the Git history intended for publication.
  Investigate every finding without copying secrets into public logs.

## Independent installation

- [ ] On a second Mac, have a new user follow only the [README](../README.md).
  Record any missing instructions. Verify the default checkout builds without
  a personal signing team, a Claude login or a prebuilt iPhone framework.
- [ ] Run `./setup.sh --test` after reviewing the plug-in. Check the pinned
  revisions, the test result and a clean working tree. Confirm macOS CI passes.
- [ ] Create the demo, open it with ⌘O and use ⌥⌘T. Confirm counts 2 and 3,
  and one added line in ⌘D. With an authorized test account, try ⌘T.
- [ ] In a fresh profile verify that terminal persistence, account settings
  sharing, live limit polling and phone access start off. Test opt-in and
  removal using fictional data.

## Repository and release

- [ ] Review commit author metadata and the destination repository. Verify the
  default branch, CI permissions and issue form. Arrange a private contact
  before announcing the project. Confirm the private reporting route in
  [SECURITY.md](../SECURITY.md) works for a non-maintainer.
- [ ] Label the release as a macOS source preview. Document the Turkish UI,
  optional Claude account, data storage and experimental iPhone support.
- [ ] For a stable phone release, reproduce TailscaleKit from the pinned source
  with a documented Go version. Test pairing, network loss, reconnect, key
  rotation and rejection of the old phone after restarting both apps.
- [ ] For a separate binary release, verify Hardened Runtime, Developer ID,
  notarization and first launch on a clean Mac.

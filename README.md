<p align="center">
  <img src="Kokpit/Assets.xcassets/AppIcon.appiconset/icon_128.png" width="84" alt="">
</p>

<h1 align="center">Kokpit</h1>

<p align="center">
  <strong>Run Claude Code, review the diff and preview your app in one Mac window.</strong>
</p>

<p align="center">
  <a href="#macos-quick-start">Build from source</a> ·
  <a href="#watch-the-workflow">12-second tour</a> ·
  <a href="README.tr.md">Türkçe</a> ·
  <a href="docs/releases/v0.1.0.md">Release notes</a>
</p>

[![Kokpit on macOS showing a Claude Code session and a local hiking app preview alongside the project sidebar](docs/media/browser.png)](docs/media/browser.png)

**macOS 26+** · **Native SwiftUI app** · **Turkish interface** · **MIT**

Kokpit keeps terminals and Claude Code sessions together by project. Your dev server
can stay visible while you ask Claude for a change, inspect the lines it touched
and open localhost right beside the code. The shell and Git tools work without
a Claude account.

## Watch the workflow

In *Patika*, a fictional trail guide, the task is to add elevation and a save
button to a route card. Watch the prompt turn into a diff, check the tests in
a second terminal and open the finished card.

![Four steps in Kokpit. Enter a request, inspect the RouteCard diff, run tests beside the session and preview the result in the built-in browser.](docs/media/kokpit.gif)

*Captured in an isolated copy of Kokpit. Projects, identities, usage limits and
terminal output are demo data. The Git diff and local web page come from the
sample project shown here.* [View stills](#inside-the-workspace)

## Inside the workspace

| [![Split terminals](docs/media/split.png)](docs/media/split.png) | [![File and line changes](docs/media/changes.png)](docs/media/changes.png) | [![Branch graph and commit details](docs/media/history.png)](docs/media/history.png) |
| --- | --- | --- |
| **Split** · <kbd>⌘</kbd> <kbd>&#92;</kbd><br>Keep a test runner next to a conversation. | **Review** · <kbd>⌘</kbd> <kbd>D</kbd><br>Inspect a file or the changes from one Claude turn. | **History** · <kbd>⌘</kbd> <kbd>Y</kbd><br>Follow a branch and inspect a commit. |

- **Work in parallel.** Open a task in its own Git worktree with **⇧⌘T**. Use **⌘K** to find an open tab, a previous conversation or a saved prompt.
- **Keep accounts distinct.** Choose a default Claude account per project or a different account for a tab. Colored indicators identify the account in use.
- **Preview a change.** Open the browser with **⌘B**. Select an element to send its context to Claude, or take back control of the page.
- **Pick up where you left off.** Reopen project tabs and resume Claude conversations. Shell tabs start new processes. Optional saved output is read-only.

## macOS quick start

Use macOS 26 or later, full Xcode with the macOS 26 SDK or newer, Git and
XcodeGen. Open Xcode once to finish installing its tools. The test scripts use
`/usr/bin/python3`. The macOS target does not require Go, TailscaleKit, a paid
developer account or a Claude login. Install and sign in to Claude Code separately
to use Claude sessions.

Clone the repository or unpack the source. From its root, install XcodeGen if
needed and generate the project.

```sh
brew install xcodegen
./setup.sh
open Kokpit.xcodeproj
```

1. Select the **Kokpit** scheme and **My Mac**. Build with **⌘B**.
2. If Xcode pauses at **SwiftTermBuildInfoPlugin**, open the build issue and
   review the [plug-in and generator](#dependency-review). Enable the plug-in
   for SwiftTerm if you trust that revision, then build again. A new revision
   can require a new approval.
3. Run with **⌘R**. Choose a project folder with **⌘O**. Use the arrow beside
   **+** and choose **Terminal** for a shell. **⌘T** starts Claude Code.

To run the Mac suite with normal Xcode plug-in validation, use
`./setup.sh --test`. If validation stops the build, approve the reviewed
plug-in in Xcode first. The script uses a temporary test home and workspace.
It does not install Kokpit in Applications. Running the app normally from
Xcode can share local data with an existing installation.

## Try the demo

Run `./Examples/create-demo.sh` from the source directory. It prints the path
of a new temporary Git repository with a task counter and a local baseline
commit. This exercise is separate from the Patika tour. It uses a fictional
author and has no remote.

1. In Kokpit, press **⌘O**, then **⇧⌘G** and paste the printed path. Open the folder.
2. Press **⌥⌘T** and run `./count.sh`. It should print `2`.
3. Run `printf '%s\n' '[ ] Write a test' >> tasks.txt` once. Run `./count.sh`
   again. The result should be `3`.
4. Press **⌘D** for **Değişiklikler** and select `tasks.txt`. You should see
   one added line. In the terminal, `git diff -- tasks.txt` shows the same change.
5. If you have Claude Code installed and signed in, press **⌘T**. Ask
   “Explain how count.sh counts tasks without changing any files.”
   This uses your Claude account and may consume usage.

For a fresh copy, run the script again. Remove the demo project from the
sidebar and delete its temporary folder in Finder when finished.

## Before using real projects

Terminal recording, sharing settings with a new account, live limit checks and
phone access start off on a fresh install. Projects using the same account share
browser data. Importing a cookie can give a Claude session access to a signed-in
site. Review [data storage and deletion](PRIVACY.md) before importing anything.

The **experimental iPhone companion** can send terminal commands to your Mac.
It needs a separate build, Tailscale on the Mac with its CLI, and access to the
same tailnet on the phone. Update both apps together for TLS compatibility.
The Mac build does not require the iPhone framework.

## Community

[Contributing](CONTRIBUTING.md) · [Private security reports](SECURITY.md) · [macOS checks](.github/workflows/macos.yml) · [Preview notes](docs/releases/v0.1.0.md)

For a bug report, include the commit, OS version and a minimal example.
Leave out raw terminal output, cookies, pairing codes and account details.

## Dependency review

[SwiftTerm 1.99.6](https://github.com/migueldeicaza/SwiftTerm/tree/2ac12e98beadedc67cd56e622285a38f369075b8)
provides the terminal emulator. Its
[build plug-in](https://github.com/migueldeicaza/SwiftTerm/blob/2ac12e98beadedc67cd56e622285a38f369075b8/Plugins/SwiftTermBuildInfoPlugin/plugin.swift)
runs a [generator](https://github.com/migueldeicaza/SwiftTerm/tree/2ac12e98beadedc67cd56e622285a38f369075b8/Sources/SwiftTermBuildInfoGenerator)
that reads SwiftTerm Git metadata and terminal capability definitions.
It generates `SwiftTermBuildInfo.swift` and `SwiftTermTerminfo.swift` at build time.

- [project.yml](project.yml) pins SwiftTerm. [Package.resolved](Package.resolved)
  pins all four Git revisions. Run `./setup.sh` after regenerating the project
  or changing branches. It restores the lock inside the ignored Xcode project.
- [Mac CI](.github/workflows/macos.yml) runs `./setup.sh --test-reviewed`.
  This explicit mode checks the lock digest, checkout set, revisions and working
  trees before passing `-skipPackagePluginValidation` to **one build command**.
  The flag applies to **all** package plug-ins in that build. It does not change
  Xcode preferences. Use normal validation if you have not reviewed the code.
- To update a dependency, review the package manifests, plug-ins, generator
  sources and license changes. Resolve the new graph in a separate copy.
  Update the root lock, test with normal approval, then update the digest in
  [the verifier](Scripts/check-reviewed-packages.py) using
  `shasum -a 256 Package.resolved`. Review these changes together.
- If verification fails, try a clean checkout and investigate any differences.
  Do not disable plug-in validation globally.

## License

[MIT](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES) · [Roadmap](ROADMAP.md) · [Code of conduct](CODE_OF_CONDUCT.md)

# Contributing to Kokpit

The first preview focuses on building and running the macOS app from source.
Small fixes to terminal behavior, accessibility, account separation, tests and
documentation are welcome. The iPhone companion is experimental. Discuss
changes to the remote protocol, stored data or dependencies before a large PR.

## Develop and test

1. Follow the [macOS setup](README.md#macos-quick-start). Work on a topic branch.
   Change target settings in `project.yml`. XcodeGen regenerates the Xcode project.
2. Keep user-facing strings in Turkish. Update the in-app help when a shortcut,
   setting or privacy choice changes.
3. Add a regression test in `KokpitTests`. Use temporary directories, fictional
   accounts and nonpersistent WebKit stores. Keep tests independent of real
   credentials, browser profiles and developer signing identities.
4. Run `./setup.sh --test`. For a reviewed dependency update, follow the
   [plug-in review steps](README.md#dependency-review). Check the
   [demo](README.md#try-the-demo) if you changed the main workflow.
5. Run `git diff --check` and inspect the files you plan to stage. Exclude build
   products, signing files, generated frameworks and personal workspace data.

In the PR, explain the user-visible problem, your change, what you tested and
any gaps. For UI changes, use the demo project and crop out personal information.
If both apps are affected, state which iPhone tests ran on hardware. Disclose
changes that require updating both ends of a connection.

Report security problems through [SECURITY.md](SECURITY.md). Keep real terminal
output, cookies, keys and pairing images out of issues and pull requests.

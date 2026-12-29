# Contributing to Portal

First off, thank you for your interest in contributing to Portal! 🙏 Your help makes Portal better for everyone.

## Code of Conduct

Keep issues, reviews, and other project discussions respectful and welcoming.

## How to Report Issues

### GitHub Issues (Portal Bugs)

Before opening a new issue, search existing issues to avoid duplicates. When filing a bug report, please include:

- Portal version (e.g. `7.0.0`) and your Swift/Xcode versions
- OS version, device model and affected component
- A concise description of the problem and steps to reproduce
- Minimal code snippet or sample project demonstrating the issue
- Any relevant console logs or screenshots

### Apple Feedback Assistant (Swift/Xcode Bugs)

If you encounter a **compiler crash**, **SDK bug**, or issue that appears to be in Swift/Xcode rather than Portal:

1. **Verify it's not a Portal bug** - Check if the issue occurs outside of Portal
2. **Check existing reports** - Search [Swift issues](https://github.com/swiftlang/swift/issues) and Apple Developer Forums
3. **Create a minimal reproducer** - Isolate the crash to the smallest possible code
4. **File with Apple**:
   - Go to [feedbackassistant.apple.com](https://feedbackassistant.apple.com)
   - Select: **Developer Tools** → **Xcode** → **Swift Compiler** (or appropriate category)
   - Include:
     - Clear title describing the crash
     - Xcode version, Swift version, macOS version
     - Target platform and simulator/device info
     - Step-by-step reproduction instructions
     - Minimal code sample or project attachment
     - Expected vs actual behavior
     - Any workarounds discovered
5. **Document in Portal** - If the bug affects Portal:
   - Open a GitHub issue with the `upstream-bug` label
   - Include reproduction steps, environment, and workaround
   - Reference the FB number in code comments where the workaround is applied

## How to Propose Features

If you have an idea for a new feature or enhancement:
1. Search existing feature requests or discuss in Slack/Discord.  
2. Open a new “Feature Request” issue with:
   - A clear problem statement  
   - Proposed API or usage sketch  
   - Any design or UX considerations  

## Getting Started

1. Fork the repo and clone locally:
   ```bash
   git clone https://github.com/aeastr/Portal.git
   cd Portal
   ```
2. For most changes, start a working branch from `dev`:
   ```bash
   git switch dev
   git switch -c feat/my-new-feature
   ```
3. Make your changes. Follow the [Development Setup](#development-setup) and [Coding Guidelines](#coding-guidelines).

4. Commit with a clear message:
   ```
   feat: add a Lift placement option
   ```

5. Push and select `dev` as the PR base for most changes. See [Branch Strategy](#branch-strategy) for other targets.

## AI-Assisted Contributions

You're welcome to use AI tools when contributing to Portal. Please review
what you submit. You should be able to explain why the change works or show
how you verified it with tests or hands-on checks.

In your PR, describe what you checked, what you observed, and anything
you're still unsure about. For example, if you fixed a transition glitch,
include the steps you used to reproduce it and what happened after the fix.

Sharing how you used AI and what worked well is welcome, but entirely optional.

## Development Setup

Use Xcode 27.2 or later for iOS builds. The package manifest uses Swift tools 6.2.
Lift and shared elements run on iOS/iPadOS 16+, and collapsing headers run on 18+.

Open `Package.swift` to work on the library. Open the example project to run the
Wheels, Date, Navigation and Headers screens. [Example app](Examples/PortalExample/README.md)

Install SwiftLint with `brew install swiftlint`.

## Coding Guidelines

- Use idiomatic Swift & SwiftUI conventions
- Structure code for readability and reuse
- Keep public APIs minimal and well-documented
- If you introduce new API, update the relevant guide and sample under `Examples/PortalExample/Screens`
- Follow SwiftLint rules (see `.swiftlint.yml`)
- Write unit tests _where applicable_

### Code Style

This project uses SwiftLint to maintain consistent code style.

The configuration checks `Sources` and `Tests`, including naming, alignment,
whitespace, complexity, and Swift idioms. Multiline calls and collections may use
compact or expanded layouts, trailing closures are optional, and files may group
related declarations. Warnings are advisory; errors fail the check.

Run `swiftlint lint --config .swiftlint.yml` from the repository root. To apply
automatic corrections, run `swiftlint lint --fix --config .swiftlint.yml` and review the diff.

## Running Tests

Open `Examples/PortalExample/PortalExample.xcworkspace`, select the **PortalExample**
scheme and run Product → Test on an iPhone running iOS 17+ to exercise the UIKit and core tests in
`Tests/PortalTests`. The example app hosts the tests on the device.
On a Mac, `swift test` runs the platform-independent tests for placement,
header layout and transition progress. The files in `Tests/Compatibility` are
compiler fixtures. The guarded client imports Portal at the iOS 12 deployment
floor, and the unguarded client should produce availability diagnostics.

Build the example app for iOS to check that a consuming app can link Portal.
Use the example screens for interactive checks. [Example build instructions](Examples/PortalExample/README.md#command-line-device-build)

## Documentation

Update the relevant component guide and public API comments when behavior changes.
Use Product → Build Documentation in Xcode to check the rendered catalog.
Update the README examples and the migration guide when a release changes how
clients use the package. [DocC catalog](Sources/Portal/Documentation.docc/Portal.md)

## Pull Request Process

### Branch Strategy

Most fixes and features target `dev`. Maintainers can merge several PRs there,
test them together and make follow-up changes before opening a release PR
from `dev` to `main`. Tag releases on `main`.

Direct PRs to `main` are welcome when a change can ship independently, such
as a hotfix or a documentation update. Start those branches from `main`.

Use short-lived `feat/<description>`, `fix/<description>`, `docs/<description>`
or `chore/<description>` branches with lowercase words separated by hyphens.

Use a temporary `version/<major>` branch when several changes must be tested
together for a major release. For example, create `version/8` from
`main`, base its feature and fix branches on `version/8`, and merge their PRs
there. Keep unfinished work in a draft PR. Once the release is ready, open a
PR from `version/8` to `main`, validate the merged revision, and tag it
`8.0.0`. Retire `version/8` after the release. Create the next version branch
only when that release cycle begins.

Port relevant fixes to any active `version/<major>` branch in a separate PR.

### Testing with dev

Point a test app at [`dev`](README.md#installation) to try changes that have
landed together. To test an open PR separately, use its branch or commit.

[Sync dev](https://github.com/Aeastr/Portal/actions/workflows/sync-dev.yml)
merges `main` into `dev` after each push to `main`, including releases and
direct fixes. Feature and version branches stay separate until merged.
Maintainers can also run the workflow manually from `main`.

If a merge conflicts, the workflow leaves `dev` unchanged. Resolve the
conflict by merging `main` into a working branch based on `dev` and opening
a PR to `dev`.

### Development Snapshots

The Version Snapshot workflow creates a testable prerelease after a PR merges into
`version/<major>`. Its tag format is
`version-<major>-YYYYMMDD-HHMMSS-sha`. Use its revision to test the combined
package in a consuming app:

**Example snapshot usage in Package.swift:**
```swift
.package(url: "https://github.com/Aeastr/Portal", revision: "version-8-20261211-143022-a1b2c3d")
```

The workflow marks snapshots as prereleases and comments on the merged PR with
the tag and usage instructions.

### Choosing a Release Version

Portal follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
(`MAJOR.MINOR.PATCH`). Review all changes since the last stable tag. Choose
the largest bump required by any change and reset the numbers to its right
to zero.

| Bump | When to use it | Example if the last release was `7.2.0` |
| --- | --- | --- |
| Major | Existing apps must change code or build settings to keep working, or a documented behavior becomes incompatible. | Removing a public modifier or raising the minimum supported iOS version requires `8.0.0`. |
| Minor | Portal adds a public API or capability while keeping existing usage compatible. | Adding a `Lift` initializer that passes geometry to the content closure requires `7.3.0`. |
| Patch | Portal only fixes bugs, preserving the public API and existing usage. | Fixing the lag in shared elements during a back swipe qualifies for `7.2.1`. |

Both minor and patch releases let existing apps upgrade without code changes.
Even a convenience overload counts as a public API addition. In `7.2.0`,
apps could already read `LiftGeometry` through `@Environment(\.liftGeometry)`.
Accepting `geometry` directly in the closure adds a new way to call `Lift`,
so a release containing both the overload and the back swipe fix is `7.3.0`.

Changes confined to docs, tests, examples or CI can wait for the next
package release.

### Official Releases

1. Normally, open a release PR from `dev` to `main`. For a separate major
   release, use the active `version/<major>` branch. Include the proposed
   version and explain the compatibility impact.
2. Check the package tests, example app, supported deployment targets, README
   and migration guide. Merge once validation and review are complete.
3. Validate the merged revision and tag it with the selected version. Draft a
   [GitHub release](https://github.com/Aeastr/Portal/releases) for that tag.
   Give it a short descriptive title and list features, fixes, breaking changes
   and any upgrade steps.

### Standard Pull Requests

For regular PRs (bug fixes, features):

1. Link your PR to the relevant issue (if there is one)
2. Describe what you've changed and why
3. Keep PRs focused—one feature or fix per PR
4. Ensure all examples build and run without warnings or errors
5. Be responsive to review feedback

## Continuous Integration

CI and SwiftLint run on PRs to `dev`, `main` and `version/<major>`.
CI also runs on pushes to `main` and `dev` and can be started manually.
The README badges show the latest push checks for Release (`main`) and Dev
(`dev`). Each requires both parallel jobs to pass. The iOS job runs
`xcodebuild test` on a simulator and saves the test results. The macOS job
runs `swift test -c release` and builds both Mac examples.

Record local checks on release PRs.
The Version Snapshot workflow creates a timestamped prerelease when a PR
merges into a version branch.

### Snapshot Recovery

If snapshot creation fails, inspect the workflow run and the remote tag before
retrying. The workflow tries to remove a tag if release creation fails. Preserve
an existing published tag; use a new snapshot tag for a new revision.

### Hotfix Releases

Create `fix/<description>` from `main` for a fix to the current stable release.
Open a PR to `main`, validate the selected revision, and publish a new patch
version. Port the fix to an active `version/<major>` branch in a separate PR when
it also affects the next release. Published tags are immutable: a correction
uses a new version.

### Recovery

If the wrong change merges, revert it through a new PR to the affected branch.
Inspect any snapshot or release tag before changing it. A published release
with incorrect code requires a corrective PR and a new version tag.

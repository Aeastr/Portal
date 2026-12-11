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
2. Create a feature branch:
   ```bash
   git checkout -b feat/my-new-feature
   ```
3. Make your changes. Follow the [Development Setup](#development-setup) and [Coding Guidelines](#coding-guidelines).

4. Commit with a clear message:
   ```
   feat: add a Lift placement option
   ```

5. Push and open a Pull Request against `main`.

## Development Setup

Use Xcode 27.1 or later for iOS builds. The package manifest uses Swift tools 6.2.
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

Open `Examples/PortalExample/PortalExample.xcodeproj`, select the **PortalExample**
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

Open a pull request against `main` for a release. Use `dev` when the change
should produce a development snapshot first. Include the checks you ran and
resolve review feedback before merging. After the release changes reach `main`,
a maintainer drafts the official release against the tested merge commit.

### Development Snapshots

Portal automatically creates development snapshots when PRs are merged to the `dev` branch:

#### Dev Snapshots (Automated Testing Versions)
- **Trigger**: Automatically when **any PR** is merged to the `dev` branch
- **Purpose**: Create testable snapshots for testing changes before official releases
- **Format**: `dev-YYYYMMDD-HHMMSS-sha` (e.g., `dev-20250113-143022-a1b2c3d`)
- **How it works**: GitHub Actions automatically creates a pre-release snapshot on every merge
- **Use case**: Testing changes in consuming apps via Swift Package Manager

**Example snapshot usage in Package.swift:**
```swift
.package(url: "https://github.com/Aeastr/Portal", revision: "dev-20250113-143022-a1b2c3d")
```

**Note**: Snapshots are marked as pre-releases and include a warning that they're for testing only. The workflow will comment on your PR with the snapshot tag and usage instructions.

### Official Releases

1. Prepare a release PR targeting `main`. Check the package tests, example app,
   supported deployment targets, README and migration guide.
2. Merge once validation and review are complete.
3. Draft a GitHub release for the merged revision. Use a semantic version such as
   `7.0.0` and a short descriptive title. Include features, breaking changes and
   upgrade instructions in the notes. [Releases](https://github.com/Aeastr/Portal/releases)

### Standard Pull Requests

For regular PRs (bug fixes, features):

1. Link your PR to the relevant issue (if there is one)
2. Describe what you've changed and why
3. Keep PRs focused—one feature or fix per PR
4. Ensure all examples build and run without warnings or errors
5. Be responsive to review feedback

## Continuous Integration

SwiftLint runs on pull requests to `main` and `dev`. The Build and Tests
workflows are currently disabled. Record local build and test results on release
PRs. The separate Dev Snapshot workflow creates a timestamped pre-release when
a PR merges to `dev`.

### Failed Snapshot Recovery

If a dev snapshot creation fails after a PR is merged, the workflow includes automatic cleanup. However, if manual intervention is needed:

1. **Check the workflow logs**
   - Go to Actions → Failed workflow run
   - Review error messages and identify the issue

2. **If the tag was created but snapshot failed**
   - The workflow automatically attempts to clean up the tag
   - If cleanup failed, manually delete: `git push --delete origin dev-YYYYMMDD-HHMMSS-sha`
   - Delete the local tag if present: `git tag -d dev-YYYYMMDD-HHMMSS-sha`

3. **Common recovery scenarios**
   - **Snapshot failed**: The workflow will retry automatically
   - **Tag already exists**: Should not happen due to timestamp uniqueness, but can be manually deleted if needed
   - **Comment failed**: Snapshot is still created, just not commented on PR

The workflow will notify you on the PR if anything fails, with links to the relevant logs.

### Hotfix Releases

For urgent bug fixes that need to bypass the normal dev → main workflow:

1. **Create hotfix branch from main**:
   ```bash
   git checkout main
   git pull origin main
   git checkout -b hotfix/4.2.3
   ```

2. **Make your fix** and commit it

3. **Create PR**: `hotfix/4.2.3` → `main`
   - **Title**: Descriptive title (e.g., "Fix critical crash in PortalLayerView")
   - **Description**: Explain the critical fix and impact

4. **After merge**:
   - Manually create a GitHub release with the new version tag
   - Sync the fix back to dev:
     ```bash
     git checkout dev
     git merge main
     git push origin dev
     ```

**Version Selection for Hotfixes**:
- Increment **PATCH** version only (e.g., 4.2.2 → 4.2.3)
- For multiple hotfixes: Continue incrementing patch (4.2.3 → 4.2.4)

### Edge Case Handling

**Wrong PR merged to main**:
1. **Revert the merge commit** on main:
   ```bash
   git revert -m 1 <merge-commit-sha>
   git push origin main
   ```
2. **Fix the issue** on dev and create a new release PR

**Wrong PR merged to dev**:
1. **If snapshot was created**: Snapshots are pre-releases and won't affect production
2. **Revert the merge** if needed:
   ```bash
   git checkout dev
   git revert -m 1 <merge-commit-sha>
   git push origin dev
   ```
3. **Optional**: Delete the unwanted snapshot tag if desired:
   ```bash
   git push --delete origin dev-YYYYMMDD-HHMMSS-sha
   ```

**Modifying a release after publishing**:
- **Published releases**:
  - Edit the release notes on GitHub (doesn't require new tag)
  - For code changes: Create a new hotfix release with incremented version
  - **Never** delete or modify published tags/releases with code changes

**Multiple releases on same day**:
- Each release must have a unique version number
- Increment patch version for each subsequent release (4.2.2 → 4.2.3 → 4.2.4)
- Dev snapshots automatically use timestamps to ensure uniqueness

## Troubleshooting

Common issues and solutions:

- If SwiftLint is missing, install it with `brew install swiftlint` and rerun the project check.
- If Xcode cannot find display-region APIs, check that the selected Xcode includes the iOS 27.1 SDK or later.
- If an app still imports a 6.1 module, switch the package product and update the call sites. [Migration guide](Sources/Portal/Documentation.docc/MigratingFrom6.md)

## License

By contributing, you agree that your contributions will be licensed under the MIT License.

---

Thank you for helping make Portal even more magical! 🚀

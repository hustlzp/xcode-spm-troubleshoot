---
name: xcode-spm-troubleshoot
description: Diagnose and fix Xcode or SwiftPM package resolution stalls and build failures in Swift/iOS projects. Use when Xcode is stuck on package update, "Resolve Package Graph", "Checking out", or when Package.swift and Package.resolved disagree, branch-based Swift package dependencies cause repeated network updates, or a user wants a maintainable pinning strategy for Swift packages.
---

# Xcode SPM Troubleshoot

## Workflow

Start read-only unless the user asks for a fix. Gather:

```sh
git status --short --branch
rg -n 'branch:|revision:|exact:|from:|\.package' . --glob 'Package.swift'
find . -name Package.resolved -maxdepth 6 -print
```

Use `scripts/audit-spm-pins.sh <repo>` for a quick package declaration and lockfile scan.

## Diagnose

Treat long `Updating <Package>...` or repeated `Resolve Package Graph` stalls as likely package-source resolution problems before deleting DerivedData.

Check for these high-signal causes:

- `Package.swift` uses `branch: "master"` or another moving branch.
- `Package.resolved` still contains `"branch" : "master"` for the same package.
- Multiple `Package.resolved` files disagree, especially workspace, project workspace, and nested package lockfiles.
- The checkout already exists in `DerivedData/.../SourcePackages/checkouts`, but Xcode keeps updating the remote branch.
- The package declaration changed but Xcode did not update `originHash` or lockfile state.

Avoid broad cache deletion as the first move. Prefer pinning and deterministic resolution.

## Pinning Strategy

Prefer pins in this order:

1. **Version**: use when the needed dependency state is a release tag.
   ```swift
   .package(url: "https://github.com/example/Lib.git", exact: "3.0.0")
   ```
   Use `exact` for a narrow fix; use `from` only when automatic compatible upgrades are intended.

2. **Revision**: use when the current working commit has no suitable tag or upgrading would widen the behavior change.
   ```swift
   .package(url: "https://github.com/example/Lib.git", revision: "abcdef...")
   ```

3. **Branch**: use only for short-lived experiments. Do not leave branch dependencies in app projects unless there is a strong reason.

When replacing a branch dependency, keep the change narrow:

- If the existing resolved revision is already validated, pin that exact revision first.
- If upgrading to a tag, inspect the upstream diff from the current revision to the tag and verify the local API usage.
- Do not combine dependency pinning with unrelated package upgrades.

## Fix Lockfiles

After editing `Package.swift`, prefer Xcode resolution with updates disabled:

```sh
xcodebuild -resolvePackageDependencies \
  -workspace <App>.xcworkspace \
  -scheme <Scheme> \
  -derivedDataPath <DerivedDataPath> \
  -skipPackageUpdates \
  -scmProvider system
```

Then inspect every relevant `Package.resolved`:

```sh
rg -n '"branch"|"identity" : "<package-identity>"|"<revision-or-version>"' \
  **/Package.resolved
```

If Xcode updates only one lockfile, make the other tracked lockfiles consistent with the same `state`. Keep the diff scoped to the package being fixed.

## Verify

Run a deterministic build that refuses unplanned package changes:

```sh
xcodebuild \
  -workspace <App>.xcworkspace \
  -scheme <Scheme> \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  -derivedDataPath <DerivedDataPath> \
  -onlyUsePackageVersionsFromResolvedFile \
  -disableAutomaticPackageResolution \
  -skipPackageUpdates \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  -scmProvider system \
  CODE_SIGNING_ALLOWED=NO \
  build
```

For device validation, first check available destinations. If the named device is unavailable, use generic iOS build for package verification and report that physical-device install was not run.

Success criteria:

- Package resolution output shows a version or revision, not a moving branch.
- `Package.resolved` files no longer contain stale branch state for the package.
- Build succeeds with `-onlyUsePackageVersionsFromResolvedFile`, `-disableAutomaticPackageResolution`, and `-skipPackageUpdates`.

## Reporting

Explain the result in terms of dependency state:

- Branch dependencies force Xcode/SwiftPM to check moving remote refs.
- Version pins use release tags and are the preferred long-term state.
- Revision pins are fixed Git commits and are useful for narrow, no-upgrade fixes.
- Lockfile mismatches can make Xcode keep treating a package as branch-based even after `Package.swift` changes.

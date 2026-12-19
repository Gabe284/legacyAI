# Building legacyAI

## Automated checks

The `Legacy iOS build` workflow runs a source and property-list audit on GitHub-hosted Linux runners for pushes to `master` and pull requests targeting `master`. It does not claim to compile the iOS application: Apple's legacy 32-bit iOS toolchain is not available on a Linux runner.

The source audit parses checked-in property lists and checks the project’s iPhone/ARMv7 assumptions, generic iPhoneOS SDK selection, stale machine-specific paths, and references to the removed cURL transport. Known unresolved items are printed as warnings rather than hidden.

## iPhone 4S ARMv7 IPA build

The IPA job is **manual-only** and runs only when `workflow_dispatch` is started from `master` with `build_legacy_ipa` enabled. It requires a dedicated macOS self-hosted runner with this label:

```text
legacy-xcode13-armv7
```

Register the runner from **Settings → Actions → Runners → New self-hosted runner**. Select macOS, follow GitHub’s generated install/configure instructions, and add the custom label during configuration. The workflow also matches the default `self-hosted` and `macOS` labels.

### Runner requirements

- Xcode 13-era or earlier, with an iPhoneOS SDK capable of producing a 32-bit ARMv7 app. Xcode 14 removed 32-bit iOS build support.
- A working `xcodebuild`, `xcrun`, `lipo`, `ditto`, and Python 3 installation.
- A current GitHub Actions runner. The workflow uses Node.js 24-based actions; update the runner to at least version `2.327.1`.
- Enough free disk space for Xcode DerivedData and the packaged IPA.

The workflow refuses Xcode 14 or later, builds the `ChatGPT` target as Release for `armv7`, disables code signing, packages `Payload/ChatGPT.app` into an IPA, verifies the executable architecture and minimum iOS version, and uploads the IPA plus SHA-256 and build-manifest files. An unsigned IPA is not an App Store distribution package; installation requires a compatible jailbreak/sideload workflow.

### Dispatching a build

1. Confirm that `master` contains reviewed, trusted source.
2. Confirm the labeled Mac runner is online and has the intended Xcode selected in `xcode-select`.
3. In **Actions → Legacy iOS build → Run workflow**, choose `master` and enable `build_legacy_ipa`.
4. Retrieve the artifact from the completed workflow run. The artifact expires after 14 days.

The DerivedData cache is keyed by runner OS/architecture, Xcode version, iPhoneOS SDK version, and project/source content. It contains build intermediates only—not signing identities, provisioning profiles, API keys, or release credentials.

## Self-hosted runner security

Do not run pull-request code on the Mac runner. This workflow intentionally limits the privileged build job to a manual dispatch on `master`; pull requests execute only the static audit on GitHub-hosted infrastructure. Keep the runner dedicated to this repository, review changes before dispatching, and configure the `legacy-macos-build` environment with required reviewers and a `master` deployment branch rule where those controls are available. Do not store signing credentials or unrelated personal files on the runner.

GitHub warns that self-hosted runners can be persistently compromised by untrusted workflow code, and generally recommends against using them for public repositories. The manual gate reduces exposure but does not replace code review or host isolation.

## Current limitations

- No IPA is considered verified until a workflow run succeeds on the configured legacy Mac and the artifact is installed and exercised on the physical iPhone 4S running iOS 9.3.6.
- The existing XCTest target still contains a template `XCTFail`; tests are not run by this first workflow.
- TLS behavior against current API endpoints, the revised image upload path, API response validation, and on-device memory use still require runtime verification. The legacy plain-HTTP update check is disabled by default.

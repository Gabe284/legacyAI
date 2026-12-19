# legacyAI Progress Checkpoint — 2026-12-19

## Snapshot identity

- Repository: [Gabe284/legacyAI](https://github.com/Gabe284/legacyAI)
- Primary development branch: `master`
- Device focus: jailbroken iPhone 4S, iOS 9.3.6, ARMv7
- Preserved source snapshot branch: [`checkpoint/2026-12-19-iphone4s-baseline`](https://github.com/Gabe284/legacyAI/tree/checkpoint/2026-12-19-iphone4s-baseline)
- Snapshot commit: [`5568e2768e07dd18bf74f006ae8961b4693ca613`](https://github.com/Gabe284/legacyAI/commit/5568e2768e07dd18bf74f006ae8961b4693ca613)
- Snapshot state: the source/performance and transport-project changes below are included. This report is subsequently committed to `master`; the checkpoint branch intentionally remains at the preserved code snapshot.

## Summary

legacyAI is a fork of ChatGPT for Legacy iOS. The project has a prioritized feature roadmap and has begun its first source-level optimization and transport cleanup. It is **not yet a verified build**: no GitHub Actions workflow, IPA packaging script, successful CI build, or iPhone 4S runtime test has been recorded.

## Completed and committed

### Planning and documentation

- Added [ROADMAP.md](ROADMAP.md), consolidating feature ideas from CubicLM, vMLX/MLX Studio, MLC LLM, and the Siri Shortcuts MCP server.
- Added resource-awareness requirements covering RAM, CPU, GPU, storage, bandwidth, screen dimensions, image handling, device profiles, and device-specific IPA packaging.
- Documented the optional jailbreak automation bridge as a future, permissioned companion component.
- Linked the roadmap from [README.md](README.md).

### Chat UI optimization

Commit: [`cbd01b8`](https://github.com/Gabe284/legacyAI/commit/cbd01b8c19748523361f100a994bc12c93a9672b)

- Added a cached row map (`displayRows`) so table-view row count, cell lookup, and row-height lookup no longer rescan the complete message array for every row request.
- Moved nib registration out of the repeated cell-render path and into view setup.
- Added a guard against attaching duplicate tap recognizers to reused image cells.
- Corrected the image-picker fallback: `UIImagePickerControllerCropRect` is an `NSValue`, not an image, and is no longer assigned to an image variable.

This is an initial optimization, not yet benchmarked on the physical phone. The row map is rebuilt when conversation contents are replaced or appended; incremental row-map updates may be worth considering later.

### Transport and project cleanup

Commit: [`5568e276`](https://github.com/Gabe284/legacyAI/commit/5568e2768e07dd18bf74f006ae8961b4693ca613)

- Removed the custom cURL `NSURLConnection` category from the Xcode target.
- Removed the statically linked cURL, OpenSSL, crypto, and zlib libraries from the active framework build phase.
- Removed a machine-specific `/Users/.../Downloads/WOW` library search path.
- Changed the hard-coded `iphoneos7.1` SDK root to the generic `iphoneos` SDK selection.

The old cURL wrapper explicitly set `CURLOPT_SSL_VERIFYPEER = 0`. Removing it from the active target means networking now uses Apple's Foundation `NSURLConnection` implementation and its system TLS validation behavior. This still needs end-to-end certificate, TLS handshake, redirect, timeout, and API-compatibility testing on iOS 9.3.6. The old cURL/OpenSSL source and archive files may still exist in the repository tree; they are no longer referenced by the active target build phases at this checkpoint.

## Current project baseline

The checked-in Xcode project currently shows:

- `IPHONEOS_DEPLOYMENT_TARGET = 5.0`
- `VALID_ARCHS = "armv7 armv7s"`
- `TARGETED_DEVICE_FAMILY = 1` (iPhone)
- `SDKROOT = iphoneos`
- `ChatGPT-Info.plist` requires the `armv7` capability.

Apple documents that Xcode 14 removed 32-bit iOS build support and that iOS 10 was the last iOS release to launch 32-bit apps. The iPhone 4S / iOS 9.3.6 build therefore requires a compatible legacy Xcode toolchain (Xcode 13-era or earlier) and the actual project/library combination must be tested. See [Apple's 32-bit support notice](https://developer.apple.com/support/upcoming-requirements/requirement-20220606a) and [Xcode 14 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-14-release-notes).

## Audit findings — unresolved

### High priority

1. **Image upload race — code-level fix committed:** `send:` now waits for background resizing/JPEG/Base64 preparation before starting the chat request, and sends a shallow snapshot of the message array. The full-size preview is replaced by a resized image (maximum edge 1280 px) once encoding succeeds. This has passed the hosted static audit but still needs API and physical iPhone 4S testing.
2. **TLS/runtime verification:** API request code now validates HTTP status, JSON shape, provider errors, response arrays and decoded image payloads, with 60/120-second timeouts. Certificate-chain behavior, current API compatibility, cancellation and actual device connectivity remain unverified.
3. **XCTest — meaningful tests added, not yet executed:** replaced the template failure with response-converter tests and corrected the test target's stale prefix-header path. Test-bundle compilation and execution still require a compatible Xcode test environment.
4. **Build compatibility:** verify the target with the chosen legacy Xcode, SDK, and ARMv7 static dependencies. A project setting alone does not demonstrate that the app compiles or launches.

### Performance and reliability follow-ups

- Conversation persistence currently uses `NSTemporaryDirectory()`. Move saved chats to a durable app-owned directory and validate migration from existing temporary JSON files.
- `loadConversations` reads every conversation and decodes embedded Base64 images at once. Move toward lazy image decoding, small thumbnails, and bounded memory/disk caches.
- User photo attachments are now resized to a maximum 1280-pixel edge and JPEG-encoded at quality 0.72 before Base64 encoding, matching the existing `image/jpeg` data URI. Transparent images are composited onto white; preserving alpha with PNG remains a future enhancement.
- The encoded Base64 and reduced preview coexist in message memory until cleanup; continue measuring memory use and avoid unnecessary duplicate buffers or repeated decoding.
- API calls use synchronous connection calls on background queues. Add explicit request timeouts, cancellation/state handling, HTTP response inspection, and controlled retries.
- Account avatar downloads use `dataWithContentsOfURL:` without an explicit size or timeout policy.
- API keys are stored in `NSUserDefaults`; migrate credentials to Keychain-compatible storage with a safe migration path.
- Review repeated Markdown parsing and text measurement, especially during table-cell reuse on the A5 CPU.

## CI / build pipeline status

**Partially implemented.** `.github/workflows/legacy-build.yml` and `scripts/audit_legacy.py` now provide hosted static checks plus a manual-only legacy Mac ARMv7 IPA job. A separate reusable `scripts/build-ipas.sh` and `build/device-profiles.json` matrix are not yet implemented.

Recommended split:

- Hosted Linux job: repository hygiene, static source checks, plist/project validation, and workflow checks.
- Trusted legacy macOS build runner: Xcode version check, ARMv7 Release build, IPA packaging, architecture/Info.plist inspection, checksums, and artifacts.
- Cache Xcode build intermediates/DerivedData using a cache key that includes the Xcode version, profile, configuration, and project/dependency hashes. Cache only derived build output, not signed products or secrets.
- Because this is a public repository, do not run untrusted fork pull-request code on a self-hosted Mac runner. Restrict the legacy build job to trusted pushes/manual dispatch or require an explicit approval boundary. See [GitHub's self-hosted runner guidance](https://docs.github.com/en/actions/reference/runners/self-hosted-runners) and [dependency caching documentation](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching).

The first packaged target should be an unsigned or appropriately jailbreak-installable ARMv7 IPA profile for iPhone 4S / iOS 9.3.6. Validate the IPA's executable architecture and minimum OS before publishing it. No IPA has been produced or tested at this checkpoint.

## Next actions

1. Add tests around image resizing, JPEG payload construction and send ordering; execute the XCTest target on a compatible simulator/runner.
2. Replace the remaining synchronous background `NSURLConnection` calls with cancellable asynchronous requests, and harden login/avatar networking.
3. Migrate API-key storage from `NSUserDefaults` to Keychain with a safe one-time migration.
4. Build and inspect the first iPhone 4S IPA on a configured legacy-Xcode Mac runner.
5. Verify the current API models/endpoints, TLS certificate handling, and image uploads on the physical iPhone 4S.
6. Move conversation persistence to a durable app-owned directory with migration from temporary JSON files; make image loading lazy and memory-bounded.
7. Measure compressed IPA size, installed footprint, peak memory, and representative network payload sizes.

## Verification status

| Item | Status |
|---|---|
| Roadmap and feature priorities | Documented |
| Chat row lookup optimization | Committed; not yet device-benchmarked |
| Removal of insecure custom cURL backend from target | Committed; runtime TLS still needs device testing |
| Image upload ordering and JPEG MIME | Code-level fix committed; device/API verification pending |
| Persistent conversation storage | Not implemented |
| Meaningful XCTest coverage | Response-converter tests added; execution pending |
| GitHub Actions and caches | Hosted audit passed; manual Mac IPA job awaits runner |
| ARMv7 IPA artifact | Not built |
| iPhone 4S installation/runtime test | Not performed |




## Source reliability fixes — 2026-12-19

- Commit [`444fb72`](https://github.com/Gabe284/legacyAI/commit/444fb7265907a94abc50d0182e56a0ed0e836789): corrected the image-upload race. The chat request now begins only after the image data is ready, and the message array is shallow-copied before dispatch.
- Commit [`a5f4f03`](https://github.com/Gabe284/legacyAI/commit/a5f4f034dffaa861862e7270e1f7e1bb89e15c0f): photo attachments are resized off the main thread to a maximum 1280-pixel edge, JPEG-encoded at quality 0.72, and then Base64-encoded. The in-chat preview is replaced by the reduced image to reduce retained image memory. Transparency is flattened onto white; PNG/alpha preservation is not implemented.
- Commit [`3493a17`](https://github.com/Gabe284/legacyAI/commit/3493a17e96d9c5f8f69ab883b7e7a7d447a0957c): disabled the optional update checker by default because its configured endpoint uses plain HTTP. The old URL remains in the source for reference but is not contacted unless the macro is deliberately re-enabled.
- Commit [`a371f0d`](https://github.com/Gabe284/legacyAI/commit/a371f0dd0137ed5f4c9b76e5c20513d7e3d1aeb0): removed `clean` from the cached Xcode build invocation so restored DerivedData can support incremental builds rather than being deleted at the start of every build.

These source changes have not yet been compiled with a legacy Xcode or tested against the live API/device. The hosted audit is a static check, not proof of runtime correctness.





## XCTest scaffold repaired — 2026-12-19

- Commit [`3535614`](https://github.com/Gabe284/legacyAI/commit/35356140d81e00320e3a9fce759e118879d0b528): replaced the unconditional template `XCTFail` with seven tests covering valid text-message conversion, malformed/empty text responses, missing image data, non-string Base64 and invalid Base64.
- Commit [`ca083a0`](https://github.com/Gabe284/legacyAI/commit/ca083a0f3c3da885d8f4a27b3fb9c69819f0ca53): fixed the test target's `GCC_PREFIX_HEADER`, which pointed to non-existent `ChatGPT/ChatGPT-Prefix.pch`; it now references the checked-in `ChatGPT/SupportingFiles/ChatGPT-Prefix.pch`.
- Commit [`634e013`](https://github.com/Gabe284/legacyAI/commit/634e01396f9d06c3dcdbef754bb4f1113bbf64db): CI now fails if the placeholder test returns or these basic converter test cases disappear, and validates the test prefix-header path.
- Hosted audit run [50472454385](https://github.com/Gabe284/legacyAI/actions/runs/50472454385) passed on commit `6309ac4` after the workflow cache-key and deterministic Release output-path refinements.

The tests are source-authored but have **not** been compiled or run under XCTest. This checkpoint does not claim test runtime success.

## API request hardening — 2026-12-19

- Commit [`24f859c`](https://github.com/Gabe284/legacyAI/commit/24f859c3f72e265e5a6e08990bdf10e42d65ce2f): added explicit request timeouts (60 seconds for chat completions, 120 seconds for image generation), JSON root validation, HTTP status inspection, provider error extraction, and safe handling of missing/empty `choices` and `data` arrays.
- Commit [`1869d7b`](https://github.com/Gabe284/legacyAI/commit/1869d7b23b69b00ea47f40a7784a0b1015624fb5): hardened the response conversion helpers themselves. Text conversion rejects malformed assistant message objects and non-string content; image conversion validates Base64 and decoded image data, with a safe fallback caption when `revised_prompt` is absent.
- Commit [`5682c6c`](https://github.com/Gabe284/legacyAI/commit/5682c6c3345d6dd737242a441449b5bffd396525): the static audit now enforces request timeouts and response-shape checks, and verifies the converter guards.
- Hosted audit run [50472212410](https://github.com/Gabe284/legacyAI/actions/runs/50472212410) passed for commit `5682c6c`. The manual macOS IPA job was skipped, as designed, because the event was a push rather than an approved manual dispatch.

The API implementation still uses synchronous `NSURLConnection` calls on background queues. The timeouts bound waiting, but there is no cancellation token or true asynchronous progress model yet. This code has not been compiled by a legacy Xcode or exercised against the live API/on the physical phone.

## CI pipeline added — 2026-12-19

Commit: `b24a1845bd8831c66bb7d492563acb3d91c83f59` (workflow), with the audit script, build documentation, and Dependabot configuration committed immediately after it.

- Added `.github/workflows/legacy-build.yml`: GitHub-hosted Linux static audit on pushes to `master` and pull requests targeting `master`.
- Added `scripts/audit_legacy.py`: validates checked-in property lists and expected iPhone/ARMv7 project configuration, and surfaces known unresolved risks as warnings.
- Added a manual-only ARMv7 IPA job for a dedicated macOS runner labeled `legacy-xcode13-armv7`. It refuses Xcode 14 or later, builds Release with code signing disabled, verifies the ARMv7 executable and minimum OS, packages an IPA, and uploads SHA-256/build manifest files.
- Added an Xcode DerivedData cache keyed by OS/runner architecture, Xcode version, iPhoneOS SDK version, and source/project content; the IPA packager now uses the exact `Release-iphoneos/ChatGPT.app` output path.
- Added `BUILDING.md` with runner registration, dispatch, cache, artifact, and security guidance; added weekly GitHub Actions Dependabot updates.

**Security boundary:** the privileged macOS job only runs after an explicit `workflow_dispatch` from `master`; pull-request code never runs on that runner. Configure the `legacy-macos-build` environment with reviewer approval and a `master` branch rule before using it. GitHub strongly cautions against self-hosted runners on public repositories; this manual gate reduces but does not eliminate risk.

**Verification status:** multiple GitHub-hosted source/plist audit runs have passed, most recently run [50472454385](https://github.com/Gabe284/legacyAI/actions/runs/50472454385). The privileged macOS IPA job was skipped on push as designed. No self-hosted macOS runner has been registered or manually dispatched, so there is still no IPA artifact, proof that the Xcode targets compile, or iPhone 4S runtime test. The workflow does not run XCTest yet.

The image upload ordering and MIME mismatch have been fixed in code, the default plain-HTTP update check has been disabled, and response-converter tests have replaced the unconditional XCTest failure. The unlinked legacy cURL source remains for cleanup after confirming no build configuration or compatibility path still needs it.

## Updated verification status

| Item | Status |
|---|---|
| GitHub Actions source/plist audit | Added; passed on latest audit-script commit (run 50472212410) |
| ARMv7 macOS IPA build job | Added; requires labeled legacy-Xcode runner and manual dispatch |
| DerivedData cache | Configured; cache hit unverified until first rerun |
| Build instructions and runner security guidance | Documented |
| ARMv7 IPA artifact | Not built |
| Image upload ordering/MIME handling | Implemented with resized JPEG (1280 px max edge, quality 0.72); API/device verification pending |
| API response validation and request timeouts | Code-level checks committed; live API/device verification pending |
| Physical iPhone 4S testing | Not performed |

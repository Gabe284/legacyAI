# legacyAI — Feature Roadmap

This roadmap collects candidate features for the legacyAI fork of [ChatGPT for Legacy iOS](https://github.com/bag-xml/ChatGPT-for-Legacy-iOS). It draws inspiration from [CubicLM](https://github.com/CubicLM/CubicLM), [vMLX / MLX Studio](https://github.com/jjang-ai/vmlx), and [MLC LLM / MLC Chat](https://github.com/mlc-ai/mlc-llm).

The list is ordered roughly from **small, high-value improvements** to larger and more experimental work. It is a planning document, not a claim that these features are already implemented. Before each change, compare it with the current code so we extend existing functionality rather than duplicate it.

## Project constraints and priorities

- Preserve the original Objective-C / UIKit application and its legacy-device purpose.
- Keep the original iOS 6+ compatibility goal where technically possible; use the jailbroken iPhone 4S on iOS 9.3.6 (32-bit ARMv7) as an important real-device test target.
- Favor a small, responsive client that can use remote inference. Do not make modern local-LLM hardware a requirement for basic chat.
- Make advanced features optional and degrade gracefully on older iOS releases, slower CPUs, and low-memory devices.
- Keep API credentials out of logs and exported conversation files.

## Core engineering requirement — resource-aware legacy-device support

legacyAI must remain usable on devices with very different hardware budgets. Treat memory, storage, CPU, GPU, network bandwidth, display dimensions, and iOS version as first-class constraints—not as late-stage optimization.

### Device capability profiles

- [ ] Define and maintain a tested device matrix based on actual capabilities: CPU architecture, available RAM class, GPU/API capability, screen size and scale, storage constraints, and supported iOS version.
- [ ] Group devices into practical build profiles rather than generating redundant packages for every model number. Each profile should state its supported device identifiers, minimum OS, architecture(s), included assets, and enabled capabilities.
- [ ] Keep an explicit compatibility profile for the iPhone 4S (iPhone4,1; ARMv7; iOS 9.3.6) and test on real hardware.
- [ ] Detect runtime capabilities where possible; do not rely only on marketing model names. Disable or simplify expensive features when memory, graphics capability, or OS support is insufficient.

### Runtime efficiency requirements

- [ ] **RAM:** use bounded image caches, downsample images to displayed size, release temporary data promptly, paginate/lazily load conversation history, and avoid keeping entire large attachments or transcripts in memory.
- [ ] **CPU:** keep network, parsing, persistence, and expensive formatting off the main thread; reuse table cells; avoid repeated whole-transcript rendering; use bounded retries and timeouts.
- [ ] **GPU:** prefer lightweight UIKit rendering; keep blur, transparency, animated effects, and large compositing surfaces optional; avoid decoding full-resolution images just to show thumbnails.
- [ ] **Storage:** store conversations incrementally, enforce configurable cache/attachment limits, clean temporary files, compress exported archives, and avoid bundling model weights or unnecessary assets in the base app.
- [ ] **Bandwidth:** keep API payloads proportionate, resize/compress images before upload, avoid sending redundant conversation history where provider semantics permit, and provide clear progress/failure handling for slow connections.
- [ ] **Image efficiency (dedicated workstream):**
  - Maintain separate budgets for bundled app artwork, user-uploaded images, model-generated images, and cached thumbnails. Do not treat these as one image pipeline.
  - Resize images to the actual display or upload dimensions before decoding/encoding at full resolution. Generate small thumbnails for history and defer full-resolution loading until a user opens an image.
  - Choose formats by content and compatibility: JPEG for photographic images, PNG when lossless quality or transparency is required, and avoid converting everything to PNG. Prefer formats supported by the oldest target iOS version; treat WebP/HEIF/AVIF as optional only when a tested decoder or a safe fallback is available.
  - For API uploads, apply configurable maximum dimensions and quality, strip unnecessary EXIF/GPS metadata, correct orientation, and avoid re-encoding an image repeatedly. Preserve the original when the user explicitly requests it or when conversion would damage important detail/transparency.
  - For bundled assets, remove unused resolutions and duplicate artwork, use vector assets only where the deployment toolchain and runtime support them, and produce only the scale variants needed by each device profile.
  - Use content-aware compression and sensible quality targets; measure visual quality as well as byte savings. Avoid blindly lowering JPEG quality or shrinking images below the model's useful input resolution.
  - Downsample generated images for previews and store/download the original only when requested. Offer a lower-resolution option for slow connections and low-storage devices.
  - Cache by stable image identity and target size, use bounded disk and memory caches, evict old entries, and never keep multiple full-size decoded copies alive unnecessarily.
  - Record original/optimized dimensions, format, and byte size where useful; expose the resulting upload size before sending large images and handle compression failures without losing the source image.
  - Add automated tests for format decoding on supported OS versions, orientation, transparency, alpha edges, color fidelity, large-image memory pressure, and expected size budgets. Include representative small, medium, and large source images in the test fixtures.
- [ ] **Display:** support the actual screen sizes, pixel scales, orientations, safe layout areas, and text sizes of supported devices. Use responsive layouts and appropriately sized assets rather than assuming a modern iPhone screen.
- [ ] **Graceful degradation:** advanced rendering, image features, tool integrations, and other costly capabilities must be optional and fail closed when unsupported; basic text chat should remain lightweight.

### Device-specific IPA build and packaging

- [ ] Create a reproducible build script, planned path: `scripts/build-ipas.sh`, driven by a checked-in device-profile manifest (planned path: `build/device-profiles.json`).
- [ ] Generate a separate Release IPA for each supported hardware profile, with only the required CPU architecture(s), assets, resources, and capability flags for that profile.
- [ ] Include an ARMv7 legacy profile for the iPhone 4S / iOS 9.3.6. Add newer profiles only when the build toolchain and source actually support them.
- [ ] Exclude debug symbols, development-only resources, unused localizations, unused image variants, and other non-runtime files from distributable packages. Keep symbols separately for crash diagnosis.
- [ ] Package each built `.app` into a correctly structured `Payload/*.app` IPA, using reproducible naming such as `legacyAI-iPhone4s-armv7-ios9.ipa`.
- [ ] Produce a release manifest containing profile name, supported device identifiers, minimum iOS version, architectures, build/version number, compressed IPA size, and SHA-256 checksum.
- [ ] Verify every artifact before publishing: inspect the IPA contents, confirm its executable architecture(s), check its minimum OS and bundle metadata, ensure required assets are present, and reject an artifact that exceeds its profile's size budget.
- [ ] Publish per-profile artifacts separately in GitHub Releases so users download only the package intended for their device. Retain a combined source release for developers.
- [ ] Measure both compressed IPA download size and installed/uncompressed app footprint. Smaller transfer archives do not automatically mean lower runtime RAM usage or lower installed size.
- [ ] Do not generate one build per exact model when multiple models can safely share a profile. Device-specific builds should remove genuinely unnecessary content, not multiply maintenance or break compatibility.
- [ ] Keep signing separate from compilation/packaging where appropriate: provide a clearly documented unsigned build for compatible jailbreak workflows and a properly signed route where distribution requirements demand it.

**Current project baseline:** the checked-in Xcode project currently specifies `IPHONEOS_DEPLOYMENT_TARGET = 5.0`, `TARGETED_DEVICE_FAMILY = 1` (iPhone), and `VALID_ARCHS = "armv7 armv7s"`. These settings need to be verified against the actual supported device/OS matrix and available Xcode toolchains; they do not by themselves prove that every listed combination builds or runs correctly.

## Priority 1 — quick, user-visible improvements

These should be investigated first because they improve everyday use without requiring a new inference engine.

- [ ] **Conversation library improvements**
  - Store conversations durably in the app's Documents/Application Support area rather than relying on temporary storage.
  - Add full-text search, rename, pin/favorite, and simple labels or folders.
  - Add clear delete/confirmation behavior and a way to recover from accidental deletion where practical.
- [ ] **Message actions**
  - Copy and share a complete response or selected text.
  - Regenerate a response.
  - Edit and resubmit a previous user message.
  - Keep earlier revisions accessible; optionally branch a conversation from an earlier message.
- [ ] **Conversation export and backup**
  - Export individual conversations as Markdown or plain text.
  - Export/import a portable JSON archive, with validation and duplicate handling.
  - Never include API keys or other credentials in an export.
- [ ] **Better Markdown and code presentation**
  - Improve headings, lists, links, block quotes, tables, and fenced code blocks within the limits of the existing renderer.
  - Add syntax highlighting where it remains performant on older devices.
  - Add one-tap code-block copying.
- [ ] **Prompt templates**
  - Include a small set of built-in prompts and allow users to save their own.
  - Add a configurable global system prompt and, later, per-conversation instructions.
- [ ] **Read responses aloud**
  - Use the native speech APIs on OS versions that support them.
  - Hide or disable the control cleanly on older unsupported versions.

## Priority 2 — provider flexibility and local-network backends

This is a particularly useful way to benefit from powerful modern hardware without trying to run large models on a legacy phone.

- [ ] **Configurable API profiles**
  - Allow a profile to define provider name, base URL, API key, model ID, and supported request options.
  - Start with OpenAI-compatible chat-completions endpoints.
  - Add a connection-test action and model discovery when the endpoint supports a models-list endpoint.
  - Keep provider-specific request/response adapters separate; not every service that looks OpenAI-compatible is fully identical.
- [ ] **Custom model and endpoint selector**
  - Let the user choose a model per conversation and optionally pin a default model to that conversation.
  - Remember the selected provider/model when reopening a chat.
- [ ] **Connect to vMLX on a Mac**
  - Add a custom endpoint profile for a vMLX server reachable over the local network.
  - Allow the user to enter the Mac's LAN address and port rather than assuming the server is on the iPhone itself.
  - Display connection status and useful errors when the Mac is asleep, unreachable, or has unloaded the requested model.
  - This lets the iPhone act as a lightweight client while an Apple-silicon Mac performs inference.
- [ ] **Additional provider adapters**
  - Consider Anthropic-compatible and other popular APIs after the generic endpoint layer is stable.
  - Make unsupported capabilities explicit instead of silently dropping images, tool calls, or generation parameters.

## Priority 3 — distinctive chat features

These ideas are especially notable in CubicLM and could make legacyAI more than a basic API chat window.

- [ ] **Model comparison / Battle mode**
  - Send one prompt to two configured models and show their answers together.
  - Later, allow up to four contenders, including models served by a vMLX endpoint.
  - Show elapsed time and, where available, tokens per second; avoid declaring a simplistic “winner” without explaining the scoring.
- [ ] **Web-aware answers with visible sources**
  - Add an optional URL-fetch action that retrieves page text and includes it as context.
  - Show source titles/domains as tappable source chips below the answer.
  - Clearly distinguish retrieved source material from model-generated statements.
  - Prefer a trusted server-side fetch/proxy when old iOS TLS or website compatibility is a problem.
- [ ] **Portable prompt Skills**
  - Support user-imported Markdown prompt instructions, with preview, enable/disable, and delete controls.
  - Begin with manual selection; later, optionally select relevant skills based on the prompt.
  - Skills should be plain text instructions, not executable code.
- [ ] **Per-chat model pinning and labels**
  - Keep a conversation tied to its chosen provider/model unless the user changes it.
  - Allow lightweight labels and filtering in the history drawer.
- [ ] **Optional app lock**
  - Consider a local passcode gate for private conversation history.
  - Use device authentication only where available, with a fallback suitable for older devices.

## Priority 4 — advanced integrations

These are valuable, but they need more design, compatibility testing, and security review.

- [ ] **Optional jailbreak automation bridge (Siri Shortcuts MCP-inspired)**
  - Reference: [mcp-server-siri-shortcuts](https://github.com/dvcrn/mcp-server-siri-shortcuts). This is a macOS MCP server, not an iOS jailbreak tweak: it uses the macOS `shortcuts` CLI to list shortcuts, open them, run them with text/file input, and optionally publish each shortcut as a dynamically named MCP tool.
  - Build a separate, opt-in jailbreak companion for supported legacy iOS versions. The regular App Store-style app must continue to work without a jailbreak.
  - Discover and expose only user-enabled device actions as individually named tools (for example, launch an app, invoke a configured Activator action, or run a trusted local automation). Do not expose an unrestricted shell.
  - Support typed input and structured output where possible; return a clear success/error result to the assistant.
  - Provide a management screen to list, enable, disable, rename, and test exposed actions. Keep action discovery separate from action execution.
  - Require explicit user confirmation for sensitive or disruptive actions. Use a strict allowlist, per-action permissions, rate limits, and an audit log.
  - Keep the bridge local-only by default. Require pairing/authentication and encrypted transport before allowing LAN access; never expose an unauthenticated listener to Wi-Fi or the internet.
  - Implement against documented or well-understood jailbreak APIs and isolate OS-version-specific adapters. iOS 9.3.6 predates Apple's Shortcuts app integration, so this should be a native jailbreak automation bridge rather than an assumption that the macOS `shortcuts` CLI or modern iOS Shortcuts framework exists on-device.
  - Treat this as a separate advanced milestone after provider profiles and basic tool permissions are stable.

- [ ] **Tool calling and MCP-style integrations**
  - Add a permission/preview screen before enabling an external tool.
  - Show exactly which tools are available to the model.
  - Require confirmation for sensitive actions; limit tool input/output sizes and execution time.
  - Keep credentials in secure storage and never insert them into model context.
- [ ] **Code execution**
  - Investigate an explicitly sandboxed execution service rather than running arbitrary model-generated commands inside the app.
  - A remote runner or paired desktop service is more realistic than a local shell on an old iPhone.
- [ ] **Richer image workflows**
  - Improve image attachment and viewing.
  - Use remote providers for vision and image generation/editing where supported.
  - Keep large images compressed and make memory use configurable.
- [ ] **Multi-language interface**
  - Add translations incrementally, keeping the English strings as the source of truth.

## Priority 5 — research: local inference and multi-platform architecture

These are long-term experiments, not prerequisites for the legacy-device app.

- [ ] **Optional local inference backend for capable devices**
  - Evaluate llama.cpp and MLC LLM as separate backend candidates.
  - Keep the UI and conversation format independent from the inference engine.
  - Only expose a backend on devices/OS versions for which it can actually be built and accelerated.
- [ ] **MLC-inspired build strategy**
  - MLC LLM demonstrates a shared deployment engine with target-specific backends: Metal for Apple platforms, OpenCL for some Android GPUs, Vulkan/CUDA/ROCm on desktop platforms, and WebGPU/WASM in browsers.
  - Adopt the architectural lesson—one application-facing interface with platform-specific implementations—rather than assuming one unchanged binary can execute everywhere.
  - MLC's current iOS path is not a realistic baseline for the 32-bit iPhone 4S target; keep any MLC experiment separate from the ARMv7 legacy build.
- [ ] **Desktop companion / remote inference service**
  - Explore a companion service that exposes models on a Mac or PC through a documented HTTP API.
  - Keep the iOS app a thin client and make the service independently useful to other clients.

## What to borrow from each reference

### CubicLM — strongest ideas for the chat experience

Reference: [CubicLM source repository](https://github.com/CubicLM/CubicLM)

- Rich conversation management: searchable multi-session history, message copy/share/regenerate/edit, revision history, and branching.
- Model pinning per chat, chat labels, bulk selection, and export.
- “Battle Arena” comparison of multiple models on the same prompt, with a live monitor.
- Web fetching with visible source links.
- Markdown-importable Skills and MCP server connections, including connection testing and a preview of exposed tools.
- Read-aloud, optional app lock, and portable backup/restore.
- Local GGUF/LiteRT inference and on-device image generation are interesting, but their GPU/RAM requirements make them a separate experiment for legacy iOS.

### vMLX / MLX Studio — strongest ideas for a remote model host

Reference: [vMLX repository](https://github.com/jjang-ai/vmlx) · [MLX Studio information](https://vmlx.net/)

- A model browser and model/session manager.
- Multiple loaded models exposed through one API gateway, selected by model name.
- OpenAI-compatible and Anthropic-compatible APIs, plus tool calling and thinking-mode chat.
- Separate Chat, Server, Image, Tools, and API views.
- Model conversion, diagnostics, and image generation/editing.
- Persistent prefix/KV caching and memory-aware scheduling for long conversations.

For legacyAI, the most practical feature is **connecting to a vMLX server over Wi-Fi**. MLX itself is an Apple-silicon Mac inference stack, not an engine to embed in the ARMv7 iPhone app.

### MLC LLM / MLC Chat — strongest ideas for portability

Reference: [MLC LLM repository](https://github.com/mlc-ai/mlc-llm)

- A common inference/deployment interface backed by platform-specific native GPU implementations.
- Broad targets spanning iOS/iPadOS, Android, macOS, Linux/Windows, and browser deployment.
- OpenAI-compatible interfaces exposed through several client environments.

Important clarification: “cross-platform” does not mean that one universal executable or one model binary runs unchanged on every platform. The runtime and model artifacts must be built for the target platform and backend. MLC's published iOS path uses Metal; it should not be treated as a drop-in local runtime for the 32-bit iPhone 4S.

### Siri Shortcuts MCP server — strongest idea for device automation

Reference: [mcp-server-siri-shortcuts](https://github.com/dvcrn/mcp-server-siri-shortcuts)

- Lists shortcuts and identifiers, opens a selected shortcut, and runs it with optional text or file input.
- Can dynamically expose each discovered shortcut as a separate named MCP tool, making the available actions visible to the model instead of relying on one opaque generic command.
- Supports a switch to disable dynamic tool generation and an option to inject the available shortcut list into the generic run-tool description.
- The project is a macOS server that shells out to Apple's `shortcuts` CLI. It is **not itself a jailbreak tweak** and does not provide an iOS 9 implementation.
- For legacyAI, adapt the dynamic-tool pattern to a separately installed jailbreak companion and a controlled allowlist of device actions. Do not assume Apple's modern Shortcuts app/framework exists on iOS 9.
- The reference repository is GPL-3.0 licensed. Treat it as an architectural reference; review license compatibility before copying or adapting its source code directly.

## Suggested implementation order

1. Establish the tested device/resource matrix and baseline performance measurements, especially on the iPhone 4S.
2. Add the reproducible device-profile IPA build script, validation checks, size reports, and separate release artifacts.
3. Optimize the existing chat path for low RAM, CPU, GPU, storage, network, and small-screen constraints.
4. Improve durable conversation storage and history management.
5. Add message actions, revisions, and export/import.
6. Polish Markdown/code-block rendering and add prompt templates.
7. Implement configurable OpenAI-compatible endpoint profiles.
8. Connect to vMLX over the local network.
9. Add two-model comparison and web sources.
10. Add read-aloud, Skills, and optional app lock.
11. Add permissioned tool/MCP integrations, including the optional jailbreak automation bridge, and a desktop companion.
12. Reassess local inference only after the legacy app and remote-provider layer are stable.

## Reference links

- [Original application](https://github.com/bag-xml/ChatGPT-for-Legacy-iOS)
- [CubicLM](https://github.com/CubicLM/CubicLM)
- [vMLX](https://github.com/jjang-ai/vmlx)
- [MLC LLM](https://github.com/mlc-ai/mlc-llm)

# MediaSplit Pro — Master Product & Technical Specification

**Status:** Draft v1.0
**Owner:** RathTech
**Scope of this document:** Full product vision (Windows, macOS, Linux, Android, iOS) with a hardened, buildable specification for the Version 1.0 release (Windows Desktop).

---

## 1. Executive Summary

MediaSplit Pro is an offline-first media-splitting utility: it takes one large video or audio file and turns it into many smaller, correctly-named clips, with optional watermarking, without uploading anything to a server. The long-term vision is a single Flutter codebase that runs on Windows, macOS, Linux, Android, and iOS. **Version 1.0 ships Windows Desktop only**, distributed as a direct-download installer (not through the Microsoft Store).

This scope decision is deliberate, not a limitation of ambition: mobile platforms carry constraints — FFmpeg licensing under app-store review, background-execution limits, scoped storage — that are irrelevant to a sideloaded Windows app. Building Windows first, correctly, with an architecture that doesn't assume Windows-only behavior, is what makes the later mobile phases additive rather than a rewrite. Section 6 (Architecture) and Section 11 (Platform-Specific Notes) exist specifically to prevent V1.0 decisions from becoming a wall the mobile phases have to tear down.

**Confirmed scope decisions for this document:**
- V1.0 platform: Windows Desktop only. macOS, Linux, Android, iOS are roadmap phases (Section 3).
- Distribution: direct-download installer, not an app store. This unlocks a full-featured (GPL) FFmpeg build — see Section 4.1 for why this matters.
- Monetization: none in V1.0. No license server, no IAP, no account system. Fully offline, as the original PRD requires.
- Mobile background processing is explicitly out of scope for V1.0 — there is no mobile app to background yet. The design constraint is carried forward into the architecture anyway (Section 6.3), so Phase C/D don't require re-architecting the processing pipeline.

---

## 2. Target Users & Core Value Proposition

Content creators, YouTubers, social media teams, video editors, podcasters, course creators, and agencies who need to turn one long recording into many short clips — quickly, repeatably, and without touching a video editor. The value proposition is a three-click path: pick a file, pick a split rule, click start. No FFmpeg knowledge required, ever, in the primary UI.

---

## 3. Product Vision & Platform Roadmap

The product ships in phases. Each phase is a real, usable release — not a partial build waiting on the next one.

| Phase | Platforms | What's new | Depends on |
|---|---|---|---|
| **Phase A — V1.0** | Windows 10/11 Desktop | Core splitting pipeline: duration split, parts split, image/text watermark, progress tracking, cancellation, ZIP export. GPL FFmpeg build, full codec support. | — |
| **Phase B — V1.1** | + macOS, Linux | Same Flutter desktop codebase, platform-specific packaging (notarized `.dmg`, AppImage/`.deb`). Hardware-acceleration detection (VideoToolbox on macOS, VAAPI/NVENC on Linux). | Phase A architecture must already isolate FFmpeg binary resolution behind an interface (Section 6.3) |
| **Phase C — V1.2** | + Android | Foreground-service-backed processing, scoped storage (SAF) integration, LGPL-only FFmpeg build for Play Store distribution, hardware codec fallback (MediaCodec) for the encoder the GPL build loses. | Phase A/B split-calculation and job-model logic must be UI-decoupled (Section 6) so it can run headless inside a foreground service |
| **Phase D — V1.3** | + iOS | App Store distribution, LGPL-only FFmpeg (VideoToolbox hardware encode), foreground-only processing UX with a resumable/chunked job model to tolerate the OS suspending the app. | Phase C's headless job model; Section 4.2's background-execution findings |
| **Phase E — V2.0** | All platforms | Feature phase, not platform phase: format conversion, resolution/FPS conversion, subtitle burn-in, silence/scene detection. See original PRD Section 48 for the full future-feature list — unchanged by this document. | Stable core pipeline across all shipped platforms |

**Why this order:** Windows is the platform with the fewest constraints (no sandboxing, no app-store review, no background-execution ceiling), so it's the fastest path to a working product and the cheapest place to get the splitting/watermarking pipeline correct. Every constraint mobile adds (Section 4) is additive scope on top of a proven pipeline, not a redesign of it.

---

## 4. Technical Feasibility Investigation

This section exists because the original PRD's architecture (Flutter Desktop + a bundled FFmpeg binary invoked as a subprocess) does not port to mobile unmodified. Each constraint below is a real platform limit, not a hypothetical.

### 4.1 FFmpeg Distribution & Licensing — the constraint that shapes everything else

FFmpeg's default build includes GPL-licensed components (notably `libx264`, the H.264 encoder most splitting/re-encoding work depends on). GPL and app-store distribution terms are in direct tension: the FSF has published guidance that Apple's App Store terms (which add DRM and usage restrictions the GPL prohibits) are incompatible with GPL software, and in practice **no mainstream FFmpeg-based app ships GPL codecs through the App Store**. The same tension exists, less acutely, on Google Play.

This is why the distribution-channel decision in Section 1 is load-bearing:

| Distribution | Codec builds allowed | Consequence |
|---|---|---|
| Direct download (Windows V1.0) | Full GPL build (`libx264`, `libx265`, everything) | No compromise on codec support. This is what V1.0 uses. |
| App stores (Phase C/D: Play Store, App Store) | LGPL-only build — no `libx264`/`libx265` encoders | Must encode H.264/H.265 via the platform's **hardware encoder** instead (Android `MediaCodec`, iOS `VideoToolbox`, both exposed through FFmpeg's `h264_mediacodec` / `h264_videotoolbox` when built LGPL-safe, or via native platform APIs directly). Decoding and stream-copy (no re-encode) are unaffected by licensing either way. |

**Practical effect on the watermark feature (original PRD Section 19):** the "no re-encode, just stream-copy" fast path for non-watermarked splits works identically on every platform and every license build — stream copy doesn't touch the encoder. It's *only* the watermark path (which requires re-encoding) that hits the GPL/LGPL fork in the road, and only on Phase C/D.

### 4.2 Flutter/FFmpeg Ecosystem Status (verified August 2026)

The de facto standard plugin for FFmpeg-on-Flutter-mobile, **FFmpegKit** (`arthenica/ffmpeg-kit`, wrapping `ffmpeg_kit_flutter`), was **archived by its maintainer on July 2, 2026**, and is marked discontinued on pub.dev. This is directly relevant to Phase C/D planning and irrelevant to V1.0:

- **V1.0 (Windows) is unaffected.** Windows never used FFmpegKit — the PRD's own architecture calls for bundling `ffmpeg.exe`/`ffprobe.exe` and invoking them as a subprocess via `dart:io Process`, exactly like a CLI tool would. That approach has no dependency on any Flutter plugin ecosystem and does not rot when a plugin author archives a repo.
- **Phase C/D (mobile) must not repeat the FFmpegKit mistake of depending on a single third-party plugin for the processing engine.** Current community options (`ffmpeg_kit_flutter_new`, a maintained fork) exist but the ecosystem is explicitly unstable — "in 2026, all the packages are effectively unmaintained, and the alternatives are stable enough that there's no reason to wait," per current community guidance, with the recommended path being to **bundle FFmpeg's mobile build directly** (via Swift Package Manager on iOS, Gradle/CMake on Android) and call it through a thin platform channel, mirroring the desktop subprocess model instead of trusting a plugin's abstraction.
- **Architectural conclusion (binding on Section 6):** the `FFmpegService` interface must never assume "call a Flutter plugin." It must be defined as "resolve a platform-appropriate FFmpeg binary/library and invoke it," with the invocation mechanism (subprocess on desktop, native library call on mobile) swapped per platform behind that interface. This is a design constraint on V1.0's code even though V1.0 only needs the desktop implementation — it's the difference between Phase C being a new implementation of an existing interface versus a rewrite of the service layer.

### 4.3 Background Execution Constraints (why Phase D's UX differs from Phase A's)

| Platform | Background execution reality | Design implication |
|---|---|---|
| Windows | None — a desktop app keeps running as long as the process is alive, whether or not it has focus. | V1.0 processing screen can rely on the process simply continuing; "background processing" per original PRD Section 24 just means "don't block on the window having focus," which Flutter gives for free off the UI isolate. |
| Android | A **foreground service** with a persistent notification can run indefinitely with no OS-imposed time limit, as long as the user is aware processing is happening (the notification is mandatory, not optional — Android will kill silent background CPU work). | Phase C can genuinely offer "close the app, keep processing," matching the original PRD's background-processing intent. |
| iOS | Ordinary background execution is capped at roughly 30 seconds after the user leaves the app. `BGProcessingTask` can extend work, but the OS decides *when* it runs (typically requires charging + good battery/network conditions) — there is no way to guarantee a 20-minute FFmpeg job finishes uninterrupted in the background. | Phase D must be **foreground-only with a clear on-screen warning**, and the job model must be resumable/chunked (process clip N, checkpoint, process clip N+1) so a suspension mid-job doesn't corrupt output or force a full restart — this is a job-model requirement, not just a UX warning. |

This table is why the earlier scope decision explicitly deferred "best-effort background processing" for mobile rather than committing to it — Android can do it properly; iOS fundamentally cannot guarantee it, and pretending otherwise in the UI would produce silently truncated exports.

### 4.4 File System & Storage Differences

| Platform | Access model | Consequence for FileService (Section 7) |
|---|---|---|
| Windows | Unrestricted access to any path the user's account can reach. | `FileService` can use plain paths throughout, matching the original PRD's `Output Folder: C:\Users\...` examples directly. |
| macOS | Sandboxed if distributed via Mac App Store (security-scoped bookmarks required to retain folder access across launches); largely unrestricted if notarized-and-direct-distributed. | Phase B should ship notarized-direct first (matches V1.0's distribution philosophy) and treat App Store sandboxing as a later, separate distribution track. |
| Linux | Unrestricted, standard POSIX permissions. | No special handling beyond respecting `$HOME`/XDG directories for defaults. |
| Android | **Scoped Storage** (Android 10+) — no arbitrary filesystem paths; output must go through `MediaStore` or the Storage Access Framework (SAF), and input file selection returns a content URI, not a path FFmpeg can open directly. | Phase C's `FileService` needs an Android-specific path that copies/streams via SAF `content://` URIs into app-scoped storage before FFmpeg touches them, and pushes finished output back out through `MediaStore` so it's visible in the user's gallery/file manager. This is materially different code, not a config flag. |
| iOS | Sandboxed per-app container; user-visible file access only through the Files app / `UIDocumentPicker`, backed by security-scoped URLs. | Similar shape to Android's SAF problem: Phase D's `FileService` needs an iOS-specific implementation using security-scoped bookmarks. |

### 4.5 Hardware Acceleration Availability

| Platform | Available accelerators | Notes |
|---|---|---|
| Windows | NVENC (NVIDIA), Quick Sync (Intel), AMF (AMD) | Matches original PRD Section 30 exactly; detect via `ffmpeg -encoders` / `ffmpeg -hwaccels` at runtime, never assume presence. |
| macOS | VideoToolbox | Apple Silicon and Intel Macs both expose it; also the *only* legally-clean H.264/H.265 encoder path for App-Store-distributed builds. |
| Linux | VAAPI (Intel/AMD), NVENC (NVIDIA) | Availability varies far more by distro/driver than Windows; fallback to CPU (`libx264`, software) must always work. |
| Android | MediaCodec (hardware) | Required encode path for Play-Store-distributed (LGPL) builds per Section 4.1. |
| iOS | VideoToolbox (hardware) | Required encode path for App-Store-distributed (LGPL) builds per Section 4.1. |

All hardware acceleration is an optimization with mandatory CPU fallback, on every platform — never a hard dependency. This matches the original PRD's Section 30 requirement and extends it unchanged to mobile.

---

## 5. Technology Stack

| Layer | V1.0 (Windows) | Later phases |
|---|---|---|
| UI framework | Flutter Desktop (Windows target) | Same Flutter codebase, additional build targets (macOS, Linux, Android, iOS) |
| Media processing engine | Bundled `ffmpeg.exe`, invoked via `dart:io Process`, full GPL build | Desktop: same model. Mobile: bundled FFmpeg mobile build via native platform channel (Section 4.2) — never a third-party Flutter plugin as the sole dependency |
| Media inspection | Bundled `ffprobe.exe`, invoked via `dart:io Process`, JSON output parsed | Same pattern per platform |
| State management | `flutter_bloc` (Cubit/Bloc) — matches the CLAUDE.md project convention (`BlocProvider` at the appropriate scope, one state object per change) | Unchanged |
| Local storage / job history | `sqflite`/`drift` or plain JSON — deferred decision, not required for V1.0's core pipeline (no job history requirement in scope) | Re-evaluate if job history/resume (Phase D requirement, Section 4.3) needs structured persistence |
| ZIP export | `archive` package (pure Dart, no native dependency) | Unchanged |
| Packaging | Windows installer (`.msix` or Inno-Setup-style `.exe`), bundling `ffmpeg.exe`/`ffprobe.exe` relative to the install directory | macOS: notarized `.dmg`. Linux: AppImage/`.deb`. Android: signed `.apk`/`.aab`. iOS: signed `.ipa`. |

---

## 6. System Architecture

### 6.1 Layering

Clean Architecture + MVVM, exactly as the original PRD specifies (Section 40), with one addition made necessary by Section 4: a **Platform Capability layer** sits between the Domain layer and the Data layer so that "how do I run FFmpeg" and "where do I write files" are resolved per-platform without leaking platform `if`s into business logic.

```
Presentation (screens, widgets — Bloc/Cubit consumers only, no FFmpeg calls, no file I/O)
        │
ViewModel / Controller (Bloc/Cubit — orchestrates use cases, holds UI state)
        │
Domain (use cases: CalculateSplitPlan, BuildWatermarkFilter, ValidateDiskSpace — pure logic, no I/O)
        │
Data (SplitService, WatermarkService, FileService, ZipService — implement domain interfaces)
        │
Platform Capability layer (FFmpegRunner, FFprobeRunner, StorageAccessor — one implementation per OS)
        │
OS: Process/subprocess (Windows/macOS/Linux) │ Native platform channel (Android/iOS)
```

The rule this enforces: **no FFmpeg command string and no raw file path ever appears inside a widget or a Bloc.** Business logic (how many clips, what filter graph a watermark config produces) is platform-agnostic and unit-testable without a device. Only the bottom layer changes per platform.

### 6.2 Platform Capability Layer (the piece V1.0 must get right for Phase B–D to be additive)

Two interfaces, each with a V1.0 (Windows) implementation and stub points for later phases:

- **`FFmpegRunner`** — `Future<ProcessHandle> run(FFmpegCommand command, {onProgress, onLog})`. Windows implementation: spawn `ffmpeg.exe` as a subprocess, parse `-progress pipe:1` output for progress events, expose cancellation via process kill. Mobile implementations (Phase C/D) satisfy the same interface via native library calls instead of a subprocess — the Domain and Data layers above this interface do not know or care which one is active.
- **`StorageAccessor`** — `Future<Uri> resolveInputSource(...)`, `Future<Uri> resolveOutputTarget(...)`. Windows implementation: pass-through to plain file paths. This is the seam Section 4.4's scoped-storage/security-scoped-bookmark handling plugs into later without touching `SplitService` or `WatermarkService`.

### 6.3 Job Model (why "headless" matters even though V1.0 has no headless requirement)

`ProcessingJob` (Section 8) is modeled as a state machine independent of any UI: `queued → running → (paused) → completed | failed | cancelled`, driven by the Domain layer, observed by the Presentation layer — not driven by it. Concretely: the Bloc subscribes to job state; it does not own the job's lifecycle. This is what lets Phase C run the exact same job logic inside an Android foreground service (which has no UI at all while backgrounded) without rewriting `SplitService`. It costs nothing extra to build this way in V1.0 — it's the same effort as building it Bloc-owned — so it's a default, not a stretch goal.

---

## 7. Core Services

| Service | Responsibility | V1.0 notes |
|---|---|---|
| `FFmpegService` | Builds FFmpeg command lines (split, watermark filter graphs, hardware-accel flags) and executes them via `FFmpegRunner`. Never constructs raw shell strings from unsanitized input — file paths and text-watermark content are passed as argument arrays, not interpolated into a shell string, to avoid command injection. | Stream-copy path (`-c copy`) for no-watermark splits; full decode/filter/encode path when watermark is enabled, per original PRD Section 19. |
| `FFprobeService` | Extracts duration, resolution, codecs, frame rate, bitrate via `ffprobe -print_format json`. | Parses JSON, not human-readable text output — avoids locale/version-format fragility. |
| `SplitService` | Calculates split points (by duration or by part count), builds the ordered list of output-clip jobs, generates filenames per the naming rules in Section 9. | Final-part remainder handling (original PRD Section 11) implemented here as pure logic, unit-tested without touching FFmpeg. |
| `WatermarkService` | Translates a `WatermarkConfig` into an FFmpeg filter-graph string (`drawtext`/`overlay`, position, opacity, scale). | Position presets (Section 9) map to fixed `overlay=x:y` expressions; opacity via `format=rgba,colorchannelmixer=aa=<value>`. |
| `FileService` | File selection, output-folder creation, collision handling (overwrite/skip/new-folder/auto-rename), disk-space check, temp-file cleanup. | Uses `StorageAccessor` (Section 6.2) for the platform-variable parts; everything else is plain `dart:io`. |
| `ZipService` | Post-processing ZIP creation from completed output files, with its own progress reporting. | Runs after job completion; never touches originals. |

---

## 8. Data Models

```
MediaFile
    path, name, sizeBytes, duration, width, height,
    videoCodec, audioCodec, frameRate, bitrate

SplitConfig
    method (byDuration | byParts)
    duration            // when method == byDuration
    numberOfParts       // when method == byParts
    namingMode (sequential | timestamp)   // timestamp mode: architecture-ready, not required for V1.0 UI

WatermarkConfig
    enabled
    type (image | text)
    imagePath            // when type == image
    text, fontSize        // when type == text
    position (9 presets, default bottomRight)
    opacity (0.0–1.0, default 0.7)
    scalePercent
    marginPx

ProcessingJob
    id, sourceFile, outputFolder, splitConfig, watermarkConfig
    status (queued | running | paused | completed | failed | cancelled)
    progress (currentClip, totalClips, overallPercent, speedMultiplier, elapsed, etaEstimate)
    completedFiles: List<Uri>
    failedFiles: List<{Uri, errorReason}>
```

`ProcessingJob.status` is the state machine referenced in Section 6.3.

---

## 9. Core Workflow & Screens

Unchanged from the original PRD (Section 35): Home → Media Details → Split Configuration → Watermark Configuration → Output Configuration → Processing → Results. The dedicated per-job output subfolder convention (`MediaSplit/Lecture_2026-08-08/`) carries forward unchanged — see the original PRD Sections 21–22 for that example.

**Output clip naming (supersedes original PRD Section 20):** clips are named sequentially as `Part-<N>.mp4` — `Part-1.mp4`, `Part-2.mp4`, … `Part-360.mp4` for a 2-hour video split every 20 seconds — independent of the source filename and with no zero-padding, regardless of clip count. The output container is always `.mp4` regardless of the source file's container (e.g. a `.mkv` source still produces `.mp4` clips): upload targets like Instagram reject non-MP4 containers outright, so matching the source extension previously produced clips real upload targets refused. This applies uniformly to video and audio outputs and to every split job, including each file in a batch (each file's own dated output subfolder keeps `Part-1`, `Part-2`, … from different source files from colliding on disk). Implemented in `SplitService._fileName`.

---

## 10. Feature Scope by Phase

**V1.0 (Windows) — required, matches original PRD Section 47 exactly:**
MP4 + MP3 support, media analysis, split by duration, split by number of parts, image watermark, text watermark, watermark position/opacity, output folder selection, output naming with collision handling, real-time progress tracking, cancel processing, disk-space and corrupted-file error handling, large-file support without full in-memory loads, offline processing, open-output-folder, ZIP export, original-file protection.

**Explicitly deferred out of V1.0** (present in the original PRD as "future" or "not required for V1.0," carried forward unchanged):
Split by file size (architecture must not block it — the `SplitConfig.method` enum is already open to a third variant), timestamp-based naming (model field exists, UI does not), hardware-acceleration UI controls (detection logic can land in V1.0 per Section 4.5, but exposing accelerator choice to the user is Advanced Settings, not core-path), batch processing UI for multiple files at once (single-file V1.0 first; the `ProcessingJob` model is already file-scoped so a queue of jobs is additive later, not a redesign).

**V1.1–V1.3 (Phase B/C/D):** macOS/Linux desktop parity, then Android, then iOS — each phase's platform-specific engineering is Section 4's investigation turned into implementation. No new user-facing features; same core pipeline, new platforms.

**V2.0+:** unchanged from original PRD Section 48 (format conversion, resolution/FPS conversion, subtitle burn-in, thumbnail/contact-sheet generation, social presets) and the "Future AI Features" list (highlight detection, silence/scene detection, auto-generated shorts, subtitle generation). Out of scope for this document's detailed design.

---

## 11. Platform-Specific Implementation Notes

### 11.1 Windows (V1.0 — build this now)
- Bundle `ffmpeg.exe` and `ffprobe.exe` under the install directory (e.g., `<install>\bin\`), located relative to the running executable's path — never a hardcoded machine path, matching the original PRD's Rule 16.
- Full GPL FFmpeg build (Section 4.1) — no codec compromises.
- No sandboxing, no scoped storage — `FileService`'s Windows `StorageAccessor` implementation is close to a no-op pass-through.
- Hardware accel: detect NVENC/Quick Sync/AMF via `ffmpeg -hwaccels` at first launch, cache the result, always fall back to CPU (`libx264`) on failure mid-job, not just at detection time.
- Packaging: `.msix` (preferred — Windows-native install/update story) or a signed Inno Setup `.exe` installer. Either way, code-sign the binary; unsigned installers trigger SmartScreen friction that materially hurts first-run trust for a new product.

### 11.2 macOS / Linux (Phase B — design for, don't build yet)
- Same Flutter desktop codebase; packaging and code-signing/notarization are the majority of the new work, not application logic.
- macOS: notarize for Gatekeeper; ship outside the Mac App Store first (matches the direct-distribution decision in Section 1) to avoid sandboxing/security-scoped-bookmark complexity until there's a reason to take it on.
- Linux: no single dominant package format — AppImage covers the most distros with least friction; `.deb` as a secondary target if there's demand.

### 11.3 Android (Phase C — design for, don't build yet)
- LGPL-only FFmpeg build (Section 4.1) for Play Store distribution; MediaCodec hardware encode required as the `libx264` replacement.
- Scoped Storage / SAF integration in `FileService`'s Android `StorageAccessor` (Section 4.4) — this is genuinely new code, not a config change.
- Foreground service with a persistent, mandatory progress notification (Section 4.3) — required both by the UX goal ("keep processing while I do other things") and by Android's own background-execution rules.
- FFmpeg invocation via bundled native library + platform channel, not a third-party plugin as the sole dependency (Section 4.2).

### 11.4 iOS (Phase D — design for, don't build yet)
- LGPL-only FFmpeg build, VideoToolbox hardware encode (Section 4.1).
- Foreground-only processing with an explicit on-screen "keep this open" warning (Section 4.3) — do not promise background completion the OS can't guarantee.
- Resumable/chunked job execution (Section 6.3's job-state-machine design pays for itself here) so an OS-forced suspension mid-job doesn't corrupt or silently truncate output.
- Security-scoped bookmarks for file access (Section 4.4) in the iOS `StorageAccessor` implementation.
- App Store review risk: media-processing apps with background claims get extra scrutiny — the foreground-only stance is also the safer review posture, not just an engineering concession.

---

## 12. Performance & Large-File Handling

Unchanged principle from the original PRD (Sections 29–30): FFmpeg operates directly on the file path/stream; Flutter never reads a full media file into Dart-managed memory. Stream-copy (no re-encode) is the default whenever no watermark is requested, which is also the common case — this is the single biggest performance lever in the product and should be treated as the default code path, with the re-encode path as the explicit opt-in triggered by `WatermarkConfig.enabled`.

Disk-space verification before starting a job (estimate output size from source duration/bitrate × clip count, compare to available space, warn per original PRD Section 31) is a hard gate before V1.0's `START SPLITTING` button does anything irreversible.

---

## 13. Error Handling & Logging

Unchanged from the original PRD Section 32 (invalid file, corrupted file, unsupported codec, insufficient storage, permission error, FFmpeg failure) — each maps to a user-friendly message in the Presentation layer while the raw FFmpeg stderr/exit code is written to `logs/processing.log` (Section 44) for debugging. Per the global Flutter conventions this project follows: no swallowed exceptions, no bare `catch` without handling, no `!` null-assertion as a substitute for a real null check.

---

## 14. Security & Privacy

Unchanged from the original PRD Section 43: no upload, no mandatory account, no analytics on media content. One addition specific to this document's scope: because `FFmpegService` builds command lines from user-supplied text (watermark text, file names), arguments must be passed as an array to the process (`Process.start(exe, [arg1, arg2, ...])`), never concatenated into a shell string — this is what actually prevents command injection via a crafted filename or watermark text, and it's the same discipline on every platform.

---

## 15. Testing Strategy

Per the project's testing conventions (unit tests for Bloc/Cubit state transitions and pure Domain logic — `SplitService`'s duration/part-count math is fully unit-testable without FFmpeg; widget tests for screen-level behavior; integration tests for the real FFmpeg subprocess path against small/medium/large sample files, per the original PRD's Definition of Done in Section 53). Golden tests are not a priority for this product — there's little visual-regression surface compared to the processing-correctness surface (clip count, clip duration, watermark placement).

---

## 16. Acceptance Criteria

The original PRD's AC-01 through AC-20 (Section 50) apply to V1.0 unmodified — they were already platform-agnostic in phrasing. No mobile-specific acceptance criteria are defined in this document because no mobile phase is in active development; Phase C/D should each get their own acceptance-criteria addendum when they're scoped, informed by Section 4's constraints (e.g., Phase D needs an AC for "a job survives app suspension without corrupting output," which V1.0 has no equivalent of).

---

## 17. Development Priority (V1.0)

Unchanged from the original PRD Section 52: Project Setup → Flutter Desktop UI → FFmpeg/FFprobe Integration → Media Metadata → Duration-Based Splitting → Number-of-Parts Splitting → Watermark System → Progress Tracking → Cancellation & Error Handling → Output Management → ZIP Export → Batch Processing → Performance Optimization → Testing → Windows Packaging. This document changes *what surrounds* that sequence (Sections 3–4, 6, 11), not the sequence itself.

---

## 18. Definition of Done (V1.0)

Unchanged from the original PRD Section 53, scoped to Windows only per this document's Section 1 decision. Mobile phases each get their own Definition of Done when scoped.

---

## 19. Risks & Open Questions

| Risk | Why it matters | Mitigation / owner action |
|---|---|---|
| FFmpeg mobile ecosystem instability (Section 4.2) | The plugin ecosystem Phase C/D would naturally reach for is actively eroding; picking wrong now means a rewrite later. | Resolved architecturally in Section 6.2 — `FFmpegRunner` interface insulates the rest of the app. No action needed until Phase C is scoped, at which point re-verify the current best native-bundling approach; this space moves fast. |
| GPL FFmpeg build shipped via direct download only | If the distribution decision (Section 1) is ever revisited toward app-store distribution for Windows (e.g., Microsoft Store) without also switching the FFmpeg build, it creates a licensing problem. | Flag any future "let's also list on the Microsoft Store" decision as requiring a build-config review against Section 4.1 before shipping. |
| iOS background-suspension mid-job (Section 4.3) | Without the resumable job model, a suspended job could produce a corrupted or silently incomplete clip that the UI reports as failed-but-partial. | Section 6.3's checkpointed job design is the mitigation; Phase D must not skip it as a "we'll add it later" shortcut. |
| Watermark re-encode performance on lower-end hardware (all platforms) | Re-encoding hundreds of clips is CPU-bound; a 10-hour source with a 20-second split and watermark enabled is ~1800 clips, each requiring a full decode/filter/encode pass. | No mitigation beyond what's already specified (hardware-accel detection with CPU fallback, Section 4.5) — this is flagged as an open performance question to validate empirically once V1.0's watermark path is built, not solved on paper. |

---

## Appendix A — Relationship to the Original PRD

This document supersedes the original PRD's platform framing (which specified Windows-only without addressing how a future mobile release would be architected) while leaving its product-level detail — screen layouts, exact UI copy examples, naming conventions, the full V1.0 requirement list, the V1.1/V1.2/V2.0 feature roadmap — intact and referenced rather than duplicated. Where this document is silent on a detail (e.g., exact processing-screen copy), the original PRD is the source of truth.

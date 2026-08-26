# Watermark Frame & Placement Editor — Feature Plan

**Status:** v1.5 — all four phases implemented and verified (Section 7/8). This document is now a record of the shipped design, not a plan for unbuilt work. (v1.5: the part label's exact text was revised from `PartN` to `Part - N` per user feedback.)
**Companion to:** `docs/MEDIASPLIT_PRO_MASTER_SPEC.md` (this document extends Section 7 `WatermarkService`, Section 8 `WatermarkConfig`, and Section 9's wizard flow; it does not replace them).
**Trigger:** User request to (1) let a split job target a specific output frame size (original / Instagram Reel / manual) with a visual drag-zoom-rotate placement editor for where the source video sits inside that frame, and (2) add an independent, auto-incrementing "Part - 1/Part - 2/.../Part - N" text label burned into each clip, positioned on the same visual editor.

---

## 1. Requirements Recap (so we can confirm we're building the right thing)

Restating the request in plain terms before any design, so a misunderstanding surfaces now, not after implementation:

1. **Frame size selection**, available wherever watermark/frame settings live. Three modes:
   - **Original** — output stays at the source video's native width × height (today's behavior — no letterboxing, stream-copy still available when nothing else needs re-encoding).
   - **Instagram Reel** — output frame is fixed at Reels' target size (1080×1920, 9:16 portrait).
   - **Manual** — user types a custom width × height.
2. **Visual placement editor**: once a frame size is chosen, show a box representing that frame (to scale), and *inside* it a black box representing the real video's aspect ratio. The user can drag (reposition), pinch (zoom in/out), and rotate that black box within the frame box — like Instagram's or CapCut's "fit to canvas" screen — and the chosen placement is saved.
3. **Part-number label**: a separate on/off toggle. When on, a preview "Part - N" text appears on the same canvas; the user drags it to wherever they want. On save, that position is remembered. At render time, clip 1 gets "Part - 1" burned in, clip 2 gets "Part - 2", … up to however many clips the split produces — independent of (and combinable with) the existing image/text watermark.

**Confirmed decisions (Section 9 has the full list):** rotation is free-angle, not limited to 90° steps; frame placement + watermark + part-label all live on **one combined screen** (the existing Watermark Configuration screen), not a separate wizard step; only the Instagram Reel preset (1080×1920, 9:16) is needed for now; fitting the video into the frame is done by the user manually dragging/zooming (no separate one-tap "Fill" button needed); the part label is always the literal `Part - N` (revised from the original no-space `PartN` per user feedback after Phase 3 shipped — no zero-padding either way), white text on the frame's black background; all three features (frame, watermark, part-label) can be enabled simultaneously.

---

## 2. Why This Is Bigger Than It Looks

Two things make this more than "add a few fields to `WatermarkConfig`":

- **It's a second, independent overlay system.** The part-number label must work whether or not the existing text/image watermark is enabled, and must render *different text per clip* ("Part - 1", "Part - 2", …). Every current piece of watermark plumbing (`WatermarkFilterBuilder`, the `textfile=` mechanism just fixed for the main watermark, `JobRunner`'s once-per-job file write) was built assuming **one static overlay, written once before the clip loop**. The part label breaks that assumption on purpose — it needs a *fresh text file per clip*.
- **The frame/canvas step forces the same re-encode path watermarking already does.** Resizing/padding/repositioning/rotating the source into a target canvas cannot be a stream copy (`-c copy`) — it always needs `rotate`/`scale`/`pad` filters, so choosing a non-Original frame size disables the fast path exactly like enabling a watermark does today (`JobRunner`/`FFmpegCommandBuilder` already encode this rule for watermarks; the frame step is a second, independent trigger for the same rule).

So this plan treats the feature as **three composable filter-graph stages** (frame placement → main watermark → part label), each optional, that `FFmpegCommandBuilder` must be able to chain in the right order for a single clip — not three unrelated features bolted on separately.

---

## 3. Data Model Changes

### 3.1 New: `FrameConfig` (`lib/domain/models/frame_config.dart`)

```dart
enum FrameSizeMode { original, instagramReel, manual }

class FrameConfig extends Equatable {
  const FrameConfig({
    this.mode = FrameSizeMode.original,
    this.manualWidth = 1080,
    this.manualHeight = 1920,
    this.offsetXPercent = 0.5,   // video's center, as a fraction of frame width (0.0 left .. 1.0 right)
    this.offsetYPercent = 0.5,   // as a fraction of frame height
    this.scale = 1.0,            // 1.0 = video scaled to exactly fit inside the frame (no crop, no crop-fill)
    this.rotationDegrees = 0.0,  // free-angle, 0.0–360.0 — confirmed in Section 9, not limited to 90° steps
  });

  final FrameSizeMode mode;
  final int manualWidth;   // only read when mode == manual
  final int manualHeight;

  final double offsetXPercent;
  final double offsetYPercent;
  final double scale;
  final double rotationDegrees;

  /// Resolves to null when [mode] is [FrameSizeMode.original] — the frame
  /// step is skipped entirely and the existing stream-copy fast path stays
  /// available, exactly like a disabled watermark today.
  (int, int)? targetSize(int sourceWidth, int sourceHeight) => switch (mode) {
        FrameSizeMode.original => null,
        FrameSizeMode.instagramReel => (1080, 1920),
        FrameSizeMode.manual => (manualWidth, manualHeight),
      };

  // ...copyWith/props omitted for brevity, same pattern as WatermarkConfig.
}
```

Why `offsetXPercent`/`offsetYPercent`/`scale` instead of raw pixels: the same config must apply uniformly across every clip of a job (all clips share one source resolution, so this is fine per-job) *and* must be trivially testable/serializable without depending on the live widget's screen pixels. Percent-of-frame is also exactly what the canvas widget's gesture math naturally produces (Section 6).

### 3.2 New: `PartLabelConfig` (`lib/domain/models/part_label_config.dart`)

```dart
class PartLabelConfig extends Equatable {
  const PartLabelConfig({
    this.enabled = false,
    this.xPercent = 0.5,
    this.yPercent = 0.9,     // defaults near the bottom-center of the frame
    this.fontSize = 32,
    this.opacity = 0.9,
  });

  final bool enabled;
  final double xPercent;
  final double yPercent;
  final double fontSize;
  final double opacity;

  // ...copyWith/props omitted for brevity.
}
```

Deliberately its own class, not a field bolted onto `WatermarkConfig` — it has its own enabled flag, its own position, and (per Section 4) its own *dynamic* text-file lifecycle in `JobRunner`. Text content is not stored here: it's always `'Part${clip.index}'`, computed at render time from the existing `ClipSpec.index` (`split_service.dart` already numbers clips 1..N — the label reuses that, it does not duplicate the numbering logic).

### 3.3 `ProcessingJob` gains two new required fields

```dart
class ProcessingJob extends Equatable {
  const ProcessingJob({
    ...
    required this.frameConfig,
    required this.partLabelConfig,
    ...
  });
  final FrameConfig frameConfig;
  final PartLabelConfig partLabelConfig;
  ...
}
```

`WizardState`/`WizardCubit` gain matching fields and setters (`setFrameConfig`, `setPartLabelConfig`), following the exact pattern `watermarkConfig`/`setWatermarkConfig` already establish.

---

## 4. FFmpeg Pipeline Design

### 4.1 The three stages, in filter-chain order

For one clip, the full `-vf`/`-filter_complex` value is built by chaining, in this order:

1. **Frame stage** (optional — only when `frameConfig.mode != original`; implemented as `FrameFilterBuilder`, `lib/data/services/frame_filter_builder.dart`):
   - `rotate=<radians>:ow=<rotatedW>:oh=<rotatedH>:c=black` first, if `rotationDegrees != 0` — free-angle rotation (confirmed in Section 9, not limited to 90° steps). FFmpeg's `rotate` filter needs radians, so `rotationDegrees` is converted (`degrees * pi / 180`) at the point this filter string is built. Rather than relying on FFmpeg's own `rotw()`/`roth()` expressions, `ow`/`oh` are literal integers computed by the *same* Dart function used for the canvas widget's layout math (Section 4.2) — one implementation, not two independently re-deriving the same formula — so nothing gets clipped at the corners; any newly-exposed corner area is filled with `c=black`, matching the frame's own black background rather than introducing a visually distinct fill. Every later step operates on these post-rotation dimensions.
   - `scale=<renderedW>:<renderedH>` — scales the (possibly rotated) source to its final rendered size (the frame-fit scale with the user's manual zoom already applied, computed in Dart — Section 4.2). Since Dart already guarantees this is aspect-correct, no `force_original_aspect_ratio` option is needed.
   - `pad=<padW>:<padH>:<padX>:<padY>:color=black` then `crop=<frameW>:<frameH>:<cropX>:<cropY>` — **two steps, not one**, because a plain `pad` alone only handles the video being *smaller* than the frame (letterboxing). Once `scale` lets the user zoom in past the frame's bounds (cropping out black bars entirely, which Section 9 confirms is the intended way to "fill" the frame — no separate one-tap button), the rendered video can be *larger* than the frame on one or both axes, which `pad` cannot place directly (its output must be >= its input). Padding to an intermediate canvas sized to the union of "frame" and "rendered video" on each axis, then cropping the exact frame-sized window back out, handles both cases with one formula and no branching — see Section 4.2's `padWidth/padHeight/padX/padY/cropX/cropY` fields. This is what makes the "black box" the user described: `pad`'s own fill *is* that black box wherever the video doesn't reach every edge, and `crop` is a no-op whenever the video already fits inside the frame without zooming.
2. **Main watermark stage** (optional — existing `WatermarkFilterBuilder`, unchanged in spirit): `drawtext=...:textfile=...` for text, or the existing `scale2ref`/`overlay` graph for image.
3. **Part-label stage** (optional — new): a second, independent `drawtext=...:textfile=...`, using the *frame's* `w`/`h` (post-crop, if the frame stage ran) so its position is relative to the final canvas, not the pre-frame-stage video.

Simple case (no image watermark): stages 1–3 all chain with `,` into a single `-vf` string, exactly like today's text-watermark case. Image watermark forces `-filter_complex` (it already does, for its two-input `scale2ref`/`overlay` graph) — when frame or part-label is also active, the frame stage becomes a filter applied to `[0:v]` *before* the existing `overlay` step, and the part label becomes a `drawtext` applied *after* the `overlay` step (spliced onto `[outv]`, producing `[labeled]`, which becomes the new map target), both spliced into the same graph. ✅ **Done** — this turned out to need no more than straightforward string splicing in `FFmpegCommandBuilder` once the frame and part-label stages both existed; verified against real ffmpeg with all three (frame, image watermark, part label) active simultaneously (Section 10).

### 4.2 Percent → pixel math (shared by the FFmpeg builder and the canvas widget)

Given source dimensions `(sw, sh)`, target frame `(fw, fh)`, and `FrameConfig.scale`/`rotationDegrees`:

```
// 1. Rotation changes the video's own bounding box first — a rotated
//    rectangle's enclosing box is wider/taller than the original unless
//    the angle is a multiple of 90°. Must mirror FFmpeg's own rotw()/roth().
a = rotationDegrees * pi / 180
rotatedW = |sw * cos(a)| + |sh * sin(a)|
rotatedH = |sw * sin(a)| + |sh * cos(a)|

// 2. Fit that rotated bounding box inside the frame, then apply the
//    user's manual zoom on top.
fitScale = min(fw / rotatedW, fh / rotatedH)   // scale that exactly fits the (rotated) video inside the frame, no crop
renderedScale = fitScale * config.scale         // config.scale is the user's manual zoom, applied ON TOP of the natural "fit" scale
renderedW = rotatedW * renderedScale
renderedH = rotatedH * renderedScale

// 3. Position (in frame-relative coordinates) so the video's CENTER sits at
//    (offsetXPercent, offsetYPercent). x/y can go negative, or the video can
//    extend past the frame's far edge — both happen once scale zooms the
//    video in past the frame's bounds (cropping, not letterboxing).
x = (fw * config.offsetXPercent) - renderedW / 2
y = (fh * config.offsetYPercent) - renderedH / 2

// 4. An intermediate pad canvas spanning the union of [0, frameSize] and
//    [x, x + renderedSize] on each axis is always >= both the frame and the
//    rendered video, so `pad` (output must be >= input) can always place
//    the video at a non-negative offset within it; `crop` then cuts the
//    exact frame-sized window back out at the matching non-negative
//    offset. One formula handles every case — video fully inside the frame
//    (pad only, crop is a no-op) and video overflowing one or both edges
//    (crop actually trims) — with no branching between them.
unionLeft = min(0, x); unionTop = min(0, y)
padW = max(fw, x + renderedW) - unionLeft
padH = max(fh, y + renderedH) - unionTop
padX = x - unionLeft;  padY = y - unionTop
cropX = -unionLeft;    cropY = -unionTop
```

This exact formula is implemented **once**, as a pure, unit-tested function (`lib/core/frame_placement_math.dart`, `FramePlacementMath.compute`), and used by *both* `FrameFilterBuilder` (to build the `rotate`/`scale`/`pad`/`crop` filter args) and `FrameCanvasEditor` (Section 6, to lay out the black box on screen and to convert a drag/scroll/rotate-slider interaction back into `offsetXPercent`/`offsetYPercent`/`scale`/`rotationDegrees`). Duplicating this math between UI and FFmpeg command building is exactly the kind of drift that would make "what you see" stop matching "what you get" — it must be one function, not two. Since the user confirmed free-angle rotation is required (Section 9), this math cannot take the 90°-multiple shortcut (simple width/height swap) — it has to do the full trigonometric bounding-box calculation for every angle, which is also why this is called out as the feature's main added complexity (Section 11). Verified end to end against the real bundled ffmpeg.exe (Section 10): a manual frame size with `scale=1.3` (zoomed in past the natural fit, exercising the crop path), an off-center offset, and a 15° rotation all produced clips whose `ffprobe`-reported dimensions matched the target frame exactly.

### 4.3 Part-label filter (per clip)

```dart
'drawtext='
  "fontfile='...'":"
  "textfile='<per-clip part-label temp file>'":"
  'expansion=none:'
  'fontsize=${config.fontSize.round()}:'
  "fontcolor=white@${config.opacity.toStringAsFixed(2)}:"
  'x=${(frameW * config.xPercent).round()}-text_w/2:'
  'y=${(frameH * config.yPercent).round()}-text_h/2'
```

Reuses the exact `textfile=`/`expansion=none` approach the main watermark now uses (`watermark_filter_builder.dart`) — no new escaping design needed, just a second `drawtext` instance with its own file and position.

---

## 5. `JobRunner` Changes — the Part-Label's Per-Clip Text File

This is the one piece of existing, working code that must change shape, not just extend. Today (`job_runner.dart`, lines ~74–85):

```dart
final watermarkTextContent = _watermarkFilterBuilder.textFileContent(initialJob.watermarkConfig);
final watermarkTextPath = p.join(Directory.systemTemp.path, 'mediasplit_pro_watermark_${initialJob.id}.txt');
if (watermarkTextContent != null) {
  await _storageAccessor.writeTextFile(watermarkTextPath, watermarkTextContent);
}
// ...written ONCE, before the `for (final clip in clips)` loop — correct for a static watermark.
```

The part label needs the equivalent write **inside** the loop, once per clip, before that clip's `Process.start`:

```dart
final partLabelPath = p.join(Directory.systemTemp.path, 'mediasplit_pro_partlabel_${initialJob.id}.txt');

for (final clip in clips) {
  if (_cancelRequested) break;

  if (initialJob.partLabelConfig.enabled) {
    await _storageAccessor.writeTextFile(partLabelPath, 'Part${clip.index}');
  }
  // ...existing buildSplitCommand call, now also passing partLabelPath when enabled...
}
```

Cleanup: the same `finally` block that already deletes `watermarkTextPath` after the loop also deletes `partLabelPath` — one extra `deleteFile` call, same lifecycle. No behavior change for jobs that don't enable the part label (the `if (initialJob.partLabelConfig.enabled)` guard means the existing static-watermark-only path is untouched).

**Why not one shared text file for both watermark and part label?** They have independent enable flags, independent positions, and different write cadences (once-per-job vs. once-per-clip) — merging them into one file/one `drawtext` would mean the static watermark text gets needlessly rewritten every clip (harmless but wasteful) and would couple two features a user might toggle independently. Two small files is simpler to reason about and to test in isolation.

---

## 6. Presentation Layer — the Canvas Editor

### 6.1 Lives inside the existing `WatermarkConfigScreen` — no new wizard step ✅ Done

Confirmed in Section 9: frame placement, the main watermark, and the part label all belong on **one combined screen**, not a separate wizard step. The wizard flow is unchanged from today:

`Home → Media Details → Split Configuration → Watermark Configuration → Output Configuration → Processing → Results`

`WatermarkConfigScreen` (`lib/presentation/watermark_config/watermark_config_screen.dart`) grows a Frame Size section above the existing "Enable Watermark" switch: a frame-size selector (`SegmentedButton` for Original / Instagram Reel / Manual, plus width/height fields when Manual is picked) and, once a non-Original frame is chosen, `FrameCanvasEditor`. The whole section is hidden when the selected file has no video stream (audio-only) — there's nothing to frame — matching `JobRunner`'s own guard (Section 5's sibling logic in the job pipeline: the frame stage is skipped for audio-only sources regardless of `FrameConfig.mode`). The existing watermark controls (text/image, position grid, opacity, scale sliders) stay exactly where they are, further down the same screen.

### 6.2 `FrameCanvasEditor` (`lib/presentation/watermark_config/frame_canvas_editor.dart`) ✅ Done — desktop input, not touch gestures

- Outer `Container`: fixed on-screen size (280 logical pixels on the longer side, the other side derived from the target frame's aspect ratio) representing the target frame, border drawn, background = the app's neutral surface color (not black — black is reserved for the video box so the two are visually distinct), `clipBehavior: Clip.hardEdge` so a zoomed-in video visually overflows and gets clipped on screen exactly like the real `crop` filter will clip it in the rendered output.
- Inner black box (`ColoredBox` inside `Transform.rotate` inside `Positioned`): sized as `sourceWidth/Height * FramePlacement.renderedScale * pixelsPerFrameUnit` (the *unrotated* video rectangle, scaled — see `FramePlacement.renderedScale`'s doc comment for why rotating this on screen afterward produces the same bounding box FFmpeg's rotate-then-scale filter order does), centered at `(offsetXPercent, offsetYPercent) * canvasSize`.
- **Revised from the original sketch**: this is a mouse/keyboard Windows desktop app, not a touchscreen — a single mouse pointer cannot drive simultaneous pinch-zoom or two-finger rotation the way `GestureDetector.onScaleUpdate` expects (`details.scale`/`details.rotation` would just stay at their identity values under mouse input). The desktop-native equivalents are used instead, still fully satisfying "drag, zoom in/out, rotate":
  - **Drag** → `GestureDetector.onPanUpdate` moves `offsetXPercent`/`offsetYPercent` (mouse-drag-compatible; also works with touch/pen).
  - **Zoom in/out** → `Listener.onPointerSignal` catching `PointerScrollEvent` (mouse wheel) adjusts `scale`, clamped to `[0.2, 8.0]`.
  - **Rotate** → a `Slider` (-180° to 180°) below the canvas updates `rotationDegrees` continuously — still fully free-angle (Section 9), just via a control a mouse can drive precisely, rather than a rotation-handle-drag gesture that would need custom hit-testing to build reliably.
- No separate "Fit"/"Fill" quick-action buttons (confirmed in Section 9: the user directly drags/scrolls the video into place themselves) — `scale` simply starts at `1.0` (natural fit, matching `fitScale` from Section 4.2) and the user adjusts from there.

### 6.3 Part-label overlay on the same canvas ✅ Done — one shared GestureDetector, not two nested ones

When `partLabelConfig.enabled`, a `Text('Part - 1', ...)` preview (always shows "Part - 1" regardless of how many clips the real split will produce, since the canvas edits one shared position, not per-clip previews; white text per Section 9) is drawn via `Align` at `Alignment(xPercent * 2 - 1, yPercent * 2 - 1)` — that mapping means the label is always exactly centered on its anchor point without the widget ever needing to measure the text's own size.

**Revised from the original sketch**: the label does *not* get its own nested `GestureDetector`. Two overlapping pan recognizers (one on the video box, one on the label) compete in Flutter's gesture arena, and the outer one can silently swallow drags meant for the inner one — confirmed by a failing widget test before this was caught. Instead, `FrameCanvasEditor` is a `StatefulWidget` with a *single* `GestureDetector` covering the whole canvas: `onPanStart` measures the drag's starting distance to the label's current on-screen position (within a `28px` hit radius when the label is enabled) and records which target this gesture is for; every `onPanUpdate` in that same gesture routes to the label or the video box based on that one decision. The label itself is wrapped in `IgnorePointer` so it never intercepts the pointer at all. Frame placement, the frame's own gesture, and this routing are also always active regardless of `FrameConfig.mode` (Section 6.1) — including in Original mode — because the part label needs a coordinate space to be positioned on independent of whether frame customization is on.

Also revised: the whole "Frame Size" section (including the canvas) is now *always* shown once there's a video (not only once a non-Original frame size is chosen), since the label needs the canvas even when the frame itself isn't being customized. Confirmed decision #6 (Section 9) is what makes this correct: the three features are independently toggleable.

### 6.4 Explicitly not in scope for this canvas

The black box is a **placeholder rectangle**, not a live video thumbnail — matching the user's own description ("video oda real size la oru black box", a black box the size of the video, not the video itself). Showing an actual decoded frame would need a thumbnail-extraction capability (`ffmpeg -ss ... -frames:v 1`) this app doesn't have yet and is a separate, later enhancement, not part of this plan.

---

## 7. Summary of Every File Touched

Every row below is implemented and merged.

| File | Change | Phase |
|---|---|---|
| `lib/domain/models/frame_config.dart` | `FrameConfig`, `FrameSizeMode`. | 1 |
| `lib/domain/models/part_label_config.dart` | `PartLabelConfig`. | 3 |
| `lib/core/frame_placement_math.dart` | Shared percent↔pixel math, including the pad/crop union formula and `renderedScale` (Section 4.2), pure, unit-tested. | 1 + 2 |
| `lib/core/ffmpeg_filter_escaping.dart` | `escapeFilterPath` — the path-escaping logic extracted out of `WatermarkFilterBuilder` so `PartLabelFilterBuilder` doesn't duplicate it. | 3 |
| `lib/data/services/frame_filter_builder.dart` | `FrameFilterBuilder` — turns `FrameConfig` + source dimensions into the `rotate`/`scale`/`pad`/`crop` filter chain. | 1 |
| `lib/data/services/part_label_filter_builder.dart` | `PartLabelFilterBuilder` — the `drawtext` filter for the "Part - N" label, plus `textFor(clipIndex)` for the literal text `JobRunner` writes per clip. | 3 |
| `lib/domain/models/processing_job.dart` | `frameConfig` and `partLabelConfig` fields, both defaulted (Original / disabled) so every existing call site kept working unchanged. | 1 + 3 |
| `lib/data/services/ffmpeg_command_builder.dart` | Takes optional `framePlan` and `partLabelFilter`; chains frame + text-watermark + part-label into one `-vf`, or splices both into the image-watermark's `filter_complex` graph (frame ahead of `overlay`, part label after `[outv]`, becoming the new map target); stream-copy fast path now requires all three to be absent. | 1 + 3 (the Phase 4 composition case turned out to be no extra work once both stages existed) |
| `lib/data/services/job_runner.dart` | Builds the frame plan and part-label filter (both skipped for audio-only sources); rewrites the part-label's text file once per clip inside the loop — the one place existing code had to change shape, not just extend (Section 5); hardware-encoder detection now triggers on any of the three stages. | 1 + 3 |
| `lib/presentation/wizard/wizard_state.dart` / `wizard_cubit.dart` | `frameConfig`/`partLabelConfig` fields + `setFrameConfig`/`setPartLabelConfig`. | 1 + 3 |
| `lib/presentation/watermark_config/watermark_config_screen.dart` | A Frame Size section (mode selector, manual width/height, a "Show Part Number" toggle, `FrameCanvasEditor`) above the existing watermark controls (Section 6.1), shown whenever there's a video (not gated on a non-Original frame — the label needs the canvas too), hidden entirely for audio-only sources. No new wizard step. | 1 + 2 + 3 |
| `lib/presentation/watermark_config/frame_canvas_editor.dart` | `StatefulWidget` with one shared `GestureDetector` for both the video box (drag/scroll/rotate-slider) and the part-label preview (drag, routed by proximity at `onPanStart` — Section 6.3). | 2 + 3 |
| `test/core/frame_placement_math_test.dart` | Pure math unit tests (letterbox, rotation-fixes-mismatch, zoom-crop, off-center offset cases, `renderedScale`). | 1 + 2 |
| `test/data/services/frame_filter_builder_test.dart` | Filter-string assembly per frame mode, rotation on/off, stage ordering. | 1 |
| `test/data/services/part_label_filter_builder_test.dart` | Disabled → null; `textFor` produces literal `Part - N`; position expression scales with the passed-in canvas size. | 3 |
| `test/data/services/ffmpeg_command_builder_test.dart` | Frame-alone, frame+text, frame+image-watermark, part-label-alone, and the full frame+watermark+part-label composition (both the `-vf` and `filter_complex` cases). | 1 + 3 |
| `test/data/services/job_runner_test.dart` | Part label's text file rewritten "Part - 1" then "Part - 2" across clips, same path each time, cleaned up at job end; disabled label changes nothing (stream copy still available). | 3 |
| `test/integration/real_ffmpeg_pipeline_test.dart` | Manual frame size + `scale=1.3` (crop path) + off-center offset + 15° rotation, `ffprobe`-verified exact dimensions; frame + image watermark + part label all combined, `ffprobe`-verified dimensions *and* byte-different Part - 1/Part - 2 clips. | 1 + 3/4 |
| `test/presentation/watermark_config/frame_canvas_editor_test.dart` | Drag moves the video offset; rotation slider updates `rotationDegrees`; the label preview is hidden when disabled and, when enabled, a drag starting on it moves the label (not the video) while a drag starting elsewhere still moves the video. | 2 + 3 |
| `lib/presentation/output_config/config_summary.dart` | Shows the chosen frame size (`Original (no resize)` / `Instagram Reel (1080 × 1920)` / `Manual (W × H)`) and part-label state (`Disabled` / `Enabled ("Part - 1", "Part - 2", ...)`) as two extra rows in the Output & Review screen's summary card. | **Done.** |

---

## 8. Phased Rollout

Each phase ships as something real and testable on its own, matching this project's existing phase philosophy (`MEDIASPLIT_PRO_MASTER_SPEC.md` Section 3):

- **Phase 1 — Frame pipeline, no visual editor. ✅ Done.** `FrameConfig`, the percent↔pixel math (including the rotated-bounding-box math and the pad/crop union formula, Section 4.2 — built correctly from the start since free-angle rotation is a confirmed requirement, not deferred), and the FFmpeg `rotate`/`scale`/`pad`/`crop` chain, exposed through *plain numeric fields* (Width/Height when Manual, Offset X/Y %, Scale, Rotation °) instead of a gesture canvas. The frame+image-watermark `filter_complex` composition (originally Phase 4) turned out to be no extra work once the general chaining was in place, so it's done too. Frame size presets: Original, Instagram Reel — no other presets needed (Section 9). Verified against the real bundled ffmpeg.exe: a manual frame size with `scale=1.3` (exercising the crop-past-bounds path), an off-center offset, and a 15° rotation all produced clips whose `ffprobe`-reported dimensions matched the target exactly.
- **Phase 2 — Visual canvas editor. ✅ Done.** Replaced Phase 1's Offset X/Y/Scale/Rotation numeric fields (the Width/Height fields for Manual mode stay, since those aren't a placement concept) with `FrameCanvasEditor` inside `WatermarkConfigScreen`, reusing the same underlying `FrameConfig` and `FramePlacementMath` untouched — a UI swap on top of an already-correct pipeline. Adapted for this being a mouse/keyboard desktop app rather than a touchscreen (Section 6.2): drag to reposition, mouse-wheel scroll to zoom, and a rotation slider — still fully free-angle, just not gesture-driven, since a single mouse pointer can't drive simultaneous pinch/rotate the way a touch gesture would.
- **Phase 3 — Part-number label. ✅ Done.** `PartLabelConfig`, `PartLabelFilterBuilder`, the per-clip text-file rewrite in `JobRunner` (Section 5), and its shared-gesture overlay on the canvas (Section 6.3). Verified in isolation (unit tests: the text file holds "Part - 1" then "Part - 2" in order at the same path) and combined with everything else (see Phase 4).
- **Phase 4 — Full composition. ✅ Done.** Frame stage + image watermark was already folded into Phase 1; adding the part label into that same `filter_complex` graph (spliced after `[outv]`, becoming the new map target) needed no new design once Phase 3's filter existed — just the splicing logic already described in Section 4.1. Verified against real ffmpeg with all three (frame, image watermark, part label) active on the same job: correct output dimensions via `ffprobe`, and the two clips confirmed byte-different (proving the per-clip "Part - 1"/"Part - 2" text actually reached the render, not just that the filter graph parsed).

---

## 9. Confirmed Decisions

Every question raised in the v1.0 draft has been answered directly; this section is now a record of *why* each decision landed where it did, not an open item.

1. **Rotation is free-angle**, not limited to 90° steps. This is the single biggest driver of extra complexity in this plan (Sections 4.1, 4.2, 11) — it requires FFmpeg's `rotate` filter with `rotw()`/`roth()` bounding-box expressions (instead of the much simpler `transpose`), and the shared placement math must do full trigonometry (rotated width/height via `cos`/`sin`) rather than a plain width/height swap.
2. **Frame size preset: only Instagram Reel (1080×1920, 9:16)** for now, alongside Original and Manual. No YouTube Shorts/TikTok/Instagram Post presets added — Manual already covers those exact same dimensions if ever needed, so nothing is actually lost by not hardcoding extra named presets.
3. **No separate "Fit"/"Fill" quick-action buttons.** The user fits the video into the frame themselves via the drag/zoom gesture on `FrameCanvasEditor` — `scale` simply starts at `1.0` (natural fit) and the manual gesture handles the rest, including anything a "Fill" button would have done (zooming in until bars disappear).
4. **One combined screen, not a separate wizard step.** Frame placement, the existing watermark controls, and the part-label toggle all live together on `WatermarkConfigScreen` (Section 6.1) — the wizard's screen sequence is unchanged from today.
5. **Part-label text is fixed to the literal `Part - N`** — `Part - 1`, `Part - 2`, … no zero-padding, no customizable template. (Originally shipped as `PartN` with no space; revised to `Part - N` after user feedback post-Phase 3.) White text (`fontcolor=white`), on the frame's black background.
6. **Frame placement, the main watermark, and the part label are all independently toggleable and combinable** — a job can have any subset of the three active at once, which is exactly what Phase 4's full-composition filter graph (Section 4.1, Section 8) is built to handle.

---

## 10. Testing Strategy

All done. As built:

- **Pure math** (`frame_placement_math_test.dart`): fit-scale, offset math, edge cases (source aspect ratio wider/narrower/equal to frame, `scale` != 1.0, rotation at 90° *and* an arbitrary angle, off-center offsets that force the crop path), plus `renderedScale` consistency.
- **Filter-string building** (`frame_filter_builder_test.dart`, `part_label_filter_builder_test.dart`): exact `rotate`/`scale`/`pad`/`crop`/`drawtext` arguments per mode, stage ordering in the combined string. `rotate`'s `ow`/`oh` are literal integers computed by `FramePlacementMath` (not FFmpeg's own `rotw()`/`roth()` expressions, Section 4.1) — the tests assert the exact literal values, not an expression string.
- **JobRunner** (`job_runner_test.dart`): the part-label temp file is rewritten `"Part - 1"`, `"Part - 2"`, … across successive clips of one job (via `FakeStorageAccessor.textFileWriteHistory`, which records every write in order — the plain `writtenTextFiles` map only kept the latest per path, which can't prove a *sequence*); both temp files (watermark + part label) are cleaned up in `finally`; a disabled label changes nothing (stream copy stays available).
- **Real ffmpeg integration** (`real_ffmpeg_pipeline_test.dart`): a manual-frame-size job (720×1280) with `scale=1.3` (forces the crop path, not just letterboxing), an off-center offset, and a 15° rotation — `ffprobe`-verified exact target dimensions. Separately, frame + image watermark + part label all active on the same job — `ffprobe`-verified dimensions, and the two clips confirmed byte-different (proving the per-clip label text actually reached the render).
- **Widget test** (`frame_canvas_editor_test.dart`): drag moves `offsetXPercent`/`offsetYPercent` in the expected direction; the rotation slider updates `rotationDegrees`; the label preview is hidden when disabled; when enabled, a drag starting on the label moves it (and *not* the video), while a drag starting elsewhere still moves the video (and *not* the label) — the proximity-routing behavior in Section 6.3.

---

## 11. Risks

| Risk | Resolution |
|---|---|
| Free-angle rotation (confirmed, Section 9) is meaningfully more complex than the 90°-step alternative: FFmpeg's `rotate` filter is slower than `transpose` (it's a real per-pixel resampling operation at any angle, not a cheap memory-layout swap), and the bounding-box math (Section 4.2) must be trig-correct for every angle, not just four fixed cases. | Built and real-ffmpeg-tested in Phase 1, in isolation, before any gesture-UI work depended on it — proved correct for a 15° angle (not a 90°-multiple) against real ffmpeg before the canvas widget was built on top of it. |
| Filter-graph composition (frame + image-watermark + part-label all active) is genuinely the most complex `-filter_complex` this codebase has built. | Resolved — turned out to be straightforward string splicing once the frame and part-label stages each existed independently (no new design needed), and is now verified end-to-end against real ffmpeg with all three active at once (Section 10). |
| `Process.start` argument-length limits on very long `-filter_complex` strings. | Not an issue in practice — the fully-combined graph (frame + image watermark + part label) is still a handful of chained filter stages, well within any practical argument-length limit; confirmed by the real-ffmpeg integration test actually running it successfully. |
| Re-encoding every clip through `rotate`/`scale`/`pad` (frame mode) has the same CPU cost profile as watermark re-encoding today, and free-angle rotation specifically is more expensive than a stream copy or even a plain watermark pass — a long split job with frame resizing/rotation enabled will be noticeably slower than a stream-copy split. | Already an accepted, documented tradeoff for watermarking (`MEDIASPLIT_PRO_MASTER_SPEC.md` §12, §19) — this plan doesn't introduce a new *category* of risk, just a second (and heavier) trigger for an existing, known one. Hardware-encoder detection (already fixed to functionally probe rather than trust `-encoders` listing) applies here unchanged. |
| Percent-based placement assumes one `FrameConfig` applies uniformly to every clip in a job — true within one source file, and confirmed (Section 9) to be the intended behavior across a **batch** of different source files too: each file's own native resolution computes its own pixel placement from the same shared percentages/scale/rotation, rather than needing per-file adjustment. | No action needed — this is the confirmed, intended design, not an open risk. |

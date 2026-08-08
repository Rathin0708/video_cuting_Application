# MediaSplit Pro

Offline Windows desktop app that splits large video/audio files into many
smaller clips by duration or part count, with optional image/text
watermarking — no upload, no internet required. See
[docs/MEDIASPLIT_PRO_MASTER_SPEC.md](docs/MEDIASPLIT_PRO_MASTER_SPEC.md) for
the full product/technical specification and platform roadmap.

## Prerequisites

- Flutter SDK (Windows desktop support enabled: `flutter config --enable-windows-desktop`)
- Visual Studio 2022 Build Tools with the "Desktop development with C++" workload
- [Inno Setup 6](https://jrsoftware.org/isinfo.php) (only needed to build the installer, Phase 15)

## Setup

```bash
flutter pub get
powershell -ExecutionPolicy Bypass -File scripts/fetch_ffmpeg.ps1
```

The fetch script downloads the Windows FFmpeg/FFprobe binaries this app
bundles (full GPL build — see spec §4.1 for why) into `windows/ffmpeg/`.
They are not committed to source control; run the script once per machine.

## Run

```bash
flutter run -d windows
```

## Test

```bash
flutter analyze
flutter test
```

## Package (Windows installer)

```bash
flutter build windows --release
"C:\Program Files (x86)\Inno Setup 6\ISCC.exe" windows\installer\installer.iss
```

Produces `windows/installer/dist/MediaSplitPro-Setup-<version>.exe`. The
installer bundles `ffmpeg.exe`/`ffprobe.exe` next to the app — end users
never install FFmpeg themselves or touch a command line.

## Architecture

Clean Architecture + MVVM, with a platform-capability seam
(`FFmpegRunner`/`FFprobeRunner`/`StorageAccessor`) so the Windows-only V1.0
implementation doesn't have to be rewritten when future phases add
macOS/Linux/Android/iOS. See spec §6 for the full layering rationale.

```
lib/
  core/          # cross-cutting: errors, formatting, platform binary locator
  domain/        # models + platform-abstraction interfaces (no I/O)
  data/          # services (SplitService, WatermarkFilterBuilder, JobRunner, ...)
    platform/    # Windows implementations of the domain interfaces
  presentation/  # screens + WizardCubit (flutter_bloc)
```

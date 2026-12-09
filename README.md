# Kymiq

Native, open-source system-wide parametric equalizer for the macOS menu bar — written in **Swift & SwiftUI** with zero external dependencies and **no virtual HAL drivers** (`sudo`-free).

Powered by Apple's **Core Audio Process Tap** API (`macOS 14.2+`), Kymiq processes all system audio in real time (Chrome, Spotify, Apple Music, etc.) without touching your microphone input or breaking Bluetooth A2DP stereo profiles.

## Features

- **Menu Bar Quick Control (`MenuBarExtra`)**:
  - Instant **ON / Bypass (A/B)** toggle.
  - Live active output device badge (e.g. *Headphones · 44.1 kHz*).
  - **10-band graphic sliders** (`32 Hz – 16 kHz`), double-click any band to reset to `0 dB`.
  - **Preamp**, **Auto-Preamp** headroom calculation, and **Peak Limiter (-0.3 dBFS)** anti-clipping.
- **Advanced Parametric EQ Window**:
  - Up to **16 parametric bands** (`Peaking`, `Low Shelf`, `High Shelf`, `Low Pass`, `High Pass`) with free frequency (`20 Hz – 20 kHz`), gain (`-18 to +18 dB`), and Q (`0.1 – 10.0`).
  - **Interactive real-time frequency response curve** with draggable filter nodes.
- **Standard & Custom Profiles**:
  - 8 curated built-in presets (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*, *Treble & Air*, *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*).
  - Save, duplicate, rename, and delete custom profiles (stored as JSON in `~/Library/Application Support/Kymiq/state.json`).
- **AutoEQ / EqualizerAPO Import & Export**:
  - Import `.txt` presets or paste directly from [AutoEQ](https://autoeq.app/) / Oratory1990 / Crinacle, plus native JSON import/export.
- **Per-Device Auto-Switching & Balance**:
  - Automatically switch EQ profiles when switching between headphones and speakers.
  - L/R channel balance control and optional *Launch at Login* (`SMAppService`).

## Requirements

- **macOS 14.2 Sonoma** or newer (Apple Silicon & Intel)
- **Xcode 15.2+** / Swift 5.10+ (to build from source)

## Build & Run

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
chmod +x Scripts/bundle_app.sh
./Scripts/bundle_app.sh
open build/Kymiq.app
```

To build and install (or update) in one step — it quits any running Kymiq, replaces
`/Applications/Kymiq.app` and relaunches it:

```bash
./Scripts/install_app.sh
```

### First-Launch Permission

Because Kymiq taps system audio via `AudioHardwareCreateProcessTap`, macOS will prompt once for **System Audio Recording Only** (*Registrazione audio di sistema*) permission in **System Settings → Privacy & Security**. No microphone access is ever requested or opened.

## Architecture

```text
Sources/
├── EQModel/       # Pure Codable models, RBJ biquad math, PresetLibrary, AutoEQParser
├── AudioCore/     # Lock-free BiquadDSPProcessor, AudioDeviceManager, ProcessTapEngine
├── Persistence/   # ProfileStore (Application Support JSON), LoginItemManager
└── App/           # SwiftUI MenuBarExtra, FrequencyCurveView, AdvancedEQWindowView
```

## Development

```bash
swift build
swift test
```

## License

MIT License — see [LICENSE](LICENSE).

# Kymiq

**English** · [Italiano](README.it.md) · [Español](README.es.md)

A native, open-source **system-wide parametric equalizer** for the macOS menu bar.
Written in Swift and SwiftUI, with zero dependencies and **no virtual audio driver**: Kymiq uses
Apple's Core Audio **process taps** (macOS 14.2+), so there is nothing to install with `sudo` and
nothing left behind when you remove it.

It equalizes everything you play (browsers, Spotify, Apple Music, video calls) without touching
your microphone and without breaking Bluetooth stereo.

<p align="center">
  <img src=".github/media/menu-bar-panel.png" alt="Kymiq menu bar panel" width="380">
</p>

<p align="center">
  <img src=".github/media/advanced-window.png" alt="Kymiq advanced parametric equalizer window" width="820">
</p>

## Features

- **Menu bar control**: on/off (A/B) switch, the active output device and its sample rate,
  10-band graphic sliders (double-click a band to reset it), preamp, Auto-Preamp and a
  −0.3 dBFS peak limiter.
- **Advanced window**: up to **16 parametric bands** (peaking, low/high shelf, low/high pass),
  20 Hz–20 kHz, ±18 dB, Q 0.1–10, with a live frequency-response curve you can drag.
- **Profiles**: 8 built-in presets (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*,
  *Treble & Air*, *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*) plus your own: save,
  duplicate, rename, delete.
- **AutoEQ / EqualizerAPO**: import `.txt` presets or paste them from [AutoEQ](https://autoeq.app/);
  import and export Kymiq JSON.
- **Per-device switching**: a profile for your headphones, another for the speakers, applied
  automatically.
- **Balance and standby**: L/R balance, and automatic standby that releases the audio tap when
  nothing is playing or the EQ is flat.
- **Languages**: English, Italian and Spanish, following your macOS language.

## Install

### Download

1. Download **Kymiq-x.y.z.dmg** from [Releases](https://github.com/17Ricker/Kymiq/releases),
   open it and drag **Kymiq** into **Applications**.
2. Kymiq is **not notarized by Apple** (that needs a paid developer account), so macOS blocks
   the first launch. Open **System Settings → Privacy & Security** and click **Open Anyway**.
3. When asked, allow **System Audio Recording Only**. Kymiq never asks for the microphone.

Check the download against `SHA256SUMS.txt` in the release:

```bash
shasum -a 256 Kymiq-*.dmg
```

### Homebrew

```bash
brew install --cask 17ricker/tap/kymiq
```

### Build from source

Needs macOS 14.2+ and Xcode 16 (or the matching command line tools).

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
./Scripts/install_app.sh
```

`install_app.sh` builds Kymiq, quits any running copy, replaces `/Applications/Kymiq.app` and
starts it. An app you build yourself is not blocked by Gatekeeper.

## Privacy

- Captured audio is processed **in memory only**: it is never written to disk or sent anywhere.
- Kymiq has **no network code**: no analytics, no telemetry, no update checker.
- The only permission is **System Audio Recording Only**. The microphone is never used.
- Settings live in `~/Library/Application Support/Kymiq/state.json`, readable only by you.
  It contains your audio devices' identifiers (for Bluetooth, their hardware address), so
  **don't attach it to public issues**.
- The app is signed with the **hardened runtime**, so other programs can't inject code into
  Kymiq to borrow its audio permission.

See [SECURITY.md](SECURITY.md) to report a vulnerability.

## Architecture

```text
Sources/
├── EQModel/       Codable models, RBJ biquad math, presets, AutoEQ parser
├── AudioCore/     process tap engine, lock-free biquad DSP, device and activity monitors
├── Persistence/   settings store (JSON), launch at login
└── App/           SwiftUI menu bar extra, advanced window, response curve
Resources/         Info.plist, icon, String Catalogs (en, it, es)
Scripts/           build, install, release packaging, localization helpers
```

The engine is rebuilt automatically when the output device, its sample rate or its channel
layout changes. On Bluetooth outputs it starts 1.5 s after audio begins, so it does not attach
while the A2DP link is still starting (which causes robotic audio).

## Development

```bash
swift build
swift test
```

- **Logs**: `log stream --level info --predicate 'subsystem == "io.github.17ricker.kymiq"'`
- **Translations**: after changing UI text run `./Scripts/update_localizations.sh`, then add the
  Italian and Spanish text in `Resources/Localizable.xcstrings` (Xcode opens it as a table).
- **Release**: bump `CFBundleShortVersionString` in `Resources/Info.plist`, then push a tag
  `vX.Y.Z`. GitHub Actions tests, builds the universal `.dmg`/`.zip` and publishes the release.
  `./Scripts/make_dmg.sh` does the same locally.

Because the app is ad-hoc signed, macOS may ask for the audio permission again after each build.

## License

MIT, see [LICENSE](LICENSE).

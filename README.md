<p align="center"><img src="Resources/AppIcon-1024.png" width="128" alt="Kymiq icon"></p>

<h1 align="center">Kymiq</h1>

<p align="center"><b>A real equalizer for everything your Mac plays.</b><br>
A free, open-source parametric EQ for the macOS menu bar. No drivers, no microphone, no network.</p>

<p align="center">
  <a href="https://github.com/17Ricker/Kymiq/releases/latest"><img src="https://img.shields.io/github/v/release/17Ricker/Kymiq?include_prereleases&style=flat-square" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/17Ricker/Kymiq?style=flat-square" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14.2%2B-1c1d22?style=flat-square" alt="macOS 14.2 or later">
  <a href="https://github.com/17Ricker/Kymiq/actions/workflows/ci.yml"><img src="https://github.com/17Ricker/Kymiq/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

<p align="center"><b>English</b> · <a href="README.it.md">Italiano</a> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="docs/media/promo-en.gif" width="800" alt="Kymiq in action: a click on the menu bar icon, the Bass Boost preset moves the sliders, then the 16-band window"></p>

## Why

macOS still has no system-wide equalizer. Music apps have their own, browsers and video calls
have none, and the usual workaround is a virtual audio driver that you install with an admin
password and that can break Bluetooth stereo.

Kymiq uses Apple's Core Audio **process taps** (macOS 14.2+) instead: it equalizes everything you
play, with nothing to install as administrator and nothing left behind when you remove it.

## Features

### One click from the menu bar

<img src="docs/media/en/menu-bar-panel.png" width="300" align="right" alt="The Kymiq panel in the menu bar">

- An **on/off switch** to compare with and without EQ.
- The **output device** in use and its sample rate.
- **10-band sliders**: double-click a band to reset it.
- **Preamp**, **Auto-Preamp** and a **−0.3 dBFS peak limiter**, so boosts don't clip.
- **8 built-in presets** (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*, *Treble & Air*,
  *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*) plus your own: save, duplicate, rename,
  delete.

<br clear="right">

### 16 parametric bands

<p align="center"><img src="docs/media/en/advanced-window.png" width="820" alt="The advanced window with the response curve and the band list"></p>

- Up to **16 bands**: peaking, low/high shelf, low/high pass.
- 20 Hz–20 kHz, ±18 dB, Q 0.1–10.
- A live **frequency-response curve** you can drag.

### Your headphones, your profiles

- **AutoEQ / EqualizerAPO**: import `.txt` presets or paste them from [AutoEQ](https://autoeq.app/).
  Import and export Kymiq JSON.
- **Per-device switching**: one profile for your headphones, another for the speakers, applied
  automatically when the output changes.
- **L/R balance**, and an automatic **standby** that releases the audio tap when nothing is
  playing or the EQ is flat.
- **English, Italian and Spanish**, following your macOS language.

## How it works

Kymiq taps the system audio with a Core Audio process tap, runs it through a lock-free chain of
biquad filters and sends it to your output device. The audio is processed in memory and never
saved or sent anywhere.

- The engine is rebuilt automatically when the output device, its sample rate or its channel
  layout changes (Bluetooth headphones switch between 44.1 and 16 kHz, for example).
- On Bluetooth outputs it starts 1.5 s after the audio begins, so it doesn't attach while the
  A2DP link is still starting (which would cause robotic audio).

## Requirements

macOS 14.2 Sonoma or later, on Apple silicon or Intel.

## Install

### Download

1. Download `Kymiq-x.y.z.dmg` and `SHA256SUMS.txt` from the
   [latest release](https://github.com/17Ricker/Kymiq/releases/latest).
2. Check the download (optional, recommended):

   ```bash
   shasum -a 256 -c SHA256SUMS.txt --ignore-missing
   gh attestation verify Kymiq-*.dmg -R 17Ricker/Kymiq
   ```

   - The first command checks that the download isn't damaged. The checksums come from the same
     release, so on their own they don't prove where the file came from.
   - The second ([GitHub CLI](https://cli.github.com)) proves that the file was built by GitHub
     Actions **from this repository's public source code**.
3. Open the `.dmg` and drag **Kymiq** into **Applications**.
4. Open it. Kymiq is free and not notarized by Apple, so the first time macOS says it can't
   verify the developer.
   - Click **Done**, then open **System Settings → Privacy & Security**.
   - Scroll down to the message about Kymiq and click **Open Anyway**. You only need to do this
     once.
   - Please don't disable Gatekeeper or strip quarantine attributes to get around this.
5. When asked, allow **System Audio Recording Only**. Kymiq never asks for the microphone.

Look for the slider icon in the menu bar.

### Homebrew

```bash
brew install --cask 17ricker/tap/kymiq
```

## Build it yourself

You need Xcode 26 or later (or the matching Command Line Tools): the code uses the macOS 26 SDK. The app itself runs on macOS 14.2+.

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
swift test                  # unit tests
./Scripts/install_app.sh    # builds and installs to /Applications
```

`install_app.sh` quits any running copy, replaces `/Applications/Kymiq.app` and starts it. An app
you build yourself is not blocked by Gatekeeper. `./Scripts/make_dmg.sh` builds the same
universal `.dmg` and `.zip` that the releases use.

## Remove everything

1. Quit Kymiq (**Quit** in its panel) and drag it to the Trash.
2. Delete its settings:

   ```bash
   rm -rf ~/Library/Application\ Support/Kymiq
   ```

3. Optionally, remove it from **System Settings → Privacy & Security → Screen & System Audio
   Recording**.

With Homebrew, `brew uninstall --zap --cask kymiq` does steps 1 and 2.

## Privacy

- Captured audio is processed **in memory only**: it is never written to disk or sent anywhere.
- Kymiq has **no network code**: no analytics, no telemetry, no update checker.
- The only permission is **System Audio Recording Only**. The microphone is never used.
- Settings live in `~/Library/Application Support/Kymiq/state.json`, readable only by you.
  It contains your audio devices' identifiers (for Bluetooth, their hardware address), so
  **don't attach it to public issues**.
- The app is signed with the **hardened runtime**, so other programs can't inject code into
  Kymiq to borrow its audio permission.

## FAQ

**Does it work with Bluetooth headphones?** Yes, and it keeps them in stereo: Kymiq never opens
the microphone, so macOS doesn't switch the headphones to the low-quality headset profile.

**Why does macOS ask for the audio permission again after an update?** Kymiq is signed ad hoc
(there is no paid Apple developer account behind it), so macOS sees each build as a new app.
Allow it again and you're done.

**Does it slow down my Mac?** The filters run in real time on the audio thread without locks, and
Kymiq goes on standby when nothing is playing or the EQ is flat.

**Does it work on Intel Macs?** Yes. The release is universal (Apple silicon and Intel) and needs
macOS 14.2 or later.

## Architecture

```text
Sources/
├── EQModel/       Codable models, RBJ biquad math, presets, AutoEQ parser
├── AudioCore/     process tap engine, lock-free biquad DSP, device and activity monitors
├── Persistence/   settings store (JSON), launch at login
└── App/           SwiftUI menu bar extra, advanced window, response curve
Resources/         Info.plist, icon, String Catalogs (en, it, es)
Scripts/           build, install, release packaging, localization helpers
promo/             the launch video (HyperFrames), with its text in three languages
docs/media/        README images and GIFs
```

## Development

- **Logs**: `log stream --level info --predicate 'subsystem == "io.github.17ricker.kymiq"'`
- **Translations**: after changing UI text run `./Scripts/update_localizations.sh`, then add the
  Italian and Spanish text in `Resources/Localizable.xcstrings` (Xcode opens it as a table).
- **Release**: bump `CFBundleShortVersionString` in `Resources/Info.plist`, then push a tag
  `vX.Y.Z`. GitHub Actions runs the tests, builds the universal `.dmg`/`.zip`, attests them and
  publishes the release.
- **Promo video**: `promo/build-assets.sh`, then `promo/render.sh` (needs Node.js and ffmpeg). It
  renders the video in three languages and the GIFs in `docs/media/`. Music credits are in
  [`promo/assets/CREDITS.md`](promo/assets/CREDITS.md).

## Security

Read [SECURITY.md](SECURITY.md) to see what Kymiq does with your data and how to report a
vulnerability.

## License

[MIT](LICENSE) © 2026 17Ricker

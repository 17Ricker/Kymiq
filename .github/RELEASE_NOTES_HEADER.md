## Install

1. Download **Kymiq-x.y.z.dmg** below, open it and drag **Kymiq** into **Applications**.
2. Kymiq is open source but **not notarized by Apple**, so macOS blocks the first launch.
   Open **System Settings → Privacy & Security** and click **Open Anyway** next to Kymiq.
3. Allow **System Audio Recording Only** when asked. Kymiq never uses the microphone.

Or with Homebrew: `brew install --cask 17ricker/tap/kymiq`

Requires macOS 14.2 or later (Apple Silicon and Intel). Verify the download with `SHA256SUMS.txt`, and its origin with
`gh attestation verify Kymiq-x.y.z.dmg -R 17Ricker/Kymiq`.

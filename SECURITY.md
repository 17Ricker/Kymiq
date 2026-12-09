# Security Policy

## Supported versions

Only the latest release of Kymiq receives security fixes.

## Reporting a vulnerability

Please **do not open a public issue** for security problems.
Use GitHub's private reporting instead: **Security → Report a vulnerability** on this repository.

You can expect a first reply within a few days. Once a fix is released, the report will be
published as a security advisory, with credit if you want it.

## What Kymiq does with your data

- Captured system audio is processed in memory only. It is never written to disk or sent anywhere.
- Kymiq has no network code, analytics or update checker.
- Settings live in `~/Library/Application Support/Kymiq/state.json` (readable only by your user).
  That file contains the identifiers of your audio devices, which for Bluetooth devices include
  their hardware address: **do not attach it to public issues**.
- The only permission Kymiq asks for is *System Audio Recording Only*. It never uses the microphone.

## Verifiable releases

Releases are built by GitHub Actions from this repository's public source. Each one ships
`SHA256SUMS.txt` and a [build provenance attestation](https://docs.github.com/actions/security-for-github-actions/using-artifact-attestations),
which you can check with:

```bash
gh attestation verify Kymiq-x.y.z.dmg -R 17Ricker/Kymiq
```

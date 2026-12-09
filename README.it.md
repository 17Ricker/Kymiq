# Kymiq

[English](README.md) · **Italiano** · [Español](README.es.md)

Un **equalizzatore parametrico di sistema** per la barra dei menu di macOS, nativo e open source.
È scritto in Swift e SwiftUI, senza dipendenze e **senza driver audio virtuali**: Kymiq usa i
**process tap** di Core Audio (macOS 14.2+), quindi non c'è niente da installare con `sudo` e
niente che resta nel sistema quando lo rimuovi.

Equalizza tutto quello che ascolti (browser, Spotify, Apple Music, videochiamate) senza toccare
il microfono e senza rompere lo stereo Bluetooth.

<p align="center">
  <img src=".github/media/menu-bar-panel.png" alt="Pannello di Kymiq nella barra dei menu" width="380">
</p>

<p align="center">
  <img src=".github/media/advanced-window.png" alt="Finestra dell'equalizzatore parametrico avanzato di Kymiq" width="820">
</p>

## Funzioni

- **Controllo dalla barra dei menu**: interruttore on/off (A/B), dispositivo di uscita attivo
  con frequenza di campionamento, 10 cursori grafici (doppio clic per azzerare una banda),
  preamp, Auto-Preamp e limitatore di picco a −0,3 dBFS.
- **Finestra Avanzate**: fino a **16 bande parametriche** (peaking, shelf bassi/alti, passa
  basso/alto), 20 Hz–20 kHz, ±18 dB, Q 0,1–10, con la curva di risposta in tempo reale da
  trascinare.
- **Profili**: 8 preset inclusi (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*,
  *Treble & Air*, *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*) più i tuoi: salva,
  duplica, rinomina, elimina.
- **AutoEQ / EqualizerAPO**: importa preset `.txt` o incollali da [AutoEQ](https://autoeq.app/);
  importa ed esporta in JSON Kymiq.
- **Cambio automatico per dispositivo**: un profilo per le cuffie, uno per le casse, applicati da
  soli.
- **Bilanciamento e standby**: bilanciamento L/R e standby automatico, che libera il tap audio
  quando non suona niente o l'EQ è piatto.
- **Lingue**: inglese, italiano e spagnolo, secondo la lingua di macOS.

## Installazione

### Download

1. Scarica **Kymiq-x.y.z.dmg** dalle [Release](https://github.com/17Ricker/Kymiq/releases),
   aprilo e trascina **Kymiq** in **Applicazioni**.
2. Kymiq **non è notarizzato da Apple** (servirebbe un account sviluppatore a pagamento), quindi
   macOS blocca il primo avvio. Apri **Impostazioni di Sistema → Privacy e sicurezza** e clicca
   **Apri comunque**.
3. Quando richiesto, consenti **Solo registrazione audio di sistema**. Kymiq non chiede mai il
   microfono.

Verifica il download con `SHA256SUMS.txt` della release:

```bash
shasum -a 256 Kymiq-*.dmg
```

### Homebrew

```bash
brew install --cask 17ricker/tap/kymiq
```

### Compilazione dai sorgenti

Servono macOS 14.2+ e Xcode 16 (o i relativi strumenti da riga di comando).

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
./Scripts/install_app.sh
```

`install_app.sh` compila Kymiq, chiude le copie aperte, sostituisce `/Applications/Kymiq.app` e
lo avvia. Un'app compilata da te non viene bloccata da Gatekeeper.

## Privacy

- L'audio catturato è elaborato **solo in memoria**: non viene mai scritto su disco né inviato.
- Kymiq **non ha codice di rete**: niente analytics, telemetria o controllo aggiornamenti.
- L'unico permesso è **Solo registrazione audio di sistema**. Il microfono non viene mai usato.
- Le impostazioni stanno in `~/Library/Application Support/Kymiq/state.json`, leggibile solo da
  te. Contiene gli identificativi dei tuoi dispositivi audio (per il Bluetooth, l'indirizzo
  hardware): **non allegarlo alle issue pubbliche**.
- L'app è firmata con l'**hardened runtime**: altri programmi non possono iniettare codice in
  Kymiq per usarne il permesso audio.

Per segnalare una vulnerabilità vedi [SECURITY.md](SECURITY.md).

## Sviluppo

```bash
swift build
swift test
```

- **Log**: `log stream --level info --predicate 'subsystem == "io.github.17ricker.kymiq"'`
- **Traduzioni**: dopo aver cambiato testi dell'interfaccia lancia
  `./Scripts/update_localizations.sh` e aggiungi italiano e spagnolo in
  `Resources/Localizable.xcstrings` (Xcode lo apre come tabella).
- **Release**: aggiorna `CFBundleShortVersionString` in `Resources/Info.plist` e pubblica un tag
  `vX.Y.Z`. GitHub Actions esegue i test, crea `.dmg`/`.zip` universali e pubblica la release.
  `./Scripts/make_dmg.sh` fa lo stesso in locale.

Architettura e dettagli tecnici sono nel [README in inglese](README.md#architecture).

## Licenza

MIT, vedi [LICENSE](LICENSE).

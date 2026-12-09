<p align="center"><img src="Resources/AppIcon-1024.png" width="128" alt="Icona di Kymiq"></p>

<h1 align="center">Kymiq</h1>

<p align="center"><b>Un vero equalizzatore per tutto quello che suona il tuo Mac.</b><br>
Un EQ parametrico gratuito e open source per la barra dei menu di macOS. Niente driver, niente microfono, niente rete.</p>

<p align="center">
  <a href="https://github.com/17Ricker/Kymiq/releases/latest"><img src="https://img.shields.io/github/v/release/17Ricker/Kymiq?include_prereleases&style=flat-square" alt="Ultima release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/17Ricker/Kymiq?style=flat-square" alt="Licenza MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14.2%2B-1c1d22?style=flat-square" alt="macOS 14.2 o successivo">
  <a href="https://github.com/17Ricker/Kymiq/actions/workflows/ci.yml"><img src="https://github.com/17Ricker/Kymiq/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

<p align="center"><a href="README.md">English</a> · <b>Italiano</b> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="docs/media/promo-it.gif" width="800" alt="Kymiq in azione: un clic sull'icona nella barra dei menu, il preset Bass Boost muove i cursori, poi la finestra a 16 bande"></p>

## Perché

macOS non ha ancora un equalizzatore di sistema. Le app di musica hanno il loro, browser e
videochiamate nessuno, e la soluzione di solito è un driver audio virtuale da installare con la
password di amministratore, che può rompere lo stereo Bluetooth.

Kymiq usa invece i **process tap** di Core Audio (macOS 14.2+): equalizza tutto quello che
ascolti, senza installare niente come amministratore e senza lasciare niente nel sistema quando
lo rimuovi.

## Funzioni

### Un clic dalla barra dei menu

<img src="docs/media/en/menu-bar-panel.png" width="300" align="right" alt="Il pannello di Kymiq nella barra dei menu">

- Un **interruttore on/off** per confrontare con e senza EQ.
- Il **dispositivo di uscita** in uso e la sua frequenza di campionamento.
- **10 cursori**: doppio clic su una banda per azzerarla.
- **Preamplificazione**, **Auto-Preamp** e **limitatore di picco a −0,3 dBFS**, così le
  enfatizzazioni non distorcono.
- **8 preset inclusi** (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*, *Treble & Air*,
  *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*) più i tuoi: salva, duplica, rinomina,
  elimina.

<br clear="right">

### 16 bande parametriche

<p align="center"><img src="docs/media/en/advanced-window.png" width="820" alt="La finestra avanzata con la curva di risposta e l'elenco delle bande"></p>

- Fino a **16 bande**: peaking, shelf bassi/alti, passa-basso/passa-alto.
- 20 Hz–20 kHz, ±18 dB, Q 0,1–10.
- Una **curva di risposta** in tempo reale che puoi trascinare.

### Le tue cuffie, i tuoi profili

- **AutoEQ / EqualizerAPO**: importa preset `.txt` o incollali da [AutoEQ](https://autoeq.app/).
  Importa ed esporta in JSON di Kymiq.
- **Cambio automatico per dispositivo**: un profilo per le cuffie, un altro per gli altoparlanti,
  applicati da soli quando cambia l'uscita.
- **Bilanciamento L/R** e **standby** automatico, che rilascia il tap audio quando non suona
  niente o l'EQ è piatto.
- **Inglese, italiano e spagnolo**, secondo la lingua di macOS.

## Come funziona

Kymiq cattura l'audio di sistema con un process tap di Core Audio, lo fa passare in una catena di
filtri biquad senza lock e lo manda al dispositivo di uscita. L'audio è elaborato in memoria e
non viene mai salvato né inviato.

- Il motore si ricostruisce da solo quando cambiano il dispositivo di uscita, la sua frequenza o
  la disposizione dei canali (le cuffie Bluetooth, per esempio, passano tra 44,1 e 16 kHz).
- Sulle uscite Bluetooth parte 1,5 s dopo l'inizio dell'audio, per non agganciarsi mentre il
  collegamento A2DP si sta ancora avviando (darebbe audio robotico).

## Requisiti

macOS 14.2 Sonoma o successivo, su Apple silicon o Intel.

## Installazione

### Download

1. Scarica `Kymiq-x.y.z.dmg` e `SHA256SUMS.txt` dall'[ultima
   release](https://github.com/17Ricker/Kymiq/releases/latest).
2. Controlla il download (facoltativo, consigliato):

   ```bash
   shasum -a 256 -c SHA256SUMS.txt --ignore-missing
   gh attestation verify Kymiq-*.dmg -R 17Ricker/Kymiq
   ```

   - Il primo comando controlla che il file non sia danneggiato. Le checksum vengono dalla stessa
     release, quindi da sole non provano da dove arriva il file.
   - Il secondo ([GitHub CLI](https://cli.github.com)) prova che il file è stato compilato da
     GitHub Actions **dal codice pubblico di questa repo**.
3. Apri il `.dmg` e trascina **Kymiq** in **Applicazioni**.
4. Aprilo. Kymiq è gratuito e non è notarizzato da Apple, quindi la prima volta macOS dice che non
   può verificare lo sviluppatore.
   - Fai clic su **Fine**, poi apri **Impostazioni di Sistema → Privacy e sicurezza**.
   - Scorri fino al messaggio su Kymiq e fai clic su **Apri comunque**. Serve solo la prima volta.
   - Per favore non disattivare Gatekeeper e non togliere gli attributi di quarantena per
     aggirare il blocco.
5. Quando richiesto, consenti **Solo registrazione audio di sistema**. Kymiq non chiede mai il
   microfono.

Cerca l'icona con i cursori nella barra dei menu.

### Homebrew

```bash
brew install --cask 17ricker/tap/kymiq
```

## Compilalo da te

Serve Xcode 26 o successivo (o i Command Line Tools corrispondenti): il codice usa l'SDK di macOS 26. L'app poi funziona da macOS 14.2.

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
swift test                  # test
./Scripts/install_app.sh    # compila e installa in /Applications
```

`install_app.sh` chiude le copie aperte, sostituisce `/Applications/Kymiq.app` e lo avvia.
Un'app compilata da te non viene bloccata da Gatekeeper. `./Scripts/make_dmg.sh` crea gli
stessi `.dmg` e `.zip` universali delle release.

## Rimuovere tutto

1. Chiudi Kymiq (**Quit** nel pannello) e trascinalo nel Cestino.
2. Cancella le impostazioni:

   ```bash
   rm -rf ~/Library/Application\ Support/Kymiq
   ```

3. Se vuoi, toglilo da **Impostazioni di Sistema → Privacy e sicurezza → Registrazione schermo e
   audio di sistema**.

Con Homebrew, `brew uninstall --zap --cask kymiq` fa i punti 1 e 2.

## Privacy

- L'audio catturato è elaborato **solo in memoria**: non viene mai scritto su disco né inviato.
- Kymiq **non ha codice di rete**: niente analytics, telemetria o controllo aggiornamenti.
- L'unico permesso è **Solo registrazione audio di sistema**. Il microfono non viene mai usato.
- Le impostazioni stanno in `~/Library/Application Support/Kymiq/state.json`, leggibile solo da
  te. Contiene gli identificativi dei tuoi dispositivi audio (per il Bluetooth, l'indirizzo
  hardware): **non allegarlo alle issue pubbliche**.
- L'app è firmata con **hardened runtime**: altri programmi non possono iniettare codice in
  Kymiq per sfruttarne il permesso audio.

## Domande frequenti

**Funziona con le cuffie Bluetooth?** Sì, e le lascia in stereo: Kymiq non apre mai il microfono,
quindi macOS non passa le cuffie al profilo auricolare a bassa qualità.

**Perché macOS chiede di nuovo il permesso audio dopo un aggiornamento?** Kymiq ha una firma ad
hoc (dietro non c'è un account sviluppatore Apple a pagamento), quindi macOS vede ogni build come
un'app nuova. Basta consentirlo di nuovo.

**Rallenta il Mac?** I filtri lavorano in tempo reale sul thread audio senza lock, e Kymiq va in
standby quando non suona niente o l'EQ è piatto.

**Funziona sui Mac Intel?** Sì. La release è universale (Apple silicon e Intel) e richiede macOS
14.2 o successivo.

## Sviluppo

- **Log**: `log stream --level info --predicate 'subsystem == "io.github.17ricker.kymiq"'`
- **Traduzioni**: dopo aver cambiato i testi dell'interfaccia esegui
  `./Scripts/update_localizations.sh` e aggiungi italiano e spagnolo in
  `Resources/Localizable.xcstrings` (Xcode lo apre come tabella).
- **Release**: aggiorna `CFBundleShortVersionString` in `Resources/Info.plist` e pubblica un tag
  `vX.Y.Z`. GitHub Actions esegue i test, crea i `.dmg`/`.zip` universali, li attesta e pubblica
  la release.
- **Video**: `promo/build-assets.sh`, poi `promo/render.sh` (servono Node.js e ffmpeg). Crea il
  video nelle tre lingue e le GIF in `docs/media/`. I crediti della musica sono in
  [`promo/assets/CREDITS.md`](promo/assets/CREDITS.md).

L'architettura e i dettagli tecnici sono nel [README in inglese](README.md#architecture).

## Sicurezza

Leggi [SECURITY.md](SECURITY.md) per sapere cosa fa Kymiq con i tuoi dati e come segnalare una
vulnerabilità.

## Licenza

[MIT](LICENSE) © 2026 17Ricker

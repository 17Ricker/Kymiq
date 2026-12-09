<p align="center"><img src="Resources/AppIcon-1024.png" width="128" alt="Icono de Kymiq"></p>

<h1 align="center">Kymiq</h1>

<p align="center"><b>Un ecualizador de verdad para todo lo que suena en tu Mac.</b><br>
Un ecualizador paramétrico gratuito y de código abierto para la barra de menús de macOS. Sin controladores, sin micrófono, sin red.</p>

<p align="center">
  <a href="https://github.com/17Ricker/Kymiq/releases/latest"><img src="https://img.shields.io/github/v/release/17Ricker/Kymiq?include_prereleases&style=flat-square" alt="Última versión"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/17Ricker/Kymiq?style=flat-square" alt="Licencia MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14.2%2B-1c1d22?style=flat-square" alt="macOS 14.2 o posterior">
  <a href="https://github.com/17Ricker/Kymiq/actions/workflows/ci.yml"><img src="https://github.com/17Ricker/Kymiq/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

<p align="center"><a href="README.md">English</a> · <a href="README.it.md">Italiano</a> · <b>Español</b></p>

<p align="center"><img src="docs/media/promo-es.gif" width="800" alt="Kymiq en acción: un clic en el icono de la barra de menús, el preajuste Bass Boost mueve los controles y luego la ventana de 16 bandas"></p>

## Por qué

macOS sigue sin tener un ecualizador de sistema. Las apps de música tienen el suyo, los
navegadores y las videollamadas ninguno, y la solución habitual es un controlador de audio
virtual que se instala con la contraseña de administrador y que puede romper el estéreo
Bluetooth.

Kymiq usa en cambio los **process taps** de Core Audio (macOS 14.2+): ecualiza todo lo que
reproduces, sin instalar nada como administrador y sin dejar nada en el sistema al eliminarlo.

## Funciones

### Un clic desde la barra de menús

<img src="docs/media/en/menu-bar-panel.png" width="300" align="right" alt="El panel de Kymiq en la barra de menús">

- Un **interruptor on/off** para comparar con y sin ecualizador.
- El **dispositivo de salida** en uso y su frecuencia de muestreo.
- **10 controles**: doble clic en una banda para restablecerla.
- **Preamplificación**, **Auto-Preamp** y **limitador de picos a −0,3 dBFS**, para que los
  realces no saturen.
- **8 preajustes incluidos** (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*,
  *Treble & Air*, *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*) y los tuyos: guardar,
  duplicar, renombrar, eliminar.

<br clear="right">

### 16 bandas paramétricas

<p align="center"><img src="docs/media/en/advanced-window.png" width="820" alt="La ventana avanzada con la curva de respuesta y la lista de bandas"></p>

- Hasta **16 bandas**: peaking, shelf graves/agudos, paso bajo/alto.
- 20 Hz–20 kHz, ±18 dB, Q 0,1–10.
- Una **curva de respuesta** en tiempo real que puedes arrastrar.

### Tus auriculares, tus perfiles

- **AutoEQ / EqualizerAPO**: importa preajustes `.txt` o pégalos desde
  [AutoEQ](https://autoeq.app/). Importa y exporta en JSON de Kymiq.
- **Cambio automático por dispositivo**: un perfil para los auriculares y otro para los
  altavoces, aplicados solos cuando cambia la salida.
- **Balance L/R** y **reposo** automático, que libera el tap de audio cuando no suena nada o el
  ecualizador está plano.
- **Inglés, italiano y español**, según el idioma de macOS.

## Cómo funciona

Kymiq capta el audio del sistema con un process tap de Core Audio, lo pasa por una cadena de
filtros biquad sin bloqueos y lo envía al dispositivo de salida. El audio se procesa en memoria y
nunca se guarda ni se envía.

- El motor se reconstruye solo cuando cambian el dispositivo de salida, su frecuencia o la
  disposición de canales (los auriculares Bluetooth, por ejemplo, pasan entre 44,1 y 16 kHz).
- En salidas Bluetooth arranca 1,5 s después de que empiece el audio, para no engancharse
  mientras el enlace A2DP todavía se está iniciando (daría un sonido robótico).

## Requisitos

macOS 14.2 Sonoma o posterior, en Apple silicon o Intel.

## Instalación

### Descarga

1. Descarga `Kymiq-x.y.z.dmg` y `SHA256SUMS.txt` de la [última
   versión](https://github.com/17Ricker/Kymiq/releases/latest).
2. Comprueba la descarga (opcional, recomendado):

   ```bash
   shasum -a 256 -c SHA256SUMS.txt --ignore-missing
   gh attestation verify Kymiq-*.dmg -R 17Ricker/Kymiq
   ```

   - El primer comando comprueba que el archivo no esté dañado. Las sumas vienen de la misma
     versión, así que por sí solas no prueban de dónde viene el archivo.
   - El segundo ([GitHub CLI](https://cli.github.com)) prueba que el archivo lo compiló GitHub
     Actions **a partir del código público de este repositorio**.
3. Abre el `.dmg` y arrastra **Kymiq** a **Aplicaciones**.
4. Ábrelo. Kymiq es gratuito y no está notarizado por Apple, así que la primera vez macOS dice
   que no puede verificar al desarrollador.
   - Haz clic en **OK**, luego abre **Ajustes del Sistema → Privacidad y seguridad**.
   - Baja hasta el mensaje sobre Kymiq y haz clic en **Abrir igualmente**. Solo hace falta la
     primera vez.
   - Por favor, no desactives Gatekeeper ni quites los atributos de cuarentena para saltarte el
     bloqueo.
5. Cuando se te pida, permite **Solo grabación de audio del sistema**. Kymiq nunca pide el
   micrófono.

Busca el icono con controles deslizantes en la barra de menús.

### Homebrew

```bash
brew install --cask 17ricker/tap/kymiq
```

## Compílalo tú

Necesitas Xcode 26 o posterior (o sus Command Line Tools): el código usa el SDK de macOS 26. La app funciona desde macOS 14.2.

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
swift test                  # pruebas
./Scripts/install_app.sh    # compila e instala en /Applications
```

`install_app.sh` cierra las copias abiertas, reemplaza `/Applications/Kymiq.app` y lo inicia.
Una app que compilas tú no la bloquea Gatekeeper. `./Scripts/make_dmg.sh` crea los mismos
`.dmg` y `.zip` universales que las versiones publicadas.

## Eliminarlo todo

1. Cierra Kymiq (**Quit** en su panel) y arrástralo a la Papelera.
2. Borra sus ajustes:

   ```bash
   rm -rf ~/Library/Application\ Support/Kymiq
   ```

3. Si quieres, quítalo de **Ajustes del Sistema → Privacidad y seguridad → Grabación de pantalla
   y audio del sistema**.

Con Homebrew, `brew uninstall --zap --cask kymiq` hace los pasos 1 y 2.

## Privacidad

- El audio capturado se procesa **solo en memoria**: nunca se escribe en disco ni se envía.
- Kymiq **no tiene código de red**: ni analíticas, ni telemetría, ni buscador de actualizaciones.
- El único permiso es **Solo grabación de audio del sistema**. El micrófono nunca se usa.
- Los ajustes están en `~/Library/Application Support/Kymiq/state.json`, legible solo por ti.
  Contiene los identificadores de tus dispositivos de audio (en Bluetooth, su dirección de
  hardware): **no lo adjuntes a issues públicas**.
- La app está firmada con el **hardened runtime**: otros programas no pueden inyectar código en
  Kymiq para usar su permiso de audio.

## Preguntas frecuentes

**¿Funciona con auriculares Bluetooth?** Sí, y los mantiene en estéreo: Kymiq nunca abre el
micrófono, así que macOS no pasa los auriculares al perfil de manos libres de baja calidad.

**¿Por qué macOS vuelve a pedir el permiso de audio tras una actualización?** Kymiq tiene una
firma ad hoc (detrás no hay una cuenta de desarrollador de Apple de pago), así que macOS ve cada
compilación como una app nueva. Basta con permitirlo otra vez.

**¿Ralentiza el Mac?** Los filtros funcionan en tiempo real en el hilo de audio sin bloqueos, y
Kymiq entra en reposo cuando no suena nada o el ecualizador está plano.

**¿Funciona en Mac con Intel?** Sí. La versión publicada es universal (Apple silicon e Intel) y
requiere macOS 14.2 o posterior.

## Desarrollo

- **Registros**: `log stream --level info --predicate 'subsystem == "io.github.17ricker.kymiq"'`
- **Traducciones**: tras cambiar textos de la interfaz ejecuta
  `./Scripts/update_localizations.sh` y añade el italiano y el español en
  `Resources/Localizable.xcstrings` (Xcode lo abre como tabla).
- **Versiones**: actualiza `CFBundleShortVersionString` en `Resources/Info.plist` y publica una
  etiqueta `vX.Y.Z`. GitHub Actions ejecuta las pruebas, crea los `.dmg`/`.zip` universales, los
  certifica y publica la versión.
- **Vídeo**: `promo/build-assets.sh` y luego `promo/render.sh` (necesitan Node.js y ffmpeg). Crea
  el vídeo en los tres idiomas y los GIF de `docs/media/`. Los créditos de la música están en
  [`promo/assets/CREDITS.md`](promo/assets/CREDITS.md).

La arquitectura y los detalles técnicos están en el [README en inglés](README.md#architecture).

## Seguridad

Lee [SECURITY.md](SECURITY.md) para saber qué hace Kymiq con tus datos y cómo informar de una
vulnerabilidad.

## Licencia

[MIT](LICENSE) © 2026 17Ricker

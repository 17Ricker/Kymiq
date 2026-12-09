# Kymiq

[English](README.md) · [Italiano](README.it.md) · **Español**

Un **ecualizador paramétrico de sistema** para la barra de menús de macOS, nativo y de código
abierto. Está escrito en Swift y SwiftUI, sin dependencias y **sin controladores de audio
virtuales**: Kymiq usa los **process taps** de Core Audio (macOS 14.2+), así que no hay nada que
instalar con `sudo` ni nada que quede en el sistema al eliminarlo.

Ecualiza todo lo que reproduces (navegadores, Spotify, Apple Music, videollamadas) sin tocar el
micrófono y sin romper el estéreo Bluetooth.

<p align="center">
  <img src=".github/media/menu-bar-panel.png" alt="Panel de Kymiq en la barra de menús" width="380">
</p>

<p align="center">
  <img src=".github/media/advanced-window.png" alt="Ventana del ecualizador paramétrico avanzado de Kymiq" width="820">
</p>

## Funciones

- **Control desde la barra de menús**: interruptor on/off (A/B), dispositivo de salida activo con
  su frecuencia de muestreo, 10 controles gráficos (doble clic para restablecer una banda),
  preamplificación, Auto-Preamp y limitador de picos a −0,3 dBFS.
- **Ventana avanzada**: hasta **16 bandas paramétricas** (peaking, shelf graves/agudos, paso
  bajo/alto), 20 Hz–20 kHz, ±18 dB, Q 0,1–10, con la curva de respuesta en tiempo real que puedes
  arrastrar.
- **Perfiles**: 8 preajustes incluidos (*Flat*, *Balanced*, *Vocal Clarity*, *Bass Boost*,
  *Treble & Air*, *V-Shape*, *Late Night / Warm*, *Acoustic / Studio*) y los tuyos: guardar,
  duplicar, renombrar, eliminar.
- **AutoEQ / EqualizerAPO**: importa preajustes `.txt` o pégalos desde
  [AutoEQ](https://autoeq.app/); importa y exporta en JSON de Kymiq.
- **Cambio automático por dispositivo**: un perfil para los auriculares y otro para los altavoces,
  aplicados solos.
- **Balance y reposo**: balance L/R y reposo automático, que libera el tap de audio cuando no
  suena nada o el EQ está plano.
- **Idiomas**: inglés, italiano y español, según el idioma de macOS.

## Instalación

### Descarga

1. Descarga **Kymiq-x.y.z.dmg** desde [Releases](https://github.com/17Ricker/Kymiq/releases),
   ábrelo y arrastra **Kymiq** a **Aplicaciones**.
2. Kymiq **no está notarizado por Apple** (requiere una cuenta de desarrollador de pago), así que
   macOS bloquea el primer arranque. Abre **Ajustes del Sistema → Privacidad y seguridad** y haz
   clic en **Abrir igualmente**.
3. Cuando se te pida, permite **Solo grabación de audio del sistema**. Kymiq nunca pide el
   micrófono.

Comprueba la descarga con `SHA256SUMS.txt` de la release:

```bash
shasum -a 256 Kymiq-*.dmg
```

### Homebrew

```bash
brew install --cask 17ricker/tap/kymiq
```

### Compilar desde el código

Necesitas macOS 14.2+ y Xcode 16 (o sus herramientas de línea de comandos).

```bash
git clone https://github.com/17Ricker/Kymiq.git
cd Kymiq
./Scripts/install_app.sh
```

`install_app.sh` compila Kymiq, cierra las copias abiertas, reemplaza `/Applications/Kymiq.app` y
lo inicia. Una app que compilas tú no la bloquea Gatekeeper.

## Privacidad

- El audio capturado se procesa **solo en memoria**: nunca se escribe en disco ni se envía.
- Kymiq **no tiene código de red**: ni analíticas, ni telemetría, ni buscador de actualizaciones.
- El único permiso es **Solo grabación de audio del sistema**. El micrófono nunca se usa.
- Los ajustes están en `~/Library/Application Support/Kymiq/state.json`, legible solo por ti.
  Contiene los identificadores de tus dispositivos de audio (en Bluetooth, su dirección de
  hardware): **no lo adjuntes a issues públicas**.
- La app está firmada con el **hardened runtime**: otros programas no pueden inyectar código en
  Kymiq para usar su permiso de audio.

Para informar de una vulnerabilidad consulta [SECURITY.md](SECURITY.md).

## Desarrollo

```bash
swift build
swift test
```

- **Registros**: `log stream --level info --predicate 'subsystem == "io.github.17ricker.kymiq"'`
- **Traducciones**: tras cambiar textos de la interfaz ejecuta
  `./Scripts/update_localizations.sh` y añade el italiano y el español en
  `Resources/Localizable.xcstrings` (Xcode lo abre como tabla).
- **Release**: actualiza `CFBundleShortVersionString` en `Resources/Info.plist` y publica una
  etiqueta `vX.Y.Z`. GitHub Actions ejecuta las pruebas, crea los `.dmg`/`.zip` universales y
  publica la release. `./Scripts/make_dmg.sh` hace lo mismo en local.

La arquitectura y los detalles técnicos están en el [README en inglés](README.md#architecture).

## Licencia

MIT, consulta [LICENSE](LICENSE).

import EQModel
import SwiftUI

/// Renders the live composite EQ frequency response curve and optional draggable parametric nodes.
struct FrequencyCurveView: View {
    let bands: [EQBand]
    let preampDB: Double
    let sampleRate: Double
    let interactive: Bool
    let isEnabled: Bool
    let showContainerChrome: Bool
    @Binding var selectedBandID: UUID?
    var onBandChanged: ((EQBand) -> Void)?

    private let minFreq: Double = 20.0
    private let maxFreq: Double = 20_000.0
    private let minDB: Double = -18.0
    private let maxDB: Double = 18.0
    private let gridFreqs: [Double] = [32, 64, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]
    private let gridDBs: [Double] = [-12, -6, 0, 6, 12]

    init(
        bands: [EQBand],
        preampDB: Double,
        sampleRate: Double = 44_100,
        interactive: Bool = false,
        isEnabled: Bool = true,
        showContainerChrome: Bool = true,
        selectedBandID: Binding<UUID?> = .constant(nil),
        onBandChanged: ((EQBand) -> Void)? = nil
    ) {
        self.bands = bands
        self.preampDB = preampDB
        self.sampleRate = sampleRate
        self.interactive = interactive
        self.isEnabled = isEnabled
        self.showContainerChrome = showContainerChrome
        self._selectedBandID = selectedBandID
        self.onBandChanged = onBandChanged
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Canvas { context, size in
                    drawGrid(in: &context, size: size)
                    drawSelectedBandCurve(in: &context, size: size)
                    drawCompositeCurve(in: &context, size: size)
                }

                if interactive {
                    ForEach(Array(bands.enumerated()), id: \.element.id) { index, band in
                        bandHandle(index: index, band: band, size: geo.size)
                    }
                }
            }
            .curveChrome(enabled: showContainerChrome)
        }
    }

    // MARK: - Canvas Drawing

    private func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        for freq in gridFreqs {
            let x = xPosition(for: freq, width: size.width)
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(path, with: .color(.primary.opacity(0.055)), lineWidth: 1)

            if interactive {
                let label = freq >= 1_000 ? "\(Int(freq / 1_000))k" : "\(Int(freq))"
                let text = Text(label)
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.72))
                context.draw(text, at: CGPoint(x: x, y: size.height - 8), anchor: .center)
            }
        }

        for db in gridDBs {
            let y = yPosition(for: db, height: size.height)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            let opacity = db == 0 ? 0.18 : 0.055
            context.stroke(path, with: .color(.primary.opacity(opacity)), lineWidth: db == 0 ? 1.1 : 1.0)

            if interactive && db != 0 {
                let text = Text(db > 0 ? "+\(Int(db))" : "\(Int(db))")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.72))
                context.draw(text, at: CGPoint(x: 16, y: y), anchor: .leading)
            }
        }
    }

    private func drawSelectedBandCurve(in context: inout GraphicsContext, size: CGSize) {
        guard interactive,
              let selectedBandID,
              let band = bands.first(where: { $0.id == selectedBandID && $0.isEnabled }) else {
            return
        }

        let points = BiquadMath.sampleCurve(
            bands: [band],
            preampDB: 0.0,
            sampleRate: sampleRate,
            pointCount: 96
        )
        guard !points.isEmpty else { return }

        var path = Path()
        for (i, pt) in points.enumerated() {
            let x = xPosition(for: pt.frequency, width: size.width)
            let y = yPosition(for: pt.gainDB, height: size.height)
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        context.stroke(
            path,
            with: .color(Color.orange.opacity(0.55)),
            style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
        )
    }

    private func drawCompositeCurve(in context: inout GraphicsContext, size: CGSize) {
        let points = BiquadMath.sampleCurve(
            bands: bands,
            preampDB: preampDB,
            sampleRate: sampleRate,
            pointCount: 112
        )
        guard !points.isEmpty else { return }

        var linePath = Path()
        var fillPath = Path()
        let zeroY = yPosition(for: 0.0, height: size.height)

        for (i, pt) in points.enumerated() {
            let x = xPosition(for: pt.frequency, width: size.width)
            let y = yPosition(for: pt.gainDB, height: size.height)
            if i == 0 {
                linePath.move(to: CGPoint(x: x, y: y))
                fillPath.move(to: CGPoint(x: x, y: zeroY))
                fillPath.addLine(to: CGPoint(x: x, y: y))
            } else {
                linePath.addLine(to: CGPoint(x: x, y: y))
                fillPath.addLine(to: CGPoint(x: x, y: y))
            }
        }
        if let last = points.last {
            fillPath.addLine(to: CGPoint(x: xPosition(for: last.frequency, width: size.width), y: zeroY))
            fillPath.closeSubpath()
        }

        let strokeColor: Color = isEnabled ? .accentColor : Color.secondary.opacity(0.65)
        let fillColors: [Color] = isEnabled
            ? [Color.accentColor.opacity(0.24), Color.accentColor.opacity(0.02)]
            : [Color.secondary.opacity(0.14), Color.clear]

        context.fill(
            fillPath,
            with: .linearGradient(
                Gradient(colors: fillColors),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
        context.stroke(
            linePath,
            with: .color(strokeColor),
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
        )
    }

    // MARK: - Interactive Band Nodes

    @ViewBuilder
    private func bandHandle(index: Int, band: EQBand, size: CGSize) -> some View {
        let isSelected = selectedBandID == band.id
        let x = xPosition(for: band.frequency, width: size.width)
        let y = yPosition(for: band.filterType.usesGain ? band.gainDB : 0.0, height: size.height)

        ZStack {
            Circle()
                .fill(
                    !band.isEnabled
                        ? Color.secondary.opacity(0.35)
                        : (isSelected ? Color.orange : Color.accentColor)
                )
                .frame(width: isSelected ? 22 : 18, height: isSelected ? 22 : 18)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)

            Text("\(index + 1)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .position(x: x, y: y)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    selectedBandID = band.id
                    let newFreq = frequency(forX: value.location.x, width: size.width)
                    var updated = band
                    updated.frequency = min(max(newFreq, EQBand.minFrequency), EQBand.maxFrequency)
                    if band.filterType.usesGain {
                        let newGain = gainDB(forY: value.location.y, height: size.height)
                        updated.gainDB = min(max(newGain, EQBand.minGainDB), EQBand.maxGainDB)
                    }
                    onBandChanged?(updated)
                }
        )
        .help("\(band.filterType.displayName) • \(band.frequencyLabel) • \(String(format: "%+.1f dB", band.gainDB)) • Q \(String(format: "%.2f", band.q))")
    }

    // MARK: - Coordinate Mapping

    private func xPosition(for freq: Double, width: CGFloat) -> CGFloat {
        let clamped = min(max(freq, minFreq), maxFreq)
        let norm = (log10(clamped) - log10(minFreq)) / (log10(maxFreq) - log10(minFreq))
        return CGFloat(norm) * width
    }

    private func frequency(forX x: CGFloat, width: CGFloat) -> Double {
        let norm = min(max(Double(x / max(width, 1)), 0.0), 1.0)
        return pow(10.0, log10(minFreq) + norm * (log10(maxFreq) - log10(minFreq)))
    }

    private func yPosition(for db: Double, height: CGFloat) -> CGFloat {
        let clamped = min(max(db, minDB), maxDB)
        let norm = (maxDB - clamped) / (maxDB - minDB)
        let pad: CGFloat = interactive ? 14 : 6
        return pad + CGFloat(norm) * max(height - pad * 2, 1)
    }

    private func gainDB(forY y: CGFloat, height: CGFloat) -> Double {
        let pad: CGFloat = interactive ? 14 : 6
        let usable = max(Double(height - pad * 2), 1.0)
        let norm = min(max((Double(y) - Double(pad)) / usable, 0.0), 1.0)
        return maxDB - norm * (maxDB - minDB)
    }
}

private extension View {
    @ViewBuilder
    func curveChrome(enabled: Bool) -> some View {
        if enabled {
            if #available(macOS 26.0, *) {
                self
                    .background(
                        Color.primary.opacity(0.035),
                        in: ConcentricRectangle(corners: .concentric, isUniform: true)
                    )
                    .overlay {
                        ConcentricRectangle(corners: .concentric, isUniform: true)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    }
                    .clipShape(ConcentricRectangle(corners: .concentric, isUniform: true))
            } else {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                self
                    .background(Color.primary.opacity(0.035), in: shape)
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                    .clipShape(shape)
            }
        } else {
            self.clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

import Foundation

/// Normalized second-order IIR biquad filter coefficients (`a0 == 1.0`).
public struct BiquadCoefficients: Equatable, Sendable {
    public let b0: Double
    public let b1: Double
    public let b2: Double
    public let a1: Double
    public let a2: Double

    public static let identity = BiquadCoefficients(b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0)

    public init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0
        self.b1 = b1
        self.b2 = b2
        self.a1 = a1
        self.a2 = a2
    }
}

/// Robert Bristow-Johnson (RBJ) Audio EQ Cookbook coefficient and frequency response math.
public enum BiquadMath {
    /// Computes normalized biquad coefficients for a filter band at the given sample rate.
    public static func coefficients(for band: EQBand, sampleRate: Double) -> BiquadCoefficients {
        guard band.isEnabled, sampleRate > 0 else {
            return .identity
        }
        if band.filterType.usesGain && abs(band.gainDB) < 1e-6 {
            return .identity
        }

        let nyquistLimit = sampleRate * 0.49
        let freq = min(max(band.frequency, EQBand.minFrequency), nyquistLimit)
        let q = max(EQBand.minQ, band.q)

        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosw0 = cos(w0)
        let sinw0 = sin(w0)
        let alpha = sinw0 / (2.0 * q)

        var b0 = 1.0
        var b1 = 0.0
        var b2 = 0.0
        var a0 = 1.0
        var a1 = 0.0
        var a2 = 0.0

        switch band.filterType {
        case .peaking:
            let a = pow(10.0, band.gainDB / 40.0)
            b0 = 1.0 + alpha * a
            b1 = -2.0 * cosw0
            b2 = 1.0 - alpha * a
            a0 = 1.0 + alpha / a
            a1 = -2.0 * cosw0
            a2 = 1.0 - alpha / a

        case .lowShelf:
            let a = pow(10.0, band.gainDB / 40.0)
            let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha
            b0 = a * ((a + 1.0) - (a - 1.0) * cosw0 + twoSqrtAAlpha)
            b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosw0)
            b2 = a * ((a + 1.0) - (a - 1.0) * cosw0 - twoSqrtAAlpha)
            a0 = (a + 1.0) + (a - 1.0) * cosw0 + twoSqrtAAlpha
            a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosw0)
            a2 = (a + 1.0) + (a - 1.0) * cosw0 - twoSqrtAAlpha

        case .highShelf:
            let a = pow(10.0, band.gainDB / 40.0)
            let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha
            b0 = a * ((a + 1.0) + (a - 1.0) * cosw0 + twoSqrtAAlpha)
            b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosw0)
            b2 = a * ((a + 1.0) + (a - 1.0) * cosw0 - twoSqrtAAlpha)
            a0 = (a + 1.0) - (a - 1.0) * cosw0 + twoSqrtAAlpha
            a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosw0)
            a2 = (a + 1.0) - (a - 1.0) * cosw0 - twoSqrtAAlpha

        case .lowPass:
            b0 = (1.0 - cosw0) / 2.0
            b1 = 1.0 - cosw0
            b2 = (1.0 - cosw0) / 2.0
            a0 = 1.0 + alpha
            a1 = -2.0 * cosw0
            a2 = 1.0 - alpha

        case .highPass:
            b0 = (1.0 + cosw0) / 2.0
            b1 = -(1.0 + cosw0)
            b2 = (1.0 + cosw0) / 2.0
            a0 = 1.0 + alpha
            a1 = -2.0 * cosw0
            a2 = 1.0 - alpha
        }

        guard abs(a0) > 1e-12 else { return .identity }
        return BiquadCoefficients(
            b0: b0 / a0,
            b1: b1 / a0,
            b2: b2 / a0,
            a1: a1 / a0,
            a2: a2 / a0
        )
    }

    /// Evaluates the magnitude response in dB of a single biquad at `frequency`.
    public static func magnitudeDB(
        of coeff: BiquadCoefficients,
        at frequency: Double,
        sampleRate: Double
    ) -> Double {
        guard sampleRate > 0 else { return 0.0 }
        let w = 2.0 * Double.pi * frequency / sampleRate
        let cos1 = cos(w)
        let sin1 = sin(w)
        let cos2 = cos(2.0 * w)
        let sin2 = sin(2.0 * w)

        let numRe = coeff.b0 + coeff.b1 * cos1 + coeff.b2 * cos2
        let numIm = -coeff.b1 * sin1 - coeff.b2 * sin2
        let denRe = 1.0 + coeff.a1 * cos1 + coeff.a2 * cos2
        let denIm = -coeff.a1 * sin1 - coeff.a2 * sin2

        let numMagSq = numRe * numRe + numIm * numIm
        let denMagSq = max(denRe * denRe + denIm * denIm, 1e-24)
        let magSq = max(numMagSq / denMagSq, 1e-12)
        return 10.0 * log10(magSq)
    }

    /// Evaluates the composite magnitude response in dB across all enabled bands plus preamp.
    public static func compositeMagnitudeDB(
        bands: [EQBand],
        preampDB: Double,
        at frequency: Double,
        sampleRate: Double
    ) -> Double {
        let nonIdentity = bands
            .map { coefficients(for: $0, sampleRate: sampleRate) }
            .filter { $0 != .identity }
        return compositeMagnitudeDB(
            nonIdentityCoeffs: nonIdentity,
            preampDB: preampDB,
            at: frequency,
            sampleRate: sampleRate
        )
    }

    private static func compositeMagnitudeDB(
        nonIdentityCoeffs: [BiquadCoefficients],
        preampDB: Double,
        at frequency: Double,
        sampleRate: Double
    ) -> Double {
        guard sampleRate > 0, !nonIdentityCoeffs.isEmpty else { return preampDB }

        // Precompute trig once per frequency point instead of repeating per band.
        let w = 2.0 * Double.pi * frequency / sampleRate
        let cos1 = cos(w)
        let sin1 = sin(w)
        let cos2 = 2.0 * cos1 * cos1 - 1.0
        let sin2 = 2.0 * sin1 * cos1

        var total = preampDB
        for coeff in nonIdentityCoeffs {
            let numRe = coeff.b0 + coeff.b1 * cos1 + coeff.b2 * cos2
            let numIm = -coeff.b1 * sin1 - coeff.b2 * sin2
            let denRe = 1.0 + coeff.a1 * cos1 + coeff.a2 * cos2
            let denIm = -coeff.a1 * sin1 - coeff.a2 * sin2

            let numMagSq = numRe * numRe + numIm * numIm
            let denMagSq = max(denRe * denRe + denIm * denIm, 1e-24)
            let magSq = max(numMagSq / denMagSq, 1e-12)
            total += 10.0 * log10(magSq)
        }
        return total
    }

    /// Recommends negative preamp headroom (in dB, rounded to 0.1 dB) to prevent clipping from positive boosts.
    public static func recommendedAutoPreampDB(
        for bands: [EQBand],
        sampleRate: Double = 44_100
    ) -> Double {
        let nonIdentityCoeffs = bands
            .filter(\.isEnabled)
            .map { coefficients(for: $0, sampleRate: sampleRate) }
            .filter { $0 != .identity }
        guard !nonIdentityCoeffs.isEmpty else { return 0.0 }

        let maxFreq = min(EQBand.maxFrequency, sampleRate * 0.48)
        let minFreq = EQBand.minFrequency
        let steps = 200
        let logMin = log10(minFreq)
        let logMax = log10(maxFreq)

        var maxPeakDB = 0.0
        for i in 0..<steps {
            let t = Double(i) / Double(steps - 1)
            let freq = pow(10.0, logMin + t * (logMax - logMin))
            let db = compositeMagnitudeDB(
                nonIdentityCoeffs: nonIdentityCoeffs,
                preampDB: 0.0,
                at: freq,
                sampleRate: sampleRate
            )
            if db > maxPeakDB {
                maxPeakDB = db
            }
        }

        guard maxPeakDB > 0.05 else { return 0.0 }
        let attenuation = -ceil(maxPeakDB * 10.0) / 10.0
        return max(EQProfile.minPreampDB, attenuation)
    }

    /// Samples the composite frequency response curve across logarithmically spaced frequencies.
    public static func sampleCurve(
        bands: [EQBand],
        preampDB: Double,
        sampleRate: Double = 44_100,
        pointCount: Int = 128
    ) -> [(frequency: Double, gainDB: Double)] {
        guard pointCount >= 2 else { return [] }
        let nonIdentityCoeffs = bands
            .map { coefficients(for: $0, sampleRate: sampleRate) }
            .filter { $0 != .identity }
        let minFreq = EQBand.minFrequency
        let maxFreq = min(EQBand.maxFrequency, sampleRate * 0.48)
        let logMin = log10(minFreq)
        let logMax = log10(maxFreq)

        return (0..<pointCount).map { i in
            let t = Double(i) / Double(pointCount - 1)
            let freq = pow(10.0, logMin + t * (logMax - logMin))
            let db = compositeMagnitudeDB(
                nonIdentityCoeffs: nonIdentityCoeffs,
                preampDB: preampDB,
                at: freq,
                sampleRate: sampleRate
            )
            return (frequency: freq, gainDB: db)
        }
    }
}

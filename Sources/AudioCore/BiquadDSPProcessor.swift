import CoreAudio
import EQModel
import Foundation
import os

/// Real-time, lock-free-on-audio-thread stereo biquad DSP processor with preamp, balance, and peak limiter.
public final class BiquadDSPProcessor: @unchecked Sendable {
    public static let maxBands = 16
    private static let maxChannels = 2

    private struct StagedConfig {
        var bandCount: Int = 0
        var coefficients: [BiquadCoefficients] = Array(repeating: .identity, count: BiquadDSPProcessor.maxBands)
        var preampLinear: Double = 1.0
        var leftGain: Double = 1.0
        var rightGain: Double = 1.0
        var limiterEnabled: Bool = true
        var bypassed: Bool = false
        var sampleRate: Double = 44_100.0
        var version: UInt64 = 0
    }

    // Staging configuration guarded by unfair lock (audio thread uses trylock only).
    private let configLock: UnsafeMutablePointer<os_unfair_lock>
    private var staged = StagedConfig()

    // Audio-thread-only active state (no locks required when accessed inside IOProc).
    private var active = StagedConfig()
    private var appliedVersion: UInt64 = 0

    // Transposed Direct Form II filter state: [bandIndex * 2 + channel]
    private var z1 = [Double](repeating: 0.0, count: BiquadDSPProcessor.maxBands * BiquadDSPProcessor.maxChannels)
    private var z2 = [Double](repeating: 0.0, count: BiquadDSPProcessor.maxBands * BiquadDSPProcessor.maxChannels)

    // Stereo-linked Peak Limiter state (-0.3 dBFS ceiling)
    private let limiterThreshold: Double = pow(10.0, -0.3 / 20.0) // ~0.96605
    private let hardSafetyCeiling: Double = 0.995
    private var limiterGain: Double = 1.0
    private var limiterAttackCoeff: Double = 0.0
    private var limiterReleaseCoeff: Double = 0.0
    private var resetRequested: Bool = false

    public init(sampleRate: Double = 44_100.0) {
        self.configLock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
        self.configLock.initialize(to: os_unfair_lock())
        self.staged.sampleRate = sampleRate
        self.active.sampleRate = sampleRate
        updateLimiterTimeConstants(sampleRate: sampleRate)
    }

    deinit {
        configLock.deinitialize(count: 1)
        configLock.deallocate()
    }

    /// Updates DSP coefficients from a profile on any non-audio thread.
    public func update(profile: EQProfile, sampleRate: Double) {
        let clampedSR = max(8_000.0, sampleRate)
        let activeBands = Array(profile.bands.filter(\.isEnabled).prefix(Self.maxBands))
        let coeffs = activeBands.map { BiquadMath.coefficients(for: $0, sampleRate: clampedSR) }
        let effectivePreampDB = profile.effectivePreampDB(sampleRate: clampedSR)
        let preampLinear = pow(10.0, effectivePreampDB / 20.0)

        let bal = min(max(profile.balance, -1.0), 1.0)
        let leftGain = bal > 0.0 ? max(0.0, 1.0 - bal) : 1.0
        let rightGain = bal < 0.0 ? max(0.0, 1.0 + bal) : 1.0

        os_unfair_lock_lock(configLock)
        staged.bandCount = coeffs.count
        for i in 0..<Self.maxBands {
            staged.coefficients[i] = i < coeffs.count ? coeffs[i] : .identity
        }
        staged.preampLinear = preampLinear
        staged.leftGain = leftGain
        staged.rightGain = rightGain
        staged.limiterEnabled = profile.limiterEnabled
        staged.sampleRate = clampedSR
        staged.version &+= 1
        os_unfair_lock_unlock(configLock)
    }

    /// Toggles bypass without interrupting audio playback.
    public func setBypass(_ bypassed: Bool) {
        os_unfair_lock_lock(configLock)
        staged.bypassed = bypassed
        staged.version &+= 1
        os_unfair_lock_unlock(configLock)
    }

    /// Requests filter delay lines and limiter envelope to reset on the next audio callback (or immediately).
    public func resetState() {
        os_unfair_lock_lock(configLock)
        resetRequested = true
        staged.version &+= 1
        os_unfair_lock_unlock(configLock)
    }

    /// Immediately zeroes filter delay registers and limiter state in RAM.
    /// Must only be called while the IOProc is stopped.
    public func clearImmediately() {
        os_unfair_lock_lock(configLock)
        clearFilterStates()
        resetRequested = false
        os_unfair_lock_unlock(configLock)
    }

    /// Processes an interleaved or non-interleaved buffer pair. Safe for real-time audio callbacks.
    public func process(
        input: UnsafePointer<Float>,
        output: UnsafeMutablePointer<Float>,
        frameCount: Int,
        channels: Int,
        interleaved: Bool = true
    ) {
        guard frameCount > 0, channels > 0 else { return }
        syncConfigFromStagingIfAvailable()

        if active.bypassed {
            let totalSamples = frameCount * channels
            if output != input {
                output.update(from: input, count: totalSamples)
            }
            return
        }

        if interleaved && channels >= 2 {
            for frame in 0..<frameCount {
                let base = frame * channels
                let l = Double(input[base])
                let r = Double(input[base + 1])
                let (outL, outR) = processStereoSample(left: l, right: r)
                output[base] = Float(outL)
                output[base + 1] = Float(outR)
                if channels > 2 {
                    for ch in 2..<channels {
                        output[base + ch] = input[base + ch]
                    }
                }
            }
        } else {
            // Mono stream (single channel)
            for frame in 0..<frameCount {
                let sample = Double(input[frame])
                let (outL, _) = processStereoSample(left: sample, right: sample)
                output[frame] = Float(outL)
            }
        }
    }

    /// Processes separate non-interleaved stereo channel pointers. Safe for real-time audio callbacks.
    public func processNonInterleaved(
        leftIn: UnsafePointer<Float>,
        rightIn: UnsafePointer<Float>,
        leftOut: UnsafeMutablePointer<Float>,
        rightOut: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        guard frameCount > 0 else { return }
        syncConfigFromStagingIfAvailable()

        if active.bypassed {
            if leftOut != leftIn {
                leftOut.update(from: leftIn, count: frameCount)
            }
            if rightOut != rightIn {
                rightOut.update(from: rightIn, count: frameCount)
            }
            return
        }

        for frame in 0..<frameCount {
            let (outL, outR) = processStereoSample(left: Double(leftIn[frame]), right: Double(rightIn[frame]))
            leftOut[frame] = Float(outL)
            rightOut[frame] = Float(outR)
        }
    }

    /// Processes a cross-layout pair of `AudioBufferList`s without allocating memory.
    @inline(__always)
    public func processAudioBufferLists(
        input: UnsafePointer<AudioBufferList>,
        output: UnsafeMutablePointer<AudioBufferList>,
        frameCount: Int
    ) {
        guard frameCount > 0 else { return }
        syncConfigFromStagingIfAvailable()

        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outList = UnsafeMutableAudioBufferListPointer(output)

        guard !inList.isEmpty, !outList.isEmpty else { return }

        // Fast path: interleaved stereo -> interleaved stereo
        if inList.count == 1, outList.count == 1,
           inList[0].mNumberChannels == 2, outList[0].mNumberChannels == 2,
           let inPtr = inList[0].mData?.assumingMemoryBound(to: Float.self),
           let outPtr = outList[0].mData?.assumingMemoryBound(to: Float.self) {
            process(input: inPtr, output: outPtr, frameCount: frameCount, channels: 2, interleaved: true)
            return
        }

        // Fast path: non-interleaved stereo -> non-interleaved stereo
        if inList.count >= 2, outList.count >= 2,
           let inL = inList[0].mData?.assumingMemoryBound(to: Float.self),
           let inR = inList[1].mData?.assumingMemoryBound(to: Float.self),
           let outL = outList[0].mData?.assumingMemoryBound(to: Float.self),
           let outR = outList[1].mData?.assumingMemoryBound(to: Float.self) {
            processNonInterleaved(leftIn: inL, rightIn: inR, leftOut: outL, rightOut: outR, frameCount: frameCount)
            if outList.count > 2 {
                zeroExtraOutputBuffers(outList, fromIndex: 2, frameCount: frameCount)
            }
            return
        }

        // General / mixed layout (e.g., interleaved tap -> non-interleaved speakers or mono)
        let inInterleaved = inList.count == 1 && inList[0].mNumberChannels >= 2
        let outInterleaved = outList.count == 1 && outList[0].mNumberChannels >= 2

        let in0 = inList[0].mData?.assumingMemoryBound(to: Float.self)
        let in1 = inList.count > 1 ? inList[1].mData?.assumingMemoryBound(to: Float.self) : nil
        let out0 = outList[0].mData?.assumingMemoryBound(to: Float.self)
        let out1 = outList.count > 1 ? outList[1].mData?.assumingMemoryBound(to: Float.self) : nil

        guard let src0 = in0, let dst0 = out0 else { return }
        let inChannels = Int(inList[0].mNumberChannels)
        let outChannels = Int(outList[0].mNumberChannels)

        for frame in 0..<frameCount {
            let lIn: Double
            let rIn: Double
            if inInterleaved {
                let idx = frame * inChannels
                lIn = Double(src0[idx])
                rIn = Double(src0[idx + 1])
            } else if let src1 = in1 {
                lIn = Double(src0[frame])
                rIn = Double(src1[frame])
            } else {
                let s = Double(src0[frame])
                lIn = s
                rIn = s
            }

            let lOut: Double
            let rOut: Double
            if active.bypassed {
                lOut = lIn.isFinite ? lIn : 0.0
                rOut = rIn.isFinite ? rIn : 0.0
            } else {
                (lOut, rOut) = processStereoSample(left: lIn, right: rIn)
            }

            if outInterleaved {
                let idx = frame * outChannels
                dst0[idx] = Float(lOut)
                dst0[idx + 1] = Float(rOut)
                if outChannels > 2 {
                    for ch in 2..<outChannels {
                        dst0[idx + ch] = 0.0
                    }
                }
            } else if let dst1 = out1 {
                dst0[frame] = Float(lOut)
                dst1[frame] = Float(rOut)
            } else {
                // Mono output device: average L+R
                dst0[frame] = Float(0.5 * (lOut + rOut))
            }
        }

        if !outInterleaved && outList.count > 2 {
            zeroExtraOutputBuffers(outList, fromIndex: 2, frameCount: frameCount)
        }
    }

    // MARK: - Private Audio-Thread Helpers

    @inline(__always)
    private func zeroExtraOutputBuffers(
        _ outList: UnsafeMutableAudioBufferListPointer,
        fromIndex: Int,
        frameCount: Int
    ) {
        for bufIdx in fromIndex..<outList.count {
            let buf = outList[bufIdx]
            guard let ptr = buf.mData?.assumingMemoryBound(to: Float.self),
                  buf.mNumberChannels > 0 else { continue }
            let maxFloats = Int(buf.mDataByteSize) / MemoryLayout<Float>.size
            let samplesToZero = min(frameCount * Int(buf.mNumberChannels), maxFloats)
            if samplesToZero > 0 {
                ptr.initialize(repeating: 0.0, count: samplesToZero)
            }
        }
    }

    @inline(__always)
    private func syncConfigFromStagingIfAvailable() {
        if os_unfair_lock_trylock(configLock) {
            if resetRequested {
                clearFilterStates()
                resetRequested = false
            }
            if staged.version != appliedVersion {
                let srChanged = abs(staged.sampleRate - active.sampleRate) > 1.0
                active = staged
                appliedVersion = staged.version
                if srChanged {
                    updateLimiterTimeConstants(sampleRate: active.sampleRate)
                    clearFilterStates()
                }
            }
            os_unfair_lock_unlock(configLock)
        }
    }

    private func clearFilterStates() {
        for i in 0..<z1.count {
            z1[i] = 0.0
            z2[i] = 0.0
        }
        limiterGain = 1.0
    }

    private func updateLimiterTimeConstants(sampleRate: Double) {
        let sr = max(8_000.0, sampleRate)
        limiterAttackCoeff = exp(-1.0 / (0.0004 * sr))  // ~0.4 ms fast attack
        limiterReleaseCoeff = exp(-1.0 / (0.050 * sr))  // ~50 ms smooth release
    }

    @inline(__always)
    private func processStereoSample(left: Double, right: Double) -> (Double, Double) {
        let safeL = left.isFinite ? left : 0.0
        let safeR = right.isFinite ? right : 0.0
        var xL = safeL * active.preampLinear
        var xR = safeR * active.preampLinear

        let count = active.bandCount
        if count > 0 {
            for b in 0..<count {
                let c = active.coefficients[b]
                let idxL = b &* 2
                let idxR = idxL &+ 1

                // Transposed Direct Form II - Left
                let yL = c.b0 * xL + z1[idxL]
                var nz1L = c.b1 * xL - c.a1 * yL + z2[idxL]
                var nz2L = c.b2 * xL - c.a2 * yL
                if abs(nz1L) < 1e-24 { nz1L = 0.0 }
                if abs(nz2L) < 1e-24 { nz2L = 0.0 }
                z1[idxL] = nz1L
                z2[idxL] = nz2L
                xL = yL

                // Transposed Direct Form II - Right
                let yR = c.b0 * xR + z1[idxR]
                var nz1R = c.b1 * xR - c.a1 * yR + z2[idxR]
                var nz2R = c.b2 * xR - c.a2 * yR
                if abs(nz1R) < 1e-24 { nz1R = 0.0 }
                if abs(nz2R) < 1e-24 { nz2R = 0.0 }
                z1[idxR] = nz1R
                z2[idxR] = nz2R
                xR = yR
            }
        }

        xL *= active.leftGain
        xR *= active.rightGain

        if active.limiterEnabled {
            let peak = max(abs(xL), abs(xR))
            let targetGain = peak > limiterThreshold ? (limiterThreshold / peak) : 1.0
            let coeff = targetGain < limiterGain ? limiterAttackCoeff : limiterReleaseCoeff
            limiterGain = coeff * limiterGain + (1.0 - coeff) * targetGain
            xL *= limiterGain
            xR *= limiterGain

            // Hard safety clamp against instantaneous first-sample transients
            if xL > hardSafetyCeiling { xL = hardSafetyCeiling }
            else if xL < -hardSafetyCeiling { xL = -hardSafetyCeiling }
            if xR > hardSafetyCeiling { xR = hardSafetyCeiling }
            else if xR < -hardSafetyCeiling { xR = -hardSafetyCeiling }
        }

        if !xL.isFinite || !xR.isFinite {
            clearFilterStates()
            return (0.0, 0.0)
        }

        return (xL, xR)
    }
}

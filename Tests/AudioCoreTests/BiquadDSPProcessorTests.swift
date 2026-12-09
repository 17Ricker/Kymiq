@testable import AudioCore
import CoreAudio
import EQModel
import XCTest

final class BiquadDSPProcessorTests: XCTestCase {
    private func generateStereoSine(frequency: Double, sampleRate: Double, frameCount: Int, amplitude: Float = 0.25) -> [Float] {
        var buffer = [Float](repeating: 0.0, count: frameCount * 2)
        for i in 0..<frameCount {
            let s = amplitude * Float(sin(2.0 * Double.pi * frequency * Double(i) / sampleRate))
            buffer[i * 2] = s
            buffer[i * 2 + 1] = s
        }
        return buffer
    }

    private func rms(_ samples: [Float], channel: Int, stride: Int = 2, skipFrames: Int = 2_000) -> Double {
        let totalFrames = samples.count / stride
        var sumSq = 0.0
        var count = 0
        for f in skipFrames..<totalFrames {
            let v = Double(samples[f * stride + channel])
            sumSq += v * v
            count += 1
        }
        return sqrt(sumSq / Double(max(count, 1)))
    }

    func testFlatProfilePreservesSignal() {
        let sr = 48_000.0
        let frames = 8_192
        let dsp = BiquadDSPProcessor(sampleRate: sr)
        dsp.update(profile: PresetLibrary.flat, sampleRate: sr)

        let input = generateStereoSine(frequency: 1_000, sampleRate: sr, frameCount: frames)
        var output = [Float](repeating: 0.0, count: input.count)
        input.withUnsafeBufferPointer { inPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: frames, channels: 2)
            }
        }

        for i in 0..<input.count {
            XCTAssertEqual(output[i], input[i], accuracy: 1e-5)
        }
    }

    func testPeakingBoostAppliesExpectedGain() {
        let sr = 48_000.0
        let frames = 12_000
        let dsp = BiquadDSPProcessor(sampleRate: sr)

        let profile = EQProfile(
            name: "Boost 1k",
            preampDB: 0.0,
            autoPreamp: false,
            limiterEnabled: false,
            bands: [EQBand(frequency: 1_000, gainDB: 6.0, q: 1.41, filterType: .peaking, isEnabled: true)]
        )
        dsp.update(profile: profile, sampleRate: sr)

        let input = generateStereoSine(frequency: 1_000, sampleRate: sr, frameCount: frames, amplitude: 0.2)
        var output = [Float](repeating: 0.0, count: input.count)
        input.withUnsafeBufferPointer { inPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: frames, channels: 2)
            }
        }

        let inRMS = rms(input, channel: 0)
        let outRMS = rms(output, channel: 0)
        let gainDB = 20.0 * log10(outRMS / inRMS)
        XCTAssertEqual(gainDB, 6.0, accuracy: 0.25)
    }

    func testBypassPassesUnmodifiedSignal() {
        let sr = 48_000.0
        let frames = 4_096
        let dsp = BiquadDSPProcessor(sampleRate: sr)

        let profile = EQProfile(
            name: "Extreme",
            preampDB: 6.0,
            autoPreamp: false,
            limiterEnabled: false,
            bands: [EQBand(frequency: 1_000, gainDB: 12.0, q: 1.41, filterType: .peaking, isEnabled: true)]
        )
        dsp.update(profile: profile, sampleRate: sr)
        dsp.setBypass(true)

        let input = generateStereoSine(frequency: 1_000, sampleRate: sr, frameCount: frames)
        var output = [Float](repeating: 0.0, count: input.count)
        input.withUnsafeBufferPointer { inPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: frames, channels: 2)
            }
        }

        XCTAssertEqual(output, input)
    }

    func testBalanceAttenuatesOppositeChannel() {
        let sr = 48_000.0
        let frames = 4_096
        let dsp = BiquadDSPProcessor(sampleRate: sr)

        let leftOnly = EQProfile(name: "Left", preampDB: 0.0, autoPreamp: false, balance: -1.0, limiterEnabled: false, bands: [])
        dsp.update(profile: leftOnly, sampleRate: sr)

        let input = generateStereoSine(frequency: 440, sampleRate: sr, frameCount: frames, amplitude: 0.5)
        var output = [Float](repeating: 0.0, count: input.count)
        input.withUnsafeBufferPointer { inPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: frames, channels: 2)
            }
        }

        XCTAssertGreaterThan(rms(output, channel: 0, skipFrames: 0), 0.3)
        XCTAssertEqual(rms(output, channel: 1, skipFrames: 0), 0.0, accuracy: 1e-6)
    }

    func testPeakLimiterPreventsClipping() {
        let sr = 48_000.0
        let frames = 8_192
        let dsp = BiquadDSPProcessor(sampleRate: sr)

        let hotProfile = EQProfile(
            name: "Hot",
            preampDB: 6.0,
            autoPreamp: false,
            limiterEnabled: true,
            bands: [EQBand(frequency: 1_000, gainDB: 12.0, q: 1.41, filterType: .peaking, isEnabled: true)]
        )
        dsp.update(profile: hotProfile, sampleRate: sr)

        let input = generateStereoSine(frequency: 1_000, sampleRate: sr, frameCount: frames, amplitude: 0.8)
        var output = [Float](repeating: 0.0, count: input.count)
        input.withUnsafeBufferPointer { inPtr in
            output.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: frames, channels: 2)
            }
        }

        let maxSample = output.map { abs($0) }.max() ?? 0
        XCTAssertLessThanOrEqual(maxSample, 1.0)
    }

    func testNaNAndInfinityInputsRecoverCleanly() {
        let sr = 48_000.0
        let frames = 256
        let dsp = BiquadDSPProcessor(sampleRate: sr)
        dsp.update(profile: PresetLibrary.balanced, sampleRate: sr)

        var badInput = [Float](repeating: 0.0, count: frames * 2)
        badInput[0] = .nan
        badInput[1] = .infinity
        badInput[2] = -.infinity
        var badOutput = [Float](repeating: 1.0, count: frames * 2)

        badInput.withUnsafeBufferPointer { inPtr in
            badOutput.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: frames, channels: 2)
            }
        }
        XCTAssertTrue(badOutput.allSatisfy(\.isFinite))
        XCTAssertEqual(badOutput[0], 0.0)

        dsp.clearImmediately()

        let recoveryInput = generateStereoSine(frequency: 1_000, sampleRate: sr, frameCount: 4_096, amplitude: 0.25)
        var recoveryOutput = [Float](repeating: 0.0, count: recoveryInput.count)
        recoveryInput.withUnsafeBufferPointer { inPtr in
            recoveryOutput.withUnsafeMutableBufferPointer { outPtr in
                dsp.process(input: inPtr.baseAddress!, output: outPtr.baseAddress!, frameCount: 4_096, channels: 2)
            }
        }
        XCTAssertTrue(recoveryOutput.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms(recoveryOutput, channel: 0, skipFrames: 1_000), 0.1)
    }

    func testMultiChannelAudioBufferListsZeroExtraChannels() {
        let sr = 48_000.0
        let frames = 128
        let dsp = BiquadDSPProcessor(sampleRate: sr)
        dsp.update(profile: PresetLibrary.balanced, sampleRate: sr)

        // 1) Non-interleaved 4-channel output
        var inCh0 = [Float](repeating: 0.2, count: frames)
        var inCh1 = [Float](repeating: 0.2, count: frames)
        var outCh0 = [Float](repeating: 9.0, count: frames)
        var outCh1 = [Float](repeating: 9.0, count: frames)
        var outCh2 = [Float](repeating: 9.0, count: frames)
        var outCh3 = [Float](repeating: 9.0, count: frames)

        let inNonInterleaved = AudioBufferList.allocate(maximumBuffers: 2)
        let outNonInterleaved = AudioBufferList.allocate(maximumBuffers: 4)
        defer {
            free(inNonInterleaved.unsafeMutablePointer)
            free(outNonInterleaved.unsafeMutablePointer)
        }

        inCh0.withUnsafeMutableBufferPointer { b0 in
            inCh1.withUnsafeMutableBufferPointer { b1 in
                outCh0.withUnsafeMutableBufferPointer { o0 in
                    outCh1.withUnsafeMutableBufferPointer { o1 in
                        outCh2.withUnsafeMutableBufferPointer { o2 in
                            outCh3.withUnsafeMutableBufferPointer { o3 in
                                let byteCount = UInt32(frames * MemoryLayout<Float>.size)
                                inNonInterleaved[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteCount, mData: b0.baseAddress)
                                inNonInterleaved[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteCount, mData: b1.baseAddress)
                                outNonInterleaved[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteCount, mData: o0.baseAddress)
                                outNonInterleaved[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteCount, mData: o1.baseAddress)
                                outNonInterleaved[2] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteCount, mData: o2.baseAddress)
                                outNonInterleaved[3] = AudioBuffer(mNumberChannels: 1, mDataByteSize: byteCount, mData: o3.baseAddress)

                                dsp.processAudioBufferLists(
                                    input: inNonInterleaved.unsafePointer,
                                    output: outNonInterleaved.unsafeMutablePointer,
                                    frameCount: frames
                                )
                            }
                        }
                    }
                }
            }
        }

        XCTAssertTrue(outCh2.allSatisfy { $0 == 0.0 })
        XCTAssertTrue(outCh3.allSatisfy { $0 == 0.0 })

        // 2) Interleaved stereo input -> interleaved 4-channel output
        dsp.clearImmediately()
        var interleavedIn = [Float](repeating: 0.2, count: frames * 2)
        var interleavedOut4ch = [Float](repeating: 9.0, count: frames * 4)

        let inStereoList = AudioBufferList.allocate(maximumBuffers: 1)
        let out4chList = AudioBufferList.allocate(maximumBuffers: 1)
        defer {
            free(inStereoList.unsafeMutablePointer)
            free(out4chList.unsafeMutablePointer)
        }

        interleavedIn.withUnsafeMutableBufferPointer { inBuf in
            interleavedOut4ch.withUnsafeMutableBufferPointer { outBuf in
                inStereoList[0] = AudioBuffer(
                    mNumberChannels: 2,
                    mDataByteSize: UInt32(frames * 2 * MemoryLayout<Float>.size),
                    mData: inBuf.baseAddress
                )
                out4chList[0] = AudioBuffer(
                    mNumberChannels: 4,
                    mDataByteSize: UInt32(frames * 4 * MemoryLayout<Float>.size),
                    mData: outBuf.baseAddress
                )

                dsp.processAudioBufferLists(
                    input: inStereoList.unsafePointer,
                    output: out4chList.unsafeMutablePointer,
                    frameCount: frames
                )
            }
        }

        for f in 0..<frames {
            XCTAssertEqual(interleavedOut4ch[f * 4 + 2], 0.0)
            XCTAssertEqual(interleavedOut4ch[f * 4 + 3], 0.0)
        }
    }
}

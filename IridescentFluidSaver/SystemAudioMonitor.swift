import Foundation
import CoreAudio
import AudioToolbox
import os.lock

final class SystemAudioMonitor {
    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private(set) var isRunning = false
    private(set) var lastError: String?

    private var lock = os_unfair_lock_s()
    private var rawBass: Float = 0.0
    private var rawVocal: Float = 0.0
    private var rawBeat: Float = 0.0
    private var rawVocalOnset: Float = 0.0

    private var avgBass: Float = 0.01
    private var avgVocal: Float = 0.01
    private var lpBass: Float = 0.0
    private var lpVocalLow: Float = 0.0
    private var lpVocalHigh: Float = 0.0

    var currentLevels: (bass: Float, vocal: Float, beat: Float, vocalOnset: Float) {
        os_unfair_lock_lock(&lock)
        let b = rawBass
        let v = rawVocal
        let bt = rawBeat
        let vo = rawVocalOnset
        os_unfair_lock_unlock(&lock)
        return (b, v, bt, vo)
    }

    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        lastError = nil

        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        tapDesc.name = "IridescentFluidSystemTap"
        tapDesc.isPrivate = true
        tapDesc.muteBehavior = .unmuted

        var newTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &newTapID)
        guard tapStatus == noErr, newTapID != kAudioObjectUnknown else {
            lastError = "Tap error (\(tapStatus))"
            return false
        }
        self.tapID = newTapID

        let aggUID = UUID().uuidString
        let aggDict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "IridescentFluidTapDevice",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapDesc.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var newAggID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggDict as CFDictionary, &newAggID)
        guard aggStatus == noErr, newAggID != kAudioObjectUnknown else {
            lastError = "Agg error (\(aggStatus))"
            stop()
            return false
        }
        self.aggregateDeviceID = newAggID

        var newProcID: AudioDeviceIOProcID?
        let procStatus = AudioDeviceCreateIOProcIDWithBlock(&newProcID, newAggID, nil) { [weak self] _, inInputData, _, _, _ in
            guard let self = self else { return }
            let bufferList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
            guard let firstBuf = bufferList.first,
                  let dataPtr = firstBuf.mData,
                  firstBuf.mDataByteSize >= MemoryLayout<Float>.size else {
                return
            }

            let floatCount = Int(firstBuf.mDataByteSize) / MemoryLayout<Float>.size
            let channels = max(Int(firstBuf.mNumberChannels), 1)
            let samples = dataPtr.assumingMemoryBound(to: Float.self)

            var bassSum: Float = 0.0
            var vocalSum: Float = 0.0
            var frameCount = 0

            var lpB = self.lpBass
            var lpVL = self.lpVocalLow
            var lpVH = self.lpVocalHigh

            let alphaBass: Float = 0.025       // ~180Hz low-pass for bass
            let alphaVocalLow: Float = 0.040   // ~300Hz high-pass cutoff
            let alphaVocalHigh: Float = 0.360  // ~3.5kHz low-pass cutoff

            var i = 0
            while i < floatCount {
                var mono: Float = 0.0
                let chEnd = min(i + channels, floatCount)
                for c in i..<chEnd {
                    mono += samples[c]
                }
                mono /= Float(chEnd - i)

                lpB += alphaBass * (mono - lpB)
                bassSum += lpB * lpB

                // Band-pass ~300Hz - 3.5kHz (human vocal range)
                lpVL += alphaVocalLow * (mono - lpVL)
                let noBass = mono - lpVL
                lpVH += alphaVocalHigh * (noBass - lpVH)
                vocalSum += lpVH * lpVH

                frameCount += 1
                i += channels
            }

            self.lpBass = lpB
            self.lpVocalLow = lpVL
            self.lpVocalHigh = lpVH

            if frameCount > 0 {
                let bassRMS = sqrt(bassSum / Float(frameCount))
                let vocalRMS = sqrt(vocalSum / Float(frameCount))

                let instantBass = min(max(bassRMS * 10.0, 0.0), 2.0)
                let instantVocal = min(max(vocalRMS * 13.0, 0.0), 2.0)

                // Bass beat-onset detection
                self.avgBass = self.avgBass * 0.96 + instantBass * 0.04
                let bassThreshold = max(self.avgBass * 1.18, 0.03)
                let bassOnset: Float = instantBass > bassThreshold
                    ? min((instantBass - bassThreshold) * 3.5, 1.5)
                    : 0.0

                // Vocal syllable/phrase onset detection
                self.avgVocal = self.avgVocal * 0.95 + instantVocal * 0.05
                let vocalThreshold = max(self.avgVocal * 1.12, 0.025)
                let vocalOnset: Float = instantVocal > vocalThreshold
                    ? min((instantVocal - vocalThreshold) * 3.8, 1.5)
                    : 0.0

                os_unfair_lock_lock(&self.lock)
                self.rawBass = self.rawBass * 0.45 + instantBass * 0.55
                self.rawVocal = self.rawVocal * 0.40 + instantVocal * 0.60
                self.rawBeat = max(self.rawBeat * 0.84, bassOnset)
                self.rawVocalOnset = max(self.rawVocalOnset * 0.86, vocalOnset)
                os_unfair_lock_unlock(&self.lock)
            }
        }

        guard procStatus == noErr, let validProcID = newProcID else {
            lastError = "IOProc error (\(procStatus))"
            stop()
            return false
        }
        self.ioProcID = validProcID

        let startStatus = AudioDeviceStart(newAggID, validProcID)
        guard startStatus == noErr else {
            lastError = "Start error (\(startStatus))"
            stop()
            return false
        }

        isRunning = true
        return true
    }

    func stop() {
        isRunning = false
        if aggregateDeviceID != kAudioObjectUnknown, let proc = ioProcID {
            AudioDeviceStop(aggregateDeviceID, proc)
            AudioDeviceDestroyIOProcID(aggregateDeviceID, proc)
        }
        ioProcID = nil

        if aggregateDeviceID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = kAudioObjectUnknown
        }

        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = kAudioObjectUnknown
        }

        os_unfair_lock_lock(&lock)
        rawBass = 0.0
        rawVocal = 0.0
        rawBeat = 0.0
        rawVocalOnset = 0.0
        os_unfair_lock_unlock(&lock)
    }

    deinit {
        stop()
    }
}

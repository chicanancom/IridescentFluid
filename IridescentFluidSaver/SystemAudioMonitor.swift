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
    private var rawMid: Float = 0.0
    private var rawBeat: Float = 0.0
    private var avgBass: Float = 0.01
    private var lpState: Float = 0.0

    var currentLevels: (bass: Float, mid: Float, beat: Float) {
        os_unfair_lock_lock(&lock)
        let b = rawBass
        let m = rawMid
        let bt = rawBeat
        os_unfair_lock_unlock(&lock)
        return (b, m, bt)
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
            var midSum: Float = 0.0
            var frameCount = 0
            var lp = self.lpState
            let alpha: Float = 0.025

            var i = 0
            while i < floatCount {
                var mono: Float = 0.0
                let chEnd = min(i + channels, floatCount)
                for c in i..<chEnd {
                    mono += samples[c]
                }
                mono /= Float(chEnd - i)

                lp += alpha * (mono - lp)
                let hi = mono - lp
                bassSum += lp * lp
                midSum += hi * hi
                frameCount += 1
                i += channels
            }

            self.lpState = lp
            if frameCount > 0 {
                let bassRMS = sqrt(bassSum / Float(frameCount))
                let midRMS = sqrt(midSum / Float(frameCount))

                let instantBass = min(max(bassRMS * 10.0, 0.0), 2.0)
                let instantMid = min(max(midRMS * 10.0, 0.0), 2.0)

                // Adaptive beat-onset detection
                self.avgBass = self.avgBass * 0.96 + instantBass * 0.04
                let threshold = max(self.avgBass * 1.18, 0.03)
                let onset: Float = instantBass > threshold
                    ? min((instantBass - threshold) * 3.5, 1.5)
                    : 0.0

                os_unfair_lock_lock(&self.lock)
                self.rawBass = self.rawBass * 0.45 + instantBass * 0.55
                self.rawMid = self.rawMid * 0.45 + instantMid * 0.55
                self.rawBeat = max(self.rawBeat * 0.84, onset)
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
        rawMid = 0.0
        rawBeat = 0.0
        os_unfair_lock_unlock(&lock)
    }

    deinit {
        stop()
    }
}

import AVFoundation
import CoreMedia
import UIKit

class VideoRecorder: NSObject {
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?

    private var isRecording = false
    private var sessionStartTime: CMTime?
    private var currentOutputURL: URL?

    private let recordingQueue = DispatchQueue(label: "com.dashcam.recording")

    // Video settings
    private let videoWidth: Int = 1920
    private let videoHeight: Int = 1080
    private let videoBitRate: Int = 10_000_000 // 10 Mbps
    private let frameRate: Int = 30

    var onRecordingStarted: (() -> Void)?
    var onRecordingStopped: ((URL?) -> Void)?
    var onError: ((Error) -> Void)?

    func startRecording(to url: URL) {
        recordingQueue.async { [weak self] in
            self?.setupWriter(outputURL: url)
        }
    }

    private func setupWriter(outputURL: URL) {
        do {
            // Remove existing file if any
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }

            assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
            currentOutputURL = outputURL

            // Video settings
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: videoWidth,
                AVVideoHeightKey: videoHeight,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: videoBitRate,
                    AVVideoExpectedSourceFrameRateKey: frameRate,
                    AVVideoMaxKeyFrameIntervalKey: frameRate,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                ]
            ]

            videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput?.expectsMediaDataInRealTime = true
            videoInput?.transform = CGAffineTransform(rotationAngle: .pi / 2) // Landscape orientation

            // Pixel buffer adaptor for processing frames
            let sourcePixelBufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: videoWidth,
                kCVPixelBufferHeightKey as String: videoHeight
            ]

            pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: videoInput!,
                sourcePixelBufferAttributes: sourcePixelBufferAttributes
            )

            if assetWriter!.canAdd(videoInput!) {
                assetWriter!.add(videoInput!)
            }

            // Audio settings
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 128000
            ]

            audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audioInput?.expectsMediaDataInRealTime = true

            if assetWriter!.canAdd(audioInput!) {
                assetWriter!.add(audioInput!)
            }

            assetWriter!.startWriting()
            isRecording = true

            DispatchQueue.main.async { [weak self] in
                self?.onRecordingStarted?()
            }

        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.onError?(error)
            }
        }
    }

    func appendVideoSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording,
              let assetWriter = assetWriter,
              let videoInput = videoInput,
              videoInput.isReadyForMoreMediaData else { return }

        recordingQueue.async { [weak self] in
            guard let self = self else { return }

            let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

            if self.sessionStartTime == nil {
                self.sessionStartTime = timestamp
                assetWriter.startSession(atSourceTime: timestamp)
            }

            if videoInput.isReadyForMoreMediaData {
                videoInput.append(sampleBuffer)
            }
        }
    }

    func appendAudioSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording,
              let audioInput = audioInput,
              audioInput.isReadyForMoreMediaData,
              sessionStartTime != nil else { return }

        recordingQueue.async {
            if audioInput.isReadyForMoreMediaData {
                audioInput.append(sampleBuffer)
            }
        }
    }

    func appendPixelBuffer(_ pixelBuffer: CVPixelBuffer, withPresentationTime time: CMTime) {
        guard isRecording,
              let assetWriter = assetWriter,
              let adaptor = pixelBufferAdaptor,
              adaptor.assetWriterInput.isReadyForMoreMediaData else { return }

        recordingQueue.async { [weak self] in
            guard let self = self else { return }

            if self.sessionStartTime == nil {
                self.sessionStartTime = time
                assetWriter.startSession(atSourceTime: time)
            }

            if adaptor.assetWriterInput.isReadyForMoreMediaData {
                adaptor.append(pixelBuffer, withPresentationTime: time)
            }
        }
    }

    func stopRecording() {
        recordingQueue.async { [weak self] in
            guard let self = self,
                  self.isRecording,
                  let assetWriter = self.assetWriter else { return }

            self.isRecording = false

            self.videoInput?.markAsFinished()
            self.audioInput?.markAsFinished()

            assetWriter.finishWriting { [weak self] in
                guard let self = self else { return }

                let outputURL = self.currentOutputURL

                DispatchQueue.main.async {
                    if assetWriter.status == .completed {
                        self.onRecordingStopped?(outputURL)
                    } else {
                        self.onRecordingStopped?(nil)
                        if let error = assetWriter.error {
                            self.onError?(error)
                        }
                    }
                }

                self.cleanup()
            }
        }
    }

    func cancelRecording() {
        recordingQueue.async { [weak self] in
            guard let self = self else { return }

            self.isRecording = false
            self.assetWriter?.cancelWriting()

            // Delete the incomplete file
            if let url = self.currentOutputURL {
                try? FileManager.default.removeItem(at: url)
            }

            self.cleanup()

            DispatchQueue.main.async {
                self.onRecordingStopped?(nil)
            }
        }
    }

    private func cleanup() {
        assetWriter = nil
        videoInput = nil
        audioInput = nil
        pixelBufferAdaptor = nil
        sessionStartTime = nil
        currentOutputURL = nil
    }

    var recordingInProgress: Bool {
        return isRecording
    }
}

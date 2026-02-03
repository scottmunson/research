import AVFoundation
import UIKit
import CoreLocation

protocol CameraManagerDelegate: AnyObject {
    func cameraManager(_ manager: CameraManager, didCaptureFrame image: CGImage)
    func cameraManager(_ manager: CameraManager, didUpdateLocation location: CLLocation)
    func cameraManagerDidStartRecording(_ manager: CameraManager)
    func cameraManagerDidStopRecording(_ manager: CameraManager, fileURL: URL?)
}

class CameraManager: NSObject, ObservableObject {
    @Published var isRunning = false
    @Published var isRecording = false
    @Published var currentLocation: CLLocation?
    @Published var recordingStartTime: Date?

    weak var delegate: CameraManagerDelegate?

    let captureSession = AVCaptureSession()
    private var videoDeviceInput: AVCaptureDeviceInput?
    private var audioDeviceInput: AVCaptureDeviceInput?
    private var videoDataOutput: AVCaptureVideoDataOutput?
    private var movieFileOutput: AVCaptureMovieFileOutput?

    private let sessionQueue = DispatchQueue(label: "com.dashcam.session")
    private let videoOutputQueue = DispatchQueue(label: "com.dashcam.videoOutput")

    private let locationManager = CLLocationManager()
    private var videoRecorder: VideoRecorder?
    private var currentRecordingURL: URL?

    var previewLayer: AVCaptureVideoPreviewLayer?

    override init() {
        super.init()
        setupLocationManager()
    }

    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.requestWhenInUseAuthorization()
    }

    func checkPermissions(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }
        default:
            completion(false)
        }
    }

    func setupSession() {
        sessionQueue.async { [weak self] in
            self?.configureSession()
        }
    }

    private func configureSession() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .hd1920x1080

        // Add video input
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            print("Failed to get video device")
            captureSession.commitConfiguration()
            return
        }

        do {
            let videoInput = try AVCaptureDeviceInput(device: videoDevice)
            if captureSession.canAddInput(videoInput) {
                captureSession.addInput(videoInput)
                videoDeviceInput = videoInput
            }

            // Configure video device for best dashcam performance
            try videoDevice.lockForConfiguration()
            if videoDevice.isExposureModeSupported(.continuousAutoExposure) {
                videoDevice.exposureMode = .continuousAutoExposure
            }
            if videoDevice.isFocusModeSupported(.continuousAutoFocus) {
                videoDevice.focusMode = .continuousAutoFocus
            }
            if videoDevice.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                videoDevice.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            // Set frame rate for smooth video
            videoDevice.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
            videoDevice.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
            videoDevice.unlockForConfiguration()

        } catch {
            print("Failed to create video input: \(error)")
            captureSession.commitConfiguration()
            return
        }

        // Add audio input
        if let audioDevice = AVCaptureDevice.default(for: .audio) {
            do {
                let audioInput = try AVCaptureDeviceInput(device: audioDevice)
                if captureSession.canAddInput(audioInput) {
                    captureSession.addInput(audioInput)
                    audioDeviceInput = audioInput
                }
            } catch {
                print("Failed to create audio input: \(error)")
            }
        }

        // Add video data output for frame processing (plate detection)
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]

        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
            videoDataOutput = videoOutput

            if let connection = videoOutput.connection(with: .video) {
                connection.videoOrientation = .landscapeRight
            }
        }

        // Add movie file output for recording
        let movieOutput = AVCaptureMovieFileOutput()
        movieOutput.maxRecordedDuration = CMTime(seconds: 3600, preferredTimescale: 1) // 1 hour max

        if captureSession.canAddOutput(movieOutput) {
            captureSession.addOutput(movieOutput)
            movieFileOutput = movieOutput

            if let connection = movieOutput.connection(with: .video) {
                connection.videoOrientation = .landscapeRight
                if connection.isVideoStabilizationSupported {
                    connection.preferredVideoStabilizationMode = .auto
                }
            }
        }

        captureSession.commitConfiguration()
    }

    func startRunning() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.captureSession.isRunning {
                self.captureSession.startRunning()
                DispatchQueue.main.async {
                    self.isRunning = true
                }
            }
        }

        locationManager.startUpdatingLocation()
    }

    func stopRunning() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.captureSession.isRunning {
                self.captureSession.stopRunning()
                DispatchQueue.main.async {
                    self.isRunning = false
                }
            }
        }

        locationManager.stopUpdatingLocation()
    }

    func startRecording() {
        guard let movieFileOutput = movieFileOutput else { return }

        sessionQueue.async { [weak self] in
            guard let self = self else { return }

            let outputURL = StorageManager.shared.generateVideoURL()
            self.currentRecordingURL = outputURL

            movieFileOutput.startRecording(to: outputURL, recordingDelegate: self)

            DispatchQueue.main.async {
                self.isRecording = true
                self.recordingStartTime = Date()
                self.delegate?.cameraManagerDidStartRecording(self)
            }
        }
    }

    func stopRecording() {
        guard let movieFileOutput = movieFileOutput, movieFileOutput.isRecording else { return }

        movieFileOutput.stopRecording()
    }

    func createPreviewLayer() -> AVCaptureVideoPreviewLayer {
        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = .resizeAspectFill
        layer.connection?.videoOrientation = .landscapeRight
        previewLayer = layer
        return layer
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()

        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return }

        delegate?.cameraManager(self, didCaptureFrame: cgImage)
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate
extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isRecording = false
            self.recordingStartTime = nil

            if let error = error {
                print("Recording error: \(error)")
                self.delegate?.cameraManagerDidStopRecording(self, fileURL: nil)
            } else {
                self.delegate?.cameraManagerDidStopRecording(self, fileURL: outputFileURL)
            }
        }
    }
}

// MARK: - CLLocationManagerDelegate
extension CameraManager: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.currentLocation = location
            self.delegate?.cameraManager(self, didUpdateLocation: location)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }
}

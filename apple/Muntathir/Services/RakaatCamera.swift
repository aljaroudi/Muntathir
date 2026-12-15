// iPhone and iPad only: Macs have no compass or front-camera sujood tracking.
#if os(iOS)
    import AVFoundation
    import CoreImage

    /// Capture configuration, delegate callbacks, and image processing share one serial executor.
    actor RakaatCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        nonisolated let queue = DispatchSerialQueue(label: "com.aljaroudi.Muntathir.rakaat")
        nonisolated var unownedExecutor: UnownedSerialExecutor {
            queue.asUnownedSerialExecutor()
        }

        private let capture = AVCaptureSession()
        private let context = CIContext(options: [.cacheIntermediates: false])
        private var device: AVCaptureDevice?
        /// Tracks which way is up, so the preview stays level in any orientation or fold.
        private var rotation: AVCaptureDevice.RotationCoordinator?
        /// The rotation the output connection already applies to buffers.
        private var connectionRotation: CGFloat = 0
        private var detector = RakaatDetector(target: 2)
        private var firstTime: Double?
        private var lastTime = -Double.infinity
        private var exposureLocked = false
        private var preparation = RakaatPreparation()
        private var preparationTimeout: Task<Void, Never>?
        private var continuation: AsyncStream<Update>.Continuation?

        struct Update: Sendable {
            let preview: CGImage?
            let count: Int
            let calibrated: Bool
            let complete: Bool
            var failure: RakaatPreparation.Failure?
        }

        enum Failure: Error { case unavailable }

        func start(target: Int) throws -> AsyncStream<Update> {
            stop()
            detector = RakaatDetector(target: target)
            firstTime = nil
            lastTime = -.infinity
            exposureLocked = false
            preparation = RakaatPreparation()
            capture.beginConfiguration()
            for input in capture.inputs {
                capture.removeInput(input)
            }
            for output in capture.outputs {
                capture.removeOutput(output)
            }
            guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                  let input = try? AVCaptureDeviceInput(device: camera), capture.canAddInput(input)
            else { capture.commitConfiguration(); throw Failure.unavailable }
            device = camera
            if capture.canSetSessionPreset(.low) {
                capture.sessionPreset = .low
            }
            capture.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: queue)
            guard capture.canAddOutput(output) else { capture.commitConfiguration(); throw Failure.unavailable }
            capture.addOutput(output)
            capture.commitConfiguration()
            rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
            connectionRotation = output.connection(with: .video)?.videoRotationAngle ?? 0
            try camera.lockForConfiguration()
            if camera.isExposureModeSupported(.continuousAutoExposure) {
                camera.exposureMode = .continuousAutoExposure
            }
            if camera.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                camera.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            if camera.isFocusModeSupported(.continuousAutoFocus) {
                camera.focusMode = .continuousAutoFocus
            }
            if camera.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 10 && $0.maxFrameRate >= 10 }) {
                camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 10)
                camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 10)
            }
            camera.unlockForConfiguration()
            let pair = AsyncStream<Update>.makeStream(bufferingPolicy: .bufferingNewest(1))
            continuation = pair.continuation
            capture.startRunning()
            return pair.stream
        }

        /// Counts a new prayer with the existing configuration, locked exposure, and baseline, skipping calibration.
        func resume(target: Int) throws -> AsyncStream<Update> {
            stop()
            guard device != nil, exposureLocked, let baseline = detector.baseline else { throw Failure.unavailable }
            detector = RakaatDetector(target: target, baseline: baseline)
            firstTime = nil
            lastTime = -.infinity
            let pair = AsyncStream<Update>.makeStream(bufferingPolicy: .bufferingNewest(1))
            continuation = pair.continuation
            capture.startRunning()
            return pair.stream
        }

        func stop() {
            preparationTimeout?.cancel()
            preparationTimeout = nil
            if capture.isRunning {
                capture.stopRunning()
            }
            continuation?.finish()
            continuation = nil
        }

        nonisolated func captureOutput(_: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from _: AVCaptureConnection) {
            // AVFoundation delivers on our executor; the buffer never escapes this synchronous callback.
            nonisolated(unsafe) let isolatedSample = sampleBuffer
            assumeIsolated { camera in camera.process(isolatedSample) }
        }

        private func process(_ sample: CMSampleBuffer) {
            guard continuation != nil, let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
            let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
            guard time - lastTime >= 0.095 else { return }
            lastTime = time
            if firstTime == nil {
                firstTime = time
                // A stalled capture must not leave calibration waiting for another frame.
                preparationTimeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(10)) } catch { return }
                    await self?.expirePreparation()
                }
            }
            let elapsed = time - (firstTime ?? time)
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            guard let base = CVPixelBufferGetBaseAddress(buffer) else {
                CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
                return
            }
            let bytes = base.assumingMemoryBound(to: UInt8.self)
            let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
            let stride = CVPixelBufferGetBytesPerRow(buffer)
            var sum = 0.0, count = 0.0
            for y in Swift.stride(from: 0, to: height, by: 8) {
                for x in Swift.stride(from: 0, to: width, by: 8) {
                    let i = y * stride + x * 4
                    sum += 0.0722 * Double(bytes[i]) + 0.7152 * Double(bytes[i + 1]) + 0.2126 * Double(bytes[i + 2])
                    count += 1
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
            let light = sum / max(count, 1) / 255
            if detector.baseline == nil,
               let failure = preparation.sample(light, elapsed: elapsed)
            {
                continuation?.yield(Update(preview: nil, count: 0, calibrated: false,
                                           complete: false, failure: failure))
                finish()
                return
            }
            let source = CIImage(cvPixelBuffer: buffer).oriented(previewOrientation)
            let preview = context.createCGImage(source, from: source.extent)
            if !exposureLocked, let device {
                // Keep the preview live while exposure settles, before measuring the baseline. Focus and white
                // balance barely affect mean brightness, and the cap keeps a camera that never settles from stalling.
                guard !device.isAdjustingExposure || elapsed >= 1.5 else {
                    publish(preview: preview)
                    return
                }
                do {
                    try device.lockForConfiguration()
                    defer { device.unlockForConfiguration() }
                    guard device.isExposureModeSupported(.locked) else { finish(); return }
                    // Exposure compensation would otherwise erase the shadow we are measuring.
                    device.exposureMode = .locked
                    if device.isWhiteBalanceModeSupported(.locked) {
                        device.whiteBalanceMode = .locked
                    }
                    guard device.exposureMode == .locked else { finish(); return }
                    exposureLocked = true
                } catch { finish(); return }
                // This frame predates the lock. Start baseline sampling with the next frame.
                publish(preview: preview)
                return
            }
            guard exposureLocked else { finish(); return }
            detector.sample(light, at: time)
            if detector.baseline != nil {
                preparationTimeout?.cancel()
                preparationTimeout = nil
            }
            publish(preview: preview)
            if detector.complete {
                // Finish the callback before the consumer stops the capture session.
                finish()
            }
        }

        /// Rotates buffers level with the horizon and mirrors them, like the front camera's own preview.
        /// Lying flat for sujood, the coordinator keeps the angle from when the phone was last upright.
        private var previewOrientation: CGImagePropertyOrientation {
            let angle = (rotation?.videoRotationAngleForHorizonLevelCapture ?? 90) - connectionRotation
            switch Int((angle / 90).rounded()) & 3 {
            case 0: return .upMirrored
            case 2: return .downMirrored
            case 3: return .rightMirrored
            default: return .leftMirrored
            }
        }

        private func expirePreparation() {
            guard !Task.isCancelled, continuation != nil, detector.baseline == nil else { return }
            continuation?.yield(Update(preview: nil, count: 0, calibrated: false,
                                       complete: false, failure: .unstable))
            finish()
        }

        private func finish() {
            preparationTimeout?.cancel()
            preparationTimeout = nil
            continuation?.finish()
            continuation = nil
        }

        private func publish(preview: CGImage?) {
            continuation?.yield(Update(preview: preview, count: detector.sujoodCount,
                                       calibrated: detector.baseline != nil, complete: detector.complete))
        }
    }
#endif

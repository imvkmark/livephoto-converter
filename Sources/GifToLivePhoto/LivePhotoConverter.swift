import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct LivePhotoConversionResult {
    let stillImageURL: URL
    let pairedVideoURL: URL
    let assetIdentifier: String
}

struct LivePhotoConversionProgress {
    let fraction: Double
    let currentFileFraction: Double
    let stage: String
}

final class ConversionCancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

enum LivePhotoConverterError: LocalizedError {
    case imageDestinationUnavailable
    case stillImageWriteFailed
    case writerSetupFailed
    case readerSetupFailed
    case pixelBufferCreationFailed
    case appendFailed
    case metadataSetupFailed
    case cancelled
    case emptyFrameSequence
    case emptyVideoFrames
    case unsupportedInput
    case videoTrackUnavailable

    var errorDescription: String? {
        switch self {
        case .imageDestinationUnavailable:
            return "The JPEG destination could not be created."
        case .stillImageWriteFailed:
            return "The JPEG still image could not be written."
        case .writerSetupFailed:
            return "The MOV writer could not be prepared."
        case .readerSetupFailed:
            return "The source video could not be read for export."
        case .pixelBufferCreationFailed:
            return "A video frame could not be converted into a pixel buffer."
        case .appendFailed:
            return "The MOV output could not be completed."
        case .metadataSetupFailed:
            return "The Live Photo metadata track could not be prepared."
        case .cancelled:
            return "The conversion was cancelled."
        case .emptyFrameSequence:
            return "The GIF does not contain any usable frames."
        case .emptyVideoFrames:
            return "The source video did not produce any readable frames."
        case .unsupportedInput:
            return "This file type is not supported for Live Photo conversion."
        case .videoTrackUnavailable:
            return "The selected video does not contain a readable video track."
        }
    }
}

struct LivePhotoConverter {
    private let fileManager = FileManager.default
    private let timescale: CMTimeScale = 600
    private let ciContext = CIContext(options: nil)

    func convert(
        sourceAt sourceURL: URL,
        kind: SourceMediaKind,
        outputDirectory: URL,
        baseName: String,
        settings: LivePhotoConversionSettings = .default,
        cancellationToken: ConversionCancellationToken? = nil,
        progress: @escaping @Sendable (LivePhotoConversionProgress) -> Void = { _ in }
    ) throws -> LivePhotoConversionResult {
        switch kind {
        case .gif:
            return try convertGIF(
                gifURL: sourceURL,
                outputDirectory: outputDirectory,
                baseName: baseName,
                settings: settings,
                cancellationToken: cancellationToken,
                progress: progress
            )
        case .video:
            return try convertVideo(
                videoURL: sourceURL,
                outputDirectory: outputDirectory,
                baseName: baseName,
                settings: settings,
                cancellationToken: cancellationToken,
                progress: progress
            )
        }
    }

    private func convertGIF(
        gifURL: URL,
        outputDirectory: URL,
        baseName: String,
        settings: LivePhotoConversionSettings,
        cancellationToken: ConversionCancellationToken?,
        progress: @escaping @Sendable (LivePhotoConversionProgress) -> Void
    ) throws -> LivePhotoConversionResult {
        try checkCancellation(cancellationToken)
        progress(.init(fraction: 0.05, currentFileFraction: 0.05, stage: "Decoding GIF frames"))

        let gif = try GIFDecoder.decode(url: gifURL)
        let preparedFrames = try preparedFrames(from: gif, settings: settings, cancellationToken: cancellationToken)
        guard !preparedFrames.isEmpty else {
            throw LivePhotoConverterError.emptyFrameSequence
        }

        let assetIdentifier = UUID().uuidString
        let sanitizedBaseName = baseName.isEmpty ? "LivePhoto" : baseName
        let stillImageURL = outputDirectory.appendingPathComponent("\(sanitizedBaseName).jpg")
        let pairedVideoURL = outputDirectory.appendingPathComponent("\(sanitizedBaseName).mov")
        let outputSize = videoSize(for: gif.size, cropMode: settings.cropMode)

        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try removeIfNeeded(at: stillImageURL)
        try removeIfNeeded(at: pairedVideoURL)

        try checkCancellation(cancellationToken)
        progress(.init(fraction: 0.18, currentFileFraction: 0.18, stage: "Preparing still image"))

        let stillFrame = preparedFrames[preparedFrames.count / 2].cgImage
        let processedStill = try processedImage(from: stillFrame, outputSize: outputSize, settings: settings)
        try writeStillImage(processedStill, to: stillImageURL, assetIdentifier: assetIdentifier, quality: settings.quality)

        try checkCancellation(cancellationToken)
        progress(.init(fraction: 0.32, currentFileFraction: 0.32, stage: "Encoding motion video"))

        try writeMotionVideo(
            from: preparedFrames,
            sourceSize: gif.size,
            outputSize: outputSize,
            to: pairedVideoURL,
            assetIdentifier: assetIdentifier,
            settings: settings,
            cancellationToken: cancellationToken,
            progress: { frameFraction in
                let normalized = 0.32 + (frameFraction * 0.68)
                progress(.init(fraction: normalized, currentFileFraction: frameFraction, stage: "Encoding motion video"))
            }
        )

        return LivePhotoConversionResult(
            stillImageURL: stillImageURL,
            pairedVideoURL: pairedVideoURL,
            assetIdentifier: assetIdentifier
        )
    }

    private func writeStillImage(_ image: CGImage, to url: URL, assetIdentifier: String, quality: Double) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            )
        else {
            throw LivePhotoConverterError.imageDestinationUnavailable
        }

        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
            kCGImagePropertyMakerAppleDictionary: [
                "17": assetIdentifier
            ]
        ]

        CGImageDestinationAddImage(destination, image, properties as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw LivePhotoConverterError.stillImageWriteFailed
        }
    }

    private func convertVideo(
        videoURL: URL,
        outputDirectory: URL,
        baseName: String,
        settings: LivePhotoConversionSettings,
        cancellationToken: ConversionCancellationToken?,
        progress: @escaping @Sendable (LivePhotoConversionProgress) -> Void
    ) throws -> LivePhotoConversionResult {
        try checkCancellation(cancellationToken)
        progress(.init(fraction: 0.06, currentFileFraction: 0.06, stage: "Reading video track"))

        let asset = AVURLAsset(url: videoURL)
        guard let videoTrack = asset.tracks(withMediaType: .video).first else {
            throw LivePhotoConverterError.videoTrackUnavailable
        }

        let clipRange = videoClipTimeRange(for: asset, settings: settings)

        let sourceSize = absoluteVideoSize(for: videoTrack)
        let outputSize = videoSize(for: sourceSize, cropMode: settings.cropMode)
        let assetIdentifier = UUID().uuidString
        let sanitizedBaseName = baseName.isEmpty ? "LivePhoto" : baseName
        let stillImageURL = outputDirectory.appendingPathComponent("\(sanitizedBaseName).jpg")
        let pairedVideoURL = outputDirectory.appendingPathComponent("\(sanitizedBaseName).mov")

        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try removeIfNeeded(at: stillImageURL)
        try removeIfNeeded(at: pairedVideoURL)

        try checkCancellation(cancellationToken)
        progress(.init(fraction: 0.2, currentFileFraction: 0.2, stage: "Preparing still image"))

        let previewTime = clipRange.start + CMTime(seconds: max(clipRange.duration.seconds / 2, 0), preferredTimescale: timescale)
        let stillFrame = try generateStillImage(from: asset, at: previewTime)
        let processedStill = try processedImage(from: stillFrame, outputSize: outputSize, settings: settings)
        try writeStillImage(processedStill, to: stillImageURL, assetIdentifier: assetIdentifier, quality: settings.quality)

        try checkCancellation(cancellationToken)
        progress(.init(fraction: 0.36, currentFileFraction: 0.36, stage: "Encoding motion video"))

        try writeMotionVideo(
            from: asset,
            videoTrack: videoTrack,
            timeRange: clipRange,
            outputSize: outputSize,
            to: pairedVideoURL,
            assetIdentifier: assetIdentifier,
            settings: settings,
            cancellationToken: cancellationToken,
            progress: { frameFraction in
                let normalized = 0.36 + (frameFraction * 0.64)
                progress(.init(fraction: normalized, currentFileFraction: frameFraction, stage: "Encoding motion video"))
            }
        )

        return LivePhotoConversionResult(
            stillImageURL: stillImageURL,
            pairedVideoURL: pairedVideoURL,
            assetIdentifier: assetIdentifier
        )
    }

    private func writeMotionVideo(
        from frames: [DecodedGIFFrame],
        sourceSize: CGSize,
        outputSize: CGSize,
        to url: URL,
        assetIdentifier: String,
        settings: LivePhotoConversionSettings,
        cancellationToken: ConversionCancellationToken?,
        progress: @escaping (Double) -> Void
    ) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)

        let averageBitRate = max(2_000_000, Int(Double(outputSize.width * outputSize.height) * 7.5 * settings.quality))
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: outputSize.width,
                AVVideoHeightKey: outputSize.height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: averageBitRate,
                    AVVideoMaxKeyFrameIntervalKey: settings.frameRate
                ]
            ]
        )
        videoInput.expectsMediaDataInRealTime = false

        let pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: outputSize.width,
                kCVPixelBufferHeightKey as String: outputSize.height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ]
        )

        guard writer.canAdd(videoInput) else {
            throw LivePhotoConverterError.writerSetupFailed
        }
        writer.add(videoInput)

        let metadataInput = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: try stillImageTimeMetadataDescription())
        let metadataAdaptor = AVAssetWriterInputMetadataAdaptor(assetWriterInput: metadataInput)

        guard writer.canAdd(metadataInput) else {
            throw LivePhotoConverterError.metadataSetupFailed
        }
        writer.add(metadataInput)

        writer.metadata = [contentIdentifierMetadataItem(for: assetIdentifier)]

        guard writer.startWriting() else {
            throw writer.error ?? LivePhotoConverterError.writerSetupFailed
        }

        writer.startSession(atSourceTime: .zero)

        let totalDuration = frames.reduce(0) { $0 + $1.duration }
        let stillTime = CMTime(seconds: totalDuration / 2, preferredTimescale: timescale)
        try appendStillImageTimeMetadata(
            at: stillTime,
            duration: CMTime(seconds: 0.03, preferredTimescale: timescale),
            adaptor: metadataAdaptor,
            input: metadataInput
        )

        var frameStartTime = CMTime.zero
        let frameCount = Double(max(frames.count, 1))

        for (index, frame) in frames.enumerated() {
            try checkCancellation(cancellationToken)
            waitUntilReady(videoInput)

            guard let pixelBufferPool = pixelBufferAdaptor.pixelBufferPool else {
                throw LivePhotoConverterError.pixelBufferCreationFailed
            }

            let processedFrame = try processedImage(from: frame.cgImage, outputSize: outputSize, settings: settings)
            let buffer = try makePixelBuffer(from: processedFrame, size: outputSize, pool: pixelBufferPool)
            guard pixelBufferAdaptor.append(buffer, withPresentationTime: frameStartTime) else {
                throw writer.error ?? LivePhotoConverterError.appendFailed
            }

            frameStartTime = frameStartTime + CMTime(seconds: frame.duration, preferredTimescale: timescale)
            progress(Double(index + 1) / frameCount)
        }

        videoInput.markAsFinished()
        metadataInput.markAsFinished()

        let semaphore = DispatchSemaphore(value: 0)
        var finishError: Error?

        writer.finishWriting {
            finishError = writer.error
            semaphore.signal()
        }

        semaphore.wait()

        if let finishError {
            throw finishError
        }
    }

    private func writeMotionVideo(
        from asset: AVAsset,
        videoTrack: AVAssetTrack,
        timeRange: CMTimeRange,
        outputSize: CGSize,
        to url: URL,
        assetIdentifier: String,
        settings: LivePhotoConversionSettings,
        cancellationToken: ConversionCancellationToken?,
        progress: @escaping (Double) -> Void
    ) throws {
        let reader = try AVAssetReader(asset: asset)
        let readerOutput = AVAssetReaderTrackOutput(
            track: videoTrack,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
        )
        readerOutput.alwaysCopiesSampleData = false

        guard reader.canAdd(readerOutput) else {
            throw LivePhotoConverterError.readerSetupFailed
        }
        reader.add(readerOutput)
        reader.timeRange = timeRange

        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let averageBitRate = max(2_000_000, Int(Double(outputSize.width * outputSize.height) * 7.5 * settings.quality))
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: outputSize.width,
                AVVideoHeightKey: outputSize.height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: averageBitRate,
                    AVVideoMaxKeyFrameIntervalKey: max(Int(videoTrack.nominalFrameRate.rounded()), settings.frameRate)
                ]
            ]
        )
        videoInput.expectsMediaDataInRealTime = false

        let pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: outputSize.width,
                kCVPixelBufferHeightKey as String: outputSize.height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ]
        )

        guard writer.canAdd(videoInput) else {
            throw LivePhotoConverterError.writerSetupFailed
        }
        writer.add(videoInput)

        let metadataInput = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: try stillImageTimeMetadataDescription())
        let metadataAdaptor = AVAssetWriterInputMetadataAdaptor(assetWriterInput: metadataInput)

        guard writer.canAdd(metadataInput) else {
            throw LivePhotoConverterError.metadataSetupFailed
        }
        writer.add(metadataInput)

        writer.metadata = [contentIdentifierMetadataItem(for: assetIdentifier)]

        guard reader.startReading() else {
            throw reader.error ?? LivePhotoConverterError.readerSetupFailed
        }

        guard writer.startWriting() else {
            throw writer.error ?? LivePhotoConverterError.writerSetupFailed
        }

        writer.startSession(atSourceTime: .zero)

        let stillTime = CMTime(seconds: timeRange.duration.seconds / 2, preferredTimescale: timescale)
        try appendStillImageTimeMetadata(
            at: stillTime,
            duration: CMTime(seconds: 0.03, preferredTimescale: timescale),
            adaptor: metadataAdaptor,
            input: metadataInput
        )

        let estimatedFrameCount = max(Int((timeRange.duration.seconds * Double(max(videoTrack.nominalFrameRate, 1))).rounded()), 1)
        var processedFrames = 0
        let trackTransform = videoTrack.preferredTransform

        while reader.status == .reading {
            try checkCancellation(cancellationToken)
            waitUntilReady(videoInput)

            guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else {
                break
            }

            guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                throw LivePhotoConverterError.pixelBufferCreationFailed
            }

            let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            let outputPresentationTime = max(CMTime.zero, presentationTime - timeRange.start)
            let processedFrame = try processedImage(from: imageBuffer, applying: trackTransform, outputSize: outputSize, settings: settings)
            guard let pixelBufferPool = pixelBufferAdaptor.pixelBufferPool else {
                throw LivePhotoConverterError.pixelBufferCreationFailed
            }

            let buffer = try makePixelBuffer(from: processedFrame, size: outputSize, pool: pixelBufferPool)
            guard pixelBufferAdaptor.append(buffer, withPresentationTime: outputPresentationTime) else {
                throw writer.error ?? LivePhotoConverterError.appendFailed
            }

            processedFrames += 1
            progress(min(Double(processedFrames) / Double(estimatedFrameCount), 0.99))
        }

        if reader.status == .failed {
            throw reader.error ?? LivePhotoConverterError.readerSetupFailed
        }

        guard processedFrames > 0 else {
            throw LivePhotoConverterError.emptyVideoFrames
        }

        videoInput.markAsFinished()
        metadataInput.markAsFinished()

        let semaphore = DispatchSemaphore(value: 0)
        var finishError: Error?

        writer.finishWriting {
            finishError = writer.error
            semaphore.signal()
        }

        semaphore.wait()

        if let finishError {
            throw finishError
        }
    }

    private func preparedFrames(
        from gif: DecodedGIF,
        settings: LivePhotoConversionSettings,
        cancellationToken: ConversionCancellationToken?
    ) throws -> [DecodedGIFFrame] {
        try checkCancellation(cancellationToken)

        let baseFrames = loopedFrames(from: gif.frames, mode: settings.loopMode)
        let scaledFrames = baseFrames.map {
            DecodedGIFFrame(cgImage: $0.cgImage, duration: max(0.02, $0.duration * settings.durationMultiplier))
        }

        let totalDuration = scaledFrames.reduce(0) { $0 + $1.duration }
        guard totalDuration > 0 else {
            return scaledFrames
        }

        let cappedFrameCount = max(1, min(240, Int(ceil(totalDuration * Double(settings.frameRate)))))
        let sampleDuration = totalDuration / Double(cappedFrameCount)
        var sampledFrames: [DecodedGIFFrame] = []
        sampledFrames.reserveCapacity(cappedFrameCount)

        var cursor = 0.0
        for _ in 0 ..< cappedFrameCount {
            try checkCancellation(cancellationToken)
            let sampledImage = image(at: cursor, from: scaledFrames)
            sampledFrames.append(DecodedGIFFrame(cgImage: sampledImage, duration: sampleDuration))
            cursor += sampleDuration
        }

        return sampledFrames
    }

    private func loopedFrames(from frames: [DecodedGIFFrame], mode: LoopMode) -> [DecodedGIFFrame] {
        switch mode {
        case .noLoop:
            return frames
        case .repeatPlayback:
            return frames + frames
        case .bounce:
            guard frames.count > 2 else {
                return frames + frames.reversed()
            }

            return frames + frames.dropFirst().dropLast().reversed()
        }
    }

    private func image(at time: Double, from frames: [DecodedGIFFrame]) -> CGImage {
        var elapsed = 0.0
        for frame in frames {
            elapsed += frame.duration
            if time <= elapsed {
                return frame.cgImage
            }
        }

        return frames.last!.cgImage
    }

    private func processedImage(from image: CGImage, outputSize: CGSize, settings: LivePhotoConversionSettings) throws -> CGImage {
        let ciImage = CIImage(cgImage: image)
        return try processedImage(from: ciImage, outputSize: outputSize, settings: settings)
    }

    private func processedImage(from pixelBuffer: CVPixelBuffer, outputSize: CGSize, settings: LivePhotoConversionSettings) throws -> CGImage {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        return try processedImage(from: ciImage, outputSize: outputSize, settings: settings)
    }

    private func processedImage(from pixelBuffer: CVPixelBuffer, applying transform: CGAffineTransform, outputSize: CGSize, settings: LivePhotoConversionSettings) throws -> CGImage {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).transformed(by: transform)
        return try processedImage(from: normalizedImage(ciImage), outputSize: outputSize, settings: settings)
    }

    private func processedImage(from ciImage: CIImage, outputSize: CGSize, settings: LivePhotoConversionSettings) throws -> CGImage {
        let normalized = normalizedImage(ciImage)
        let cropRect = aspectFillRect(sourceSize: normalized.extent.size, canvasSize: outputSize)
        let translated = normalized.transformed(by: CGAffineTransform(translationX: -cropRect.origin.x, y: -cropRect.origin.y))

        let scaleTransform = CGAffineTransform(
            scaleX: outputSize.width / cropRect.size.width,
            y: outputSize.height / cropRect.size.height
        )

        var workingImage = translated.transformed(by: scaleTransform)

        if settings.enhanceColor {
            let filter = CIFilter(name: "CIColorControls")
            filter?.setValue(workingImage, forKey: kCIInputImageKey)
            filter?.setValue(1.08, forKey: kCIInputSaturationKey)
            filter?.setValue(1.04, forKey: kCIInputContrastKey)
            workingImage = filter?.outputImage ?? workingImage
        }

        if settings.sharpen {
            let filter = CIFilter(name: "CISharpenLuminance")
            filter?.setValue(workingImage, forKey: kCIInputImageKey)
            filter?.setValue(0.35, forKey: kCIInputSharpnessKey)
            workingImage = filter?.outputImage ?? workingImage
        }

        let renderRect = CGRect(origin: .zero, size: outputSize)
        guard let rendered = ciContext.createCGImage(workingImage, from: renderRect) else {
            throw LivePhotoConverterError.pixelBufferCreationFailed
        }

        return rendered
    }

    private func normalizedImage(_ image: CIImage) -> CIImage {
        let extent = image.extent.integral
        guard extent.origin != .zero else {
            return image
        }

        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }

    private func generateStillImage(from asset: AVAsset, at time: CMTime) throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        return try generator.copyCGImage(at: time, actualTime: nil)
    }

    private func absoluteVideoSize(for track: AVAssetTrack) -> CGSize {
        let transformed = track.naturalSize.applying(track.preferredTransform)
        return CGSize(width: abs(transformed.width), height: abs(transformed.height))
    }

    private func videoClipTimeRange(for asset: AVAsset, settings: LivePhotoConversionSettings) -> CMTimeRange {
        let assetDuration = max(asset.duration.seconds, 0)
        let clip = settings.videoClip.clamped(to: assetDuration)
        let start = CMTime(seconds: clip.startTime, preferredTimescale: timescale)
        let end = CMTime(seconds: clip.endTime ?? assetDuration, preferredTimescale: timescale)
        return CMTimeRange(start: start, end: end)
    }

    private func aspectFillRect(sourceSize: CGSize, canvasSize: CGSize) -> CGRect {
        let targetRatio = canvasSize.width / canvasSize.height
        let sourceRatio = sourceSize.width / sourceSize.height

        if abs(sourceRatio - targetRatio) < 0.001 {
            return CGRect(origin: .zero, size: sourceSize)
        }

        if sourceRatio > targetRatio {
            let targetWidth = sourceSize.height * targetRatio
            let x = (sourceSize.width - targetWidth) / 2
            return CGRect(x: x, y: 0, width: targetWidth, height: sourceSize.height)
        }

        let targetHeight = sourceSize.width / targetRatio
        let y = (sourceSize.height - targetHeight) / 2
        return CGRect(x: 0, y: y, width: sourceSize.width, height: targetHeight)
    }

    private func contentIdentifierMetadataItem(for assetIdentifier: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.keySpace = .quickTimeMetadata
        item.key = AVMetadataKey.quickTimeMetadataKeyContentIdentifier as NSString
        item.value = assetIdentifier as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return item.copy() as! AVMetadataItem
    }

    private func stillImageTimeMetadataDescription() throws -> CMFormatDescription {
        let specification: NSDictionary = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: "mdta/com.apple.quicktime.still-image-time",
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: kCMMetadataBaseDataType_SInt8
        ]

        var description: CMFormatDescription?
        let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
            allocator: kCFAllocatorDefault,
            metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: [specification] as CFArray,
            formatDescriptionOut: &description
        )

        guard status == noErr, let description else {
            throw LivePhotoConverterError.metadataSetupFailed
        }

        return description
    }

    private func appendStillImageTimeMetadata(
        at time: CMTime,
        duration: CMTime,
        adaptor: AVAssetWriterInputMetadataAdaptor,
        input: AVAssetWriterInput
    ) throws {
        waitUntilReady(input)

        let stillImageTime = AVMutableMetadataItem()
        stillImageTime.keySpace = .quickTimeMetadata
        stillImageTime.key = "com.apple.quicktime.still-image-time" as NSString
        stillImageTime.value = 0 as NSNumber
        stillImageTime.dataType = kCMMetadataBaseDataType_SInt8 as String

        let group = AVTimedMetadataGroup(
            items: [stillImageTime.copy() as! AVMetadataItem],
            timeRange: CMTimeRange(start: time, duration: duration)
        )

        guard adaptor.append(group) else {
            throw LivePhotoConverterError.appendFailed
        }
    }

    private func waitUntilReady(_ input: AVAssetWriterInput) {
        while !input.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    private func makePixelBuffer(from image: CGImage, size: CGSize, pool: CVPixelBufferPool) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)

        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw LivePhotoConverterError.pixelBufferCreationFailed
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else {
            throw LivePhotoConverterError.pixelBufferCreationFailed
        }

        context.clear(CGRect(origin: .zero, size: size))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))

        return pixelBuffer
    }

    private func videoSize(for sourceSize: CGSize, cropMode: CropMode) -> CGSize {
        if let ratio = cropMode.aspectRatio {
            let base = max(sourceSize.width, sourceSize.height)
            let width: CGFloat
            let height: CGFloat

            if ratio >= 1 {
                width = base
                height = base / ratio
            } else {
                width = base * ratio
                height = base
            }

            return evenSize(CGSize(width: width, height: height))
        }

        return evenSize(sourceSize)
    }

    private func evenSize(_ size: CGSize) -> CGSize {
        let width = max(2, Int(size.width.rounded()))
        let height = max(2, Int(size.height.rounded()))
        let evenWidth = width.isMultiple(of: 2) ? width : width + 1
        let evenHeight = height.isMultiple(of: 2) ? height : height + 1
        return CGSize(width: evenWidth, height: evenHeight)
    }

    private func removeIfNeeded(at url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else {
            return
        }

        try fileManager.removeItem(at: url)
    }

    private func checkCancellation(_ cancellationToken: ConversionCancellationToken?) throws {
        if cancellationToken?.isCancelled == true {
            throw LivePhotoConverterError.cancelled
        }
    }
}

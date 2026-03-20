import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest

@testable import GifToLivePhoto

final class LivePhotoConverterTests: XCTestCase {
    func testGIFConversionProducesLivePhotoPair() throws {
        let workspace = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: workspace) }

        let gifURL = workspace.appendingPathComponent("sample.gif")
        try writeSampleGIF(to: gifURL)

        let result = try LivePhotoConverter().convert(
            sourceAt: gifURL,
            kind: .gif,
            outputDirectory: workspace,
            baseName: "gif-output"
        )

        try assertLivePhotoOutputs(result, expectedBaseName: "gif-output")
    }

    func testVideoConversionProducesLivePhotoPair() throws {
        let workspace = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: workspace) }

        let videoURL = workspace.appendingPathComponent("sample.mov")
        try writeSampleVideo(to: videoURL)

        let result = try LivePhotoConverter().convert(
            sourceAt: videoURL,
            kind: .video,
            outputDirectory: workspace,
            baseName: "video-output"
        )

        try assertLivePhotoOutputs(result, expectedBaseName: "video-output")
    }

    func testVideoConversionTrimsToSelectedClipRange() throws {
        let workspace = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: workspace) }

        let videoURL = workspace.appendingPathComponent("trimmed.mov")
        try writeSampleVideo(to: videoURL)

        var settings = LivePhotoConversionSettings.default
        settings.videoClip = VideoClipSettings(startTime: 0.2, endTime: 0.4)

        let result = try LivePhotoConverter().convert(
            sourceAt: videoURL,
            kind: .video,
            outputDirectory: workspace,
            baseName: "trimmed-output",
            settings: settings
        )

        try assertLivePhotoOutputs(result, expectedBaseName: "trimmed-output")

        let asset = AVURLAsset(url: result.pairedVideoURL)
        XCTAssertGreaterThan(asset.duration.seconds, 0.1)
        XCTAssertLessThan(asset.duration.seconds, 0.35)
    }

    func testVideoConversionRespectsSquareCropDimensions() throws {
        let workspace = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: workspace) }

        let videoURL = workspace.appendingPathComponent("square.mov")
        try writeSampleVideo(to: videoURL)

        var settings = LivePhotoConversionSettings.default
        settings.cropMode = .square

        let result = try LivePhotoConverter().convert(
            sourceAt: videoURL,
            kind: .video,
            outputDirectory: workspace,
            baseName: "square-output",
            settings: settings
        )

        try assertLivePhotoOutputs(result, expectedBaseName: "square-output")

        let stillImageSize = try stillImageSize(at: result.stillImageURL)
        XCTAssertEqual(Int(stillImageSize.width), Int(stillImageSize.height))

        let videoSize = try pairedVideoSize(at: result.pairedVideoURL)
        XCTAssertEqual(Int(videoSize.width), Int(videoSize.height))
    }

    private func assertLivePhotoOutputs(_ result: LivePhotoConversionResult, expectedBaseName: String) throws {
        XCTAssertEqual(result.stillImageURL.lastPathComponent, "\(expectedBaseName).jpg")
        XCTAssertEqual(result.pairedVideoURL.lastPathComponent, "\(expectedBaseName).mov")
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.stillImageURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.pairedVideoURL.path))

        let jpgAttributes = try FileManager.default.attributesOfItem(atPath: result.stillImageURL.path)
        let movAttributes = try FileManager.default.attributesOfItem(atPath: result.pairedVideoURL.path)
        XCTAssertGreaterThan((jpgAttributes[.size] as? NSNumber)?.intValue ?? 0, 0)
        XCTAssertGreaterThan((movAttributes[.size] as? NSNumber)?.intValue ?? 0, 0)

        try assertStillImageMetadata(at: result.stillImageURL, assetIdentifier: result.assetIdentifier)
        try assertPairedVideoMetadata(at: result.pairedVideoURL, assetIdentifier: result.assetIdentifier)
    }

    private func assertStillImageMetadata(at url: URL, assetIdentifier: String) throws {
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            XCTFail("Expected JPEG output to be readable")
            return
        }

        let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]
        let maker = properties?[kCGImagePropertyMakerAppleDictionary] as? [String: Any]
        XCTAssertEqual(maker?["17"] as? String, assetIdentifier)
    }

    private func assertPairedVideoMetadata(at url: URL, assetIdentifier: String) throws {
        let asset = AVURLAsset(url: url)
        let identifierItems = AVMetadataItem.metadataItems(
            from: asset.metadata,
            filteredByIdentifier: .quickTimeMetadataContentIdentifier
        )

        XCTAssertEqual(identifierItems.first?.stringValue, assetIdentifier)
        XCTAssertFalse(asset.tracks(withMediaType: .metadata).isEmpty)
        XCTAssertFalse(asset.tracks(withMediaType: .video).isEmpty)
        XCTAssertGreaterThan(asset.duration.seconds, 0)
    }

    private func stillImageSize(at url: URL) throws -> CGSize {
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw NSError(domain: "LivePhotoConverterTests", code: 5)
        }

        let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]
        let width = properties?[kCGImagePropertyPixelWidth] as? CGFloat ?? 0
        let height = properties?[kCGImagePropertyPixelHeight] as? CGFloat ?? 0
        return CGSize(width: width, height: height)
    }

    private func pairedVideoSize(at url: URL) throws -> CGSize {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first else {
            throw NSError(domain: "LivePhotoConverterTests", code: 6)
        }

        let transformed = track.naturalSize.applying(track.preferredTransform)
        return CGSize(width: abs(transformed.width), height: abs(transformed.height))
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func writeSampleGIF(to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 3, nil) else {
            XCTFail("Expected GIF destination to be created")
            return
        }

        let fileProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 0
            ]
        ]
        CGImageDestinationSetProperties(destination, fileProperties as CFDictionary)

        let colors: [CGColor] = [
            CGColor(red: 0.91, green: 0.24, blue: 0.32, alpha: 1),
            CGColor(red: 0.18, green: 0.62, blue: 0.95, alpha: 1),
            CGColor(red: 0.20, green: 0.72, blue: 0.39, alpha: 1)
        ]

        for color in colors {
            let image = try makeSolidImage(color: color, size: CGSize(width: 48, height: 48))
            let frameProperties: [CFString: Any] = [
                kCGImagePropertyGIFDictionary: [
                    kCGImagePropertyGIFDelayTime: 0.12
                ]
            ]
            CGImageDestinationAddImage(destination, image, frameProperties as CFDictionary)
        }

        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func writeSampleVideo(to url: URL) throws {
        let size = CGSize(width: 64, height: 48)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: size.width,
                AVVideoHeightKey: size.height
            ]
        )
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: size.width,
                kCVPixelBufferHeightKey as String: size.height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ]
        )

        XCTAssertTrue(writer.canAdd(input))
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        let colors: [CGColor] = [
            CGColor(red: 0.98, green: 0.78, blue: 0.16, alpha: 1),
            CGColor(red: 0.58, green: 0.32, blue: 0.96, alpha: 1),
            CGColor(red: 0.16, green: 0.82, blue: 0.84, alpha: 1)
        ]

        for (index, color) in colors.enumerated() {
            while !input.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.01)
            }

            guard let pool = adaptor.pixelBufferPool else {
                XCTFail("Expected pixel buffer pool to exist")
                return
            }

            let image = try makeSolidImage(color: color, size: size)
            let buffer = try makePixelBuffer(from: image, size: size, pool: pool)
            let frameTime = CMTime(seconds: Double(index) * 0.2, preferredTimescale: 600)
            XCTAssertTrue(adaptor.append(buffer, withPresentationTime: frameTime))
        }

        input.markAsFinished()
        let expectation = expectation(description: "finish video")
        writer.finishWriting {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)

        if let error = writer.error {
            throw error
        }
    }

    private func makeSolidImage(color: CGColor, size: CGSize) throws -> CGImage {
        guard let context = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "LivePhotoConverterTests", code: 1)
        }

        context.setFillColor(color)
        context.fill(CGRect(origin: .zero, size: size))

        guard let image = context.makeImage() else {
            throw NSError(domain: "LivePhotoConverterTests", code: 2)
        }

        return image
    }

    private func makePixelBuffer(from image: CGImage, size: CGSize, pool: CVPixelBufferPool) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)

        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw NSError(domain: "LivePhotoConverterTests", code: 3)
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
            throw NSError(domain: "LivePhotoConverterTests", code: 4)
        }

        context.draw(image, in: CGRect(origin: .zero, size: size))
        return pixelBuffer
    }
}

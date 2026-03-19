import CoreGraphics
import Foundation
import ImageIO

struct DecodedGIFFrame {
    let cgImage: CGImage
    let duration: Double
}

struct DecodedGIF {
    let frames: [DecodedGIFFrame]
    let size: CGSize
    let totalDuration: Double
}

enum GIFDecoderError: LocalizedError {
    case unreadableSource
    case emptyGIF
    case invalidFrame(index: Int)

    var errorDescription: String? {
        switch self {
        case .unreadableSource:
            return "The GIF file could not be read."
        case .emptyGIF:
            return "The GIF does not contain any frames."
        case let .invalidFrame(index):
            return "Frame \(index + 1) could not be decoded from the GIF."
        }
    }
}

enum GIFDecoder {
    static func decode(url: URL) throws -> DecodedGIF {
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw GIFDecoderError.unreadableSource
        }

        let frameCount = CGImageSourceGetCount(imageSource)
        guard frameCount > 0 else {
            throw GIFDecoderError.emptyGIF
        }

        let firstFrameProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]
        let width = firstFrameProperties?[kCGImagePropertyPixelWidth] as? CGFloat ?? 0
        let height = firstFrameProperties?[kCGImagePropertyPixelHeight] as? CGFloat ?? 0
        let canvasSize = CGSize(width: width, height: height)

        var frames: [DecodedGIFFrame] = []
        frames.reserveCapacity(frameCount)

        for index in 0 ..< frameCount {
            guard let cgImage = CGImageSourceCreateImageAtIndex(imageSource, index, nil) else {
                throw GIFDecoderError.invalidFrame(index: index)
            }

            let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil) as? [CFString: Any]
            let duration = frameDuration(from: properties)
            frames.append(DecodedGIFFrame(cgImage: cgImage, duration: duration))
        }

        let totalDuration = frames.reduce(0) { $0 + $1.duration }
        return DecodedGIF(frames: frames, size: canvasSize, totalDuration: totalDuration)
    }

    private static func frameDuration(from properties: [CFString: Any]?) -> Double {
        guard
            let gifProperties = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        else {
            return 0.1
        }

        let unclamped = gifProperties[kCGImagePropertyGIFUnclampedDelayTime] as? Double
        let clamped = gifProperties[kCGImagePropertyGIFDelayTime] as? Double
        let rawDuration = unclamped ?? clamped ?? 0.1
        return rawDuration < 0.04 ? 0.1 : rawDuration
    }
}

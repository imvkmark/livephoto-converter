import AppKit
import Foundation

enum SourceMediaKind: String {
    case gif
    case video

    var title: String {
        switch self {
        case .gif:
            return "GIF"
        case .video:
            return "Video"
        }
    }

    var pickerDescription: String {
        switch self {
        case .gif:
            return "animated GIF"
        case .video:
            return "video"
        }
    }
}

enum AppScreen: String {
    case home
    case videoCrop
    case preview
    case converting
    case completed
}

enum LoopMode: String, CaseIterable, Identifiable {
    case noLoop
    case repeatPlayback
    case bounce

    var id: String { rawValue }

    var title: String {
        switch self {
        case .noLoop:
            return "No Loop"
        case .repeatPlayback:
            return "Loop"
        case .bounce:
            return "Bounce"
        }
    }
}

enum CropMode: String, CaseIterable, Identifiable {
    case original
    case square
    case vertical
    case landscape
    case standard
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original:
            return "Original"
        case .square:
            return "1:1"
        case .vertical:
            return "9:16"
        case .landscape:
            return "16:9"
        case .standard:
            return "4:3"
        case .custom:
            return "3:2"
        }
    }

    var aspectRatio: CGFloat? {
        switch self {
        case .original:
            return nil
        case .square:
            return 1
        case .vertical:
            return 9.0 / 16.0
        case .landscape:
            return 16.0 / 9.0
        case .standard:
            return 4.0 / 3.0
        case .custom:
            return 3.0 / 2.0
        }
    }
}

struct LivePhotoConversionSettings {
    var durationMultiplier: Double = 1.0
    var frameRate: Int = 24
    var quality: Double = 0.85
    var loopMode: LoopMode = .repeatPlayback
    var cropMode: CropMode = .original
    var sharpen = false
    var enhanceColor = true
    var videoClip = VideoClipSettings()
}

struct VideoClipSettings: Equatable {
    var startTime: Double = 0
    var endTime: Double? = nil

    func clamped(to sourceDuration: Double, minimumDuration: Double = 0.1) -> VideoClipSettings {
        let boundedDuration = max(0, sourceDuration)
        let safeMinimum = min(max(minimumDuration, 0), boundedDuration)
        let clampedStart = min(max(startTime, 0), max(boundedDuration - safeMinimum, 0))
        let resolvedEnd = min(max(endTime ?? boundedDuration, clampedStart + safeMinimum), boundedDuration)

        return VideoClipSettings(startTime: clampedStart, endTime: resolvedEnd)
    }

    func resolvedEndTime(for sourceDuration: Double) -> Double {
        clamped(to: sourceDuration).endTime ?? max(0, sourceDuration)
    }

    func resolvedDuration(for sourceDuration: Double) -> Double {
        let clamped = clamped(to: sourceDuration)
        return max(0, (clamped.endTime ?? sourceDuration) - clamped.startTime)
    }
}

struct SourcePreviewMetadata {
    let kind: SourceMediaKind
    let frameCount: Int
    let totalDuration: Double
    let size: CGSize
    let fileSize: Int64

    var sizeText: String {
        "\(Int(size.width)) × \(Int(size.height))"
    }

    var detailLabel: String {
        switch kind {
        case .gif:
            return "Frames"
        case .video:
            return "Source"
        }
    }

    var detailValue: String {
        switch kind {
        case .gif:
            return "\(frameCount)"
        case .video:
            return kind.title
        }
    }
}

struct ConversionProgressState {
    var overallFraction: Double = 0
    var currentFileFraction: Double = 0
    var title = "Converting file"
    var subtitle = "Preparing source media..."
    var currentFileName = ""
    var estimatedRemaining = "Estimating..."
}

struct ConversionSummary {
    let result: LivePhotoConversionResult
    let elapsedTime: TimeInterval
    let totalFileSize: Int64
    let outputDirectory: URL

    var totalFileSizeText: String {
        ByteCountFormatter.string(fromByteCount: totalFileSize, countStyle: .file)
    }

    var elapsedText: String {
        if elapsedTime < 1 {
            return "<1s"
        }

        return "\(Int(elapsedTime.rounded()))s"
    }
}

extension LivePhotoConversionSettings {
    static let `default` = LivePhotoConversionSettings()
}

extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

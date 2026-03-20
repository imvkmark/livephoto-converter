import AppKit
import AVFoundation
import Foundation
import Photos
import UniformTypeIdentifiers

@MainActor
final class AppViewModel: ObservableObject {
    @Published var currentScreen: AppScreen = .home
    @Published var sourceURL: URL?
    @Published var sourceKind: SourceMediaKind?
    @Published var outputDirectoryURL: URL?
    @Published var outputName = ""
    @Published var statusMessage = "Select a GIF or video to start building a Live Photo."
    @Published var isConverting = false
    @Published var result: LivePhotoConversionResult?
    @Published var previewMetadata: SourcePreviewMetadata?
    @Published var conversionSettings = LivePhotoConversionSettings.default
    @Published var progressState = ConversionProgressState()
    @Published var conversionSummary: ConversionSummary?
    @Published var sourcePreviewImage: NSImage?
    @Published var outputPreviewImage: NSImage?
    @Published var videoTrimStartTime: Double = 0
    @Published var videoTrimEndTime: Double = 0

    private let converter = LivePhotoConverter()
    private var cancellationToken: ConversionCancellationToken?

    init() {
        outputDirectoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        restoreDefaultSettings()
    }

    var canContinue: Bool {
        sourceURL != nil && previewMetadata != nil && sourceKind != nil
    }

    var currentFileDisplayName: String {
        sourceURL?.lastPathComponent ?? "No media selected"
    }

    var isVideoSource: Bool {
        sourceKind == .video
    }

    var videoSourceDuration: Double {
        previewMetadata?.totalDuration ?? 0
    }

    var selectedVideoClipDuration: Double {
        max(0, videoTrimEndTime - videoTrimStartTime)
    }

    func chooseSourceMedia() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.gif, .movie, .mpeg4Movie, .quickTimeMovie, .video]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return
        }

        Task {
            await loadSource(from: selectedURL)
        }
    }

    func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = outputDirectoryURL

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return
        }

        outputDirectoryURL = selectedURL
        statusMessage = "Output folder updated."
    }

    func goToPreview() {
        guard canContinue else {
            statusMessage = "Choose a GIF or video first."
            return
        }

        syncVideoClipSettings()
        if isVideoSource {
            currentScreen = .videoCrop
            return
        }

        currentScreen = .preview
    }

    func goToVideoCrop() {
        guard isVideoSource else {
            goToPreview()
            return
        }

        currentScreen = .videoCrop
    }

    func applyVideoCropAndContinue() {
        syncVideoClipSettings()
        currentScreen = .preview
        statusMessage = "Video clip settings updated."
    }

    func goHome() {
        currentScreen = .home
        if !isConverting {
            statusMessage = "Select a GIF or video to start building a Live Photo."
        }
    }

    func saveDefaultSettings() {
        let defaults = UserDefaults.standard
        defaults.set(conversionSettings.durationMultiplier, forKey: "settings.durationMultiplier")
        defaults.set(conversionSettings.frameRate, forKey: "settings.frameRate")
        defaults.set(conversionSettings.quality, forKey: "settings.quality")
        defaults.set(conversionSettings.loopMode.rawValue, forKey: "settings.loopMode")
        defaults.set(conversionSettings.cropMode.rawValue, forKey: "settings.cropMode")
        defaults.set(conversionSettings.sharpen, forKey: "settings.sharpen")
        defaults.set(conversionSettings.enhanceColor, forKey: "settings.enhanceColor")
        statusMessage = "Saved the current tuning controls as your default preset."
    }

    func startConversion() async {
        guard let sourceURL, let sourceKind else {
            statusMessage = "Select a GIF or video first."
            return
        }

        guard let outputDirectoryURL else {
            statusMessage = "Choose an output folder first."
            return
        }

        let trimmedName = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            statusMessage = "Enter an export name."
            return
        }

        syncVideoClipSettings()

        isConverting = true
        result = nil
        conversionSummary = nil
        outputPreviewImage = nil
        currentScreen = .converting
        progressState = ConversionProgressState(
            overallFraction: 0.02,
            currentFileFraction: 0.02,
            title: "Converting file",
            subtitle: "Preparing \(sourceURL.lastPathComponent)...",
            currentFileName: sourceURL.lastPathComponent,
            estimatedRemaining: "Estimating..."
        )
        statusMessage = "Building Live Photo resources..."

        let startDate = Date()
        let token = ConversionCancellationToken()
        cancellationToken = token

        do {
            let conversionResult = try await runConversion(
                sourceURL: sourceURL,
                sourceKind: sourceKind,
                outputDirectoryURL: outputDirectoryURL,
                outputName: Self.sanitizedFileName(from: trimmedName),
                settings: conversionSettings,
                token: token
            )

            let elapsed = Date().timeIntervalSince(startDate)
            let totalSize = Self.totalSize(of: [conversionResult.stillImageURL, conversionResult.pairedVideoURL])
            result = conversionResult
            conversionSummary = ConversionSummary(
                result: conversionResult,
                elapsedTime: elapsed,
                totalFileSize: totalSize,
                outputDirectory: outputDirectoryURL
            )
            outputPreviewImage = NSImage(contentsOf: conversionResult.stillImageURL)
            progressState.overallFraction = 1
            progressState.currentFileFraction = 1
            progressState.subtitle = "Finished \(sourceURL.lastPathComponent)."
            progressState.estimatedRemaining = "0s remaining"
            currentScreen = .completed
            statusMessage = "Done. Your Live Photo pair is ready."
        } catch {
            currentScreen = .preview
            statusMessage = error.localizedDescription
        }

        cancellationToken = nil
        isConverting = false
    }

    func cancelConversion() {
        cancellationToken?.cancel()
        statusMessage = "Cancelling conversion..."
    }

    func revealResult(_ url: URL?) {
        guard let url else {
            return
        }

        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openOutputFolder() {
        guard let directory = conversionSummary?.outputDirectory ?? outputDirectoryURL else {
            return
        }

        NSWorkspace.shared.open(directory)
    }

    func importToPhotos() {
        guard let result else {
            return
        }

        PHPhotoLibrary.requestAuthorization { [weak self] status in
            guard let self else { return }
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    self.statusMessage = "Photos access was not granted."
                }
                return
            }

            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                request.addResource(with: .photo, fileURL: result.stillImageURL, options: options)
                request.addResource(with: .pairedVideo, fileURL: result.pairedVideoURL, options: options)
            } completionHandler: { success, error in
                Task { @MainActor in
                    self.statusMessage = success ? "Imported into Photos." : (error?.localizedDescription ?? "Photos import failed.")
                }
            }
        }
    }

    func sendViaAirDrop() {
        guard let result else {
            return
        }

        guard let service = NSSharingService(named: .sendViaAirDrop) else {
            statusMessage = "AirDrop is unavailable on this Mac."
            return
        }

        service.perform(withItems: [result.stillImageURL, result.pairedVideoURL])
        statusMessage = "Opening AirDrop share sheet..."
    }

    func setWallpaper() {
        guard let stillImageURL = result?.stillImageURL else {
            return
        }

        do {
            try NSScreen.screens.forEach { screen in
                try NSWorkspace.shared.setDesktopImageURL(stillImageURL, for: screen, options: [:])
            }
            statusMessage = "The still frame is now your desktop wallpaper."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func convertMore() {
        result = nil
        conversionSummary = nil
        outputPreviewImage = nil
        sourcePreviewImage = nil
        previewMetadata = nil
        sourceURL = nil
        sourceKind = nil
        outputName = ""
        resetVideoClipState()
        currentScreen = .home
        statusMessage = "Select another GIF or video to start a new conversion."
    }

    func selectLastThreeSeconds() {
        let duration = videoSourceDuration
        guard duration > 0 else {
            return
        }

        let clipLength = min(3, duration)
        videoTrimStartTime = max(0, duration - clipLength)
        videoTrimEndTime = duration
        syncVideoClipSettings()
    }

    func updateVideoTrimStart(_ value: Double) {
        let duration = videoSourceDuration
        guard duration > 0 else {
            videoTrimStartTime = 0
            return
        }

        let clampedStart = min(max(value, 0), max(videoTrimEndTime - minimumVideoClipDuration, 0))
        videoTrimStartTime = clampedStart
        syncVideoClipSettings()
    }

    func updateVideoTrimEnd(_ value: Double) {
        let duration = videoSourceDuration
        guard duration > 0 else {
            videoTrimEndTime = 0
            return
        }

        let clampedEnd = max(min(value, duration), min(duration, videoTrimStartTime + minimumVideoClipDuration))
        videoTrimEndTime = clampedEnd
        syncVideoClipSettings()
    }

    private func loadSource(from url: URL) async {
        do {
            let kind = try sourceKind(for: url)
            let payload = try await analyzeSource(url: url, kind: kind)
            sourceURL = url
            sourceKind = kind
            previewMetadata = payload.metadata
            sourcePreviewImage = payload.previewImage
            result = nil
            conversionSummary = nil
            outputPreviewImage = nil
            statusMessage = "\(kind.title) loaded. Tune the conversion before exporting."
            if outputName.isEmpty {
                outputName = url.deletingPathExtension().lastPathComponent
            }
            initializeVideoClipState(for: payload.metadata)
            currentScreen = kind == .video ? .videoCrop : .preview
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func analyzeSource(url: URL, kind: SourceMediaKind) async throws -> (previewImage: NSImage?, metadata: SourcePreviewMetadata) {
        switch kind {
        case .gif:
            return try await analyzeGIF(url: url)
        case .video:
            return try await analyzeVideo(url: url)
        }
    }

    private func analyzeGIF(url: URL) async throws -> (previewImage: NSImage?, metadata: SourcePreviewMetadata) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let decoded = try GIFDecoder.decode(url: url)
                    let fileAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
                    let fileSize = (fileAttributes[.size] as? NSNumber)?.int64Value ?? 0
                    let previewIndex = min(decoded.frames.count / 2, max(decoded.frames.count - 1, 0))
                    let previewImage = NSImage(cgImage: decoded.frames[previewIndex].cgImage, size: decoded.size)
                    let metadata = SourcePreviewMetadata(
                        kind: .gif,
                        frameCount: decoded.frames.count,
                        totalDuration: decoded.totalDuration,
                        size: decoded.size,
                        fileSize: fileSize
                    )
                    continuation.resume(returning: (previewImage, metadata))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func analyzeVideo(url: URL) async throws -> (previewImage: NSImage?, metadata: SourcePreviewMetadata) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let asset = AVURLAsset(url: url)
                    guard let track = asset.tracks(withMediaType: .video).first else {
                        throw LivePhotoConverterError.videoTrackUnavailable
                    }

                    let fileAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
                    let fileSize = (fileAttributes[.size] as? NSNumber)?.int64Value ?? 0
                    let duration = asset.duration.seconds.isFinite ? asset.duration.seconds : 0
                    let size = Self.absoluteVideoSize(for: track)
                    let midpoint = max(duration / 2, 0)

                    let generator = AVAssetImageGenerator(asset: asset)
                    generator.appliesPreferredTrackTransform = true
                    let cgImage = try generator.copyCGImage(at: CMTime(seconds: midpoint, preferredTimescale: 600), actualTime: nil)
                    let previewImage = NSImage(cgImage: cgImage, size: size)
                    let metadata = SourcePreviewMetadata(
                        kind: .video,
                        frameCount: 0,
                        totalDuration: duration,
                        size: size,
                        fileSize: fileSize
                    )
                    continuation.resume(returning: (previewImage, metadata))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func runConversion(
        sourceURL: URL,
        sourceKind: SourceMediaKind,
        outputDirectoryURL: URL,
        outputName: String,
        settings: LivePhotoConversionSettings,
        token: ConversionCancellationToken
    ) async throws -> LivePhotoConversionResult {
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let converter = LivePhotoConverter()
                    let value = try converter.convert(
                        sourceAt: sourceURL,
                        kind: sourceKind,
                        outputDirectory: outputDirectoryURL,
                        baseName: outputName,
                        settings: settings,
                        cancellationToken: token,
                        progress: { progress in
                            DispatchQueue.main.async {
                                self.progressState.overallFraction = progress.fraction
                                self.progressState.currentFileFraction = progress.currentFileFraction
                                self.progressState.title = "Converting file"
                                self.progressState.subtitle = progress.stage
                                self.progressState.currentFileName = sourceURL.lastPathComponent
                                self.progressState.estimatedRemaining = self.remainingTimeText(for: progress.fraction)
                            }
                        }
                    )
                    continuation.resume(returning: value)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func remainingTimeText(for fraction: Double) -> String {
        guard fraction > 0.02 else {
            return "Estimating..."
        }

        let remaining = Int(((1 - fraction) * 18).rounded(.up))
        return remaining > 0 ? "\(remaining)s remaining" : "Almost done"
    }

    private func restoreDefaultSettings() {
        let defaults = UserDefaults.standard
        conversionSettings.durationMultiplier = defaults.object(forKey: "settings.durationMultiplier") as? Double ?? 1.0
        conversionSettings.frameRate = defaults.object(forKey: "settings.frameRate") as? Int ?? 24
        conversionSettings.quality = defaults.object(forKey: "settings.quality") as? Double ?? 0.85
        conversionSettings.loopMode = LoopMode(rawValue: defaults.string(forKey: "settings.loopMode") ?? "repeatPlayback") ?? .repeatPlayback
        conversionSettings.cropMode = CropMode(rawValue: defaults.string(forKey: "settings.cropMode") ?? "original") ?? .original
        conversionSettings.sharpen = defaults.object(forKey: "settings.sharpen") as? Bool ?? false
        conversionSettings.enhanceColor = defaults.object(forKey: "settings.enhanceColor") as? Bool ?? true
    }

    private func initializeVideoClipState(for metadata: SourcePreviewMetadata) {
        guard metadata.kind == .video else {
            resetVideoClipState()
            return
        }

        let clampedClip = conversionSettings.videoClip.clamped(to: metadata.totalDuration, minimumDuration: minimumVideoClipDuration)
        videoTrimStartTime = clampedClip.startTime
        videoTrimEndTime = clampedClip.endTime ?? metadata.totalDuration
        conversionSettings.videoClip = clampedClip
    }

    private func resetVideoClipState() {
        videoTrimStartTime = 0
        videoTrimEndTime = 0
        conversionSettings.videoClip = VideoClipSettings()
    }

    private func syncVideoClipSettings() {
        guard isVideoSource else {
            conversionSettings.videoClip = VideoClipSettings()
            return
        }

        let clip = VideoClipSettings(startTime: videoTrimStartTime, endTime: videoTrimEndTime)
            .clamped(to: videoSourceDuration, minimumDuration: minimumVideoClipDuration)
        videoTrimStartTime = clip.startTime
        videoTrimEndTime = clip.endTime ?? videoSourceDuration
        conversionSettings.videoClip = clip
    }

    private static func totalSize(of urls: [URL]) -> Int64 {
        urls.reduce(0) { partialResult, url in
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            return partialResult + size
        }
    }

    private static func sanitizedFileName(from value: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let components = value.components(separatedBy: invalidCharacters)
        let collapsed = components.joined(separator: "-")
        return collapsed.isEmpty ? "LivePhoto" : collapsed
    }

    private func sourceKind(for url: URL) throws -> SourceMediaKind {
        guard let type = UTType(filenameExtension: url.pathExtension) else {
            throw LivePhotoConverterError.unsupportedInput
        }

        if type.conforms(to: .gif) {
            return .gif
        }

        if type.conforms(to: .movie) || type.conforms(to: .video) || type.conforms(to: .mpeg4Movie) || type.conforms(to: .quickTimeMovie) {
            return .video
        }

        throw LivePhotoConverterError.unsupportedInput
    }

    nonisolated private static func absoluteVideoSize(for track: AVAssetTrack) -> CGSize {
        let transformed = track.naturalSize.applying(track.preferredTransform)
        return CGSize(width: abs(transformed.width), height: abs(transformed.height))
    }

    private let minimumVideoClipDuration: Double = 0.1
}

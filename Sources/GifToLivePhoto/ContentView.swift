import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        ZStack {
            AppPalette.backgroundGradient
                .ignoresSafeArea()

            switch viewModel.currentScreen {
            case .home:
                homeScreen
            case .videoCrop:
                videoCropScreen
            case .preview:
                previewScreen
            case .converting:
                progressScreen
            case .completed:
                completedScreen
            }
        }
    }

    private var homeScreen: some View {
        AppWindowCard(title: "Media to Live Photo") {
            HStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Turn short GIFs and videos into polished Live Photos.")
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(AppPalette.ink)

                        Text("Pick a GIF or video, tune the output, and export a paired still image plus MOV resource that Photos can recognize as a Live Photo.")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(AppPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 12) {
                        FeaturePill(icon: "sparkles", title: "Metadata-paired export")
                        FeaturePill(icon: "slider.horizontal.3", title: "Creative tuning")
                        FeaturePill(icon: "square.and.arrow.down", title: "Mac-native workflow")
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(Color.white.opacity(0.14))

                        VStack(alignment: .leading, spacing: 16) {
                            Text("Quick flow")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.95))

                            FlowStep(index: 1, title: "Choose Media", detail: "Load one animated GIF or short video from your Mac.")
                            FlowStep(index: 2, title: "Preview and tune", detail: "Adjust duration, frame rate, crop, and enhancements.")
                            FlowStep(index: 3, title: "Export Live Photo", detail: "Create a paired JPG + MOV set ready for Photos.")
                        }
                        .padding(24)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 18) {
                    actionPanel(
                        title: "Source Media",
                        subtitle: "Choose the GIF or video to convert.",
                        body: viewModel.sourceURL?.path ?? "No file selected yet.",
                        buttonTitle: "Choose Media",
                        buttonAction: viewModel.chooseSourceMedia
                    )

                    actionPanel(
                        title: "Output Folder",
                        subtitle: "Pick where the Live Photo resources should land.",
                        body: viewModel.outputDirectoryURL?.path ?? "Using Downloads by default.",
                        buttonTitle: "Choose Folder",
                        buttonAction: viewModel.chooseOutputDirectory
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Export Name")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AppPalette.ink)

                        TextField("Live Photo name", text: $viewModel.outputName)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppPalette.stroke, lineWidth: 1)
                            )
                    }
                    .padding(20)
                    .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    HStack(spacing: 12) {
                        SmallStatCard(title: viewModel.previewMetadata?.detailLabel ?? "Source", value: viewModel.previewMetadata?.detailValue ?? "-")
                        SmallStatCard(title: "Duration", value: durationText(viewModel.previewMetadata?.totalDuration ?? 0))
                        SmallStatCard(title: "Size", value: byteCountText(viewModel.previewMetadata?.fileSize ?? 0))
                    }

                    if !viewModel.statusMessage.isEmpty {
                        statusBanner(text: viewModel.statusMessage, tone: .info)
                    }

                    Button(action: viewModel.goToPreview) {
                        HStack(spacing: 10) {
                            Text("Continue to Preview")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                            Image(systemName: "arrow.right")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    }
                    .buttonStyle(GradientActionButtonStyle())
                    .disabled(!viewModel.canContinue)
                }
                .frame(width: 390)
            }
            .padding(32)
        }
        .frame(width: 1120, height: 760)
    }

    private var videoCropScreen: some View {
        AppWindowCard(title: "Crop and Trim Video") {
            HStack(spacing: 0) {
                HStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Circle()
                                .fill(AppPalette.primary)
                                .frame(width: 8, height: 8)
                            Text("Crop Area")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(AppPalette.ink)
                            Spacer()
                            Text(viewModel.previewMetadata?.sizeText ?? "-")
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(AppPalette.muted)
                        }

                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.black)

                            if let image = viewModel.sourcePreviewImage {
                                Image(nsImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5]))
                                            .foregroundStyle(.white.opacity(0.8))
                                            .padding(40)
                                    )
                            } else {
                                placeholderPreview(height: 480)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(red: 0.95, green: 0.96, blue: 0.97), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(AppPalette.stroke, lineWidth: 1)
                        )
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 12) {
                            settingTitle("Aspect Ratio")
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                ForEach(CropMode.allCases) { mode in
                                    selectablePill(title: mode.title, isSelected: viewModel.conversionSettings.cropMode == mode) {
                                        viewModel.conversionSettings.cropMode = mode
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            settingTitle("Trim Range")
                            VStack(spacing: 16) {
                                sliderCard(
                                    title: "Start Time",
                                    valueText: durationText(viewModel.videoTrimStartTime),
                                    value: Binding(
                                        get: { viewModel.videoTrimStartTime },
                                        set: { viewModel.updateVideoTrimStart($0) }
                                    ),
                                    range: 0 ... max(viewModel.videoSourceDuration, 0.1)
                                )

                                sliderCard(
                                    title: "End Time",
                                    valueText: durationText(viewModel.videoTrimEndTime),
                                    value: Binding(
                                        get: { viewModel.videoTrimEndTime },
                                        set: { viewModel.updateVideoTrimEnd($0) }
                                    ),
                                    range: 0 ... max(viewModel.videoSourceDuration, 0.1)
                                )

                                HStack {
                                    VStack(alignment: .leading) {
                                        Text("Start")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(AppPalette.muted)
                                        Text(durationText(viewModel.videoTrimStartTime))
                                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    }
                                    Spacer()
                                    Button("Use Last 3 Seconds", action: viewModel.selectLastThreeSeconds)
                                        .buttonStyle(.plain)
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(AppPalette.primary)
                                    VStack(alignment: .trailing) {
                                        Text("End")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(AppPalette.muted)
                                        Text(durationText(viewModel.videoTrimEndTime))
                                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    }
                                }

                                infoCard(
                                    title: "Selected Clip",
                                    detail: "\(durationText(viewModel.selectedVideoClipDuration)) selected from a \(durationText(viewModel.videoSourceDuration)) source clip."
                                )
                            }
                            .padding(16)
                            .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        Spacer()

                        VStack(spacing: 12) {
                            Button(action: viewModel.applyVideoCropAndContinue) {
                                Text("Apply and Preview")
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                            }
                            .buttonStyle(GradientActionButtonStyle())

                            secondaryButton("Cancel", action: viewModel.goHome)
                        }
                    }
                    .frame(width: 320)
                }
                .padding(32)
            }
        }
        .frame(width: 1120, height: 760)
    }



    private var previewScreen: some View {
        AppWindowCard(title: previewTitle) {
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 32) {
                        HStack(alignment: .top, spacing: 32) {
                            previewColumn(
                                title: "Original Media Preview",
                                accent: AppPalette.grayAccent,
                                image: viewModel.sourcePreviewImage,
                                info: [
                                    "Duration: \(durationText(viewModel.previewMetadata?.totalDuration ?? 0))",
                                    "Resolution: \(viewModel.previewMetadata?.sizeText ?? "-")",
                                    sourceDetailText
                                ],
                                buttonTitle: "Source"
                            )

                            previewColumn(
                                title: "Live Photo Preview",
                                accent: AppPalette.primary,
                                image: viewModel.outputPreviewImage ?? viewModel.sourcePreviewImage,
                                info: [
                                    "Duration: \(durationText(predictedDuration))",
                                    "Resolution: \(predictedResolutionText)",
                                    "Est. size: \(estimatedOutputText)"
                                ],
                                buttonTitle: "LIVE",
                                isLivePreview: true
                            )
                        }

                        settingsPanel
                    }
                    .padding(32)
                }

                Divider()

                HStack(alignment: .center) {
                    HStack(spacing: 12) {
                        miniNavButton(systemName: "chevron.left") {}
                            .opacity(0.5)
                        Text("File 1 / 1")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AppPalette.ink)
                        miniNavButton(systemName: "chevron.right") {}
                            .opacity(0.5)
                    }

                    Spacer()

                    HStack(spacing: 12) {
                        secondaryButton("Cancel", action: viewModel.goHome)
                        if !isGIFSource {
                            secondaryButton("Crop and Trim", action: viewModel.goToVideoCrop)
                        }
                        secondaryButton("Save as Default", action: viewModel.saveDefaultSettings)
                        Button(action: {
                            Task {
                                await viewModel.startConversion()
                            }
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "square.and.arrow.down")
                                Text("Export This File")
                            }
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .padding(.horizontal, 28)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(GradientActionButtonStyle())
                    }
                }
                .padding(24)
            }
        }
        .frame(width: 1200, height: 920)
    }


    private var progressScreen: some View {
        AppWindowCard(title: "Converting Files") {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    ZStack {
                        Circle()
                            .fill(AppPalette.primaryGradient)
                            .frame(width: 96, height: 96)

                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                            .controlSize(.large)
                    }

                    spacer(24)
                    headline("Converting File")
                    spacer(8)
                    caption(viewModel.progressState.subtitle)
                    spacer(32)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Overall Progress")
                            Spacer()
                            Text(percentText(viewModel.progressState.overallFraction))
                                .foregroundStyle(AppPalette.primary)
                        }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(AppPalette.ink)

                        progressBar(viewModel.progressState.overallFraction, gradient: AppPalette.primaryGradient)

                        Text(viewModel.progressState.estimatedRemaining)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AppPalette.muted)
                    }

                    spacer(32)

                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            iconBox(systemName: "photo.stack")

                            VStack(alignment: .leading, spacing: 6) {
                                Text(viewModel.progressState.currentFileName)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AppPalette.ink)
                                    .lineLimit(1)

                                HStack(spacing: 8) {
                                    progressBar(viewModel.progressState.currentFileFraction, gradient: LinearGradient(colors: [AppPalette.primary, AppPalette.blue], startPoint: .leading, endPoint: .trailing), height: 6)
                                    Text(percentText(viewModel.progressState.currentFileFraction))
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundStyle(AppPalette.muted)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    spacer(28)
                    statusBanner(text: "Keep the app open while exporting. The output folder will be ready as soon as encoding finishes.", tone: .cool)
                    spacer(28)

                    secondaryButton("Cancel Conversion", action: viewModel.cancelConversion)
                        .disabled(!viewModel.isConverting)
                }
                .padding(32)
            }
        }
        .frame(width: 800, height: 800)
    }

    private var completedScreen: some View {
        AppWindowCard(title: "Conversion Complete") {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ZStack {
                        Circle()
                            .fill(Color(red: 0.13, green: 0.78, blue: 0.38))
                            .frame(width: 96, height: 96)

                        Image(systemName: "checkmark")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    spacer(24)
                    headline("Conversion Complete!")
                    spacer(8)
                    caption("Your source media has been exported as a paired Live Photo resource set.")
                    spacer(32)

                    HStack(spacing: 16) {
                        summaryCard(value: "1", label: "Converted", tint: Color(red: 0.06, green: 0.73, blue: 0.51), background: Color(red: 0.94, green: 0.99, blue: 0.96))
                        summaryCard(value: viewModel.conversionSummary?.elapsedText ?? "-", label: "Elapsed", tint: AppPalette.blue, background: Color(red: 0.94, green: 0.97, blue: 1.0))
                        summaryCard(value: viewModel.conversionSummary?.totalFileSizeText ?? "-", label: "Total Size", tint: AppPalette.primary, background: Color(red: 0.98, green: 0.96, blue: 1.0))
                    }

                    spacer(32)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Files saved to")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(AppPalette.ink)
                            Spacer()
                            Button("Open Folder", action: viewModel.openOutputFolder)
                                .buttonStyle(.plain)
                                .foregroundStyle(AppPalette.primary)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                        }

                        Text(viewModel.conversionSummary?.outputDirectory.path ?? viewModel.outputDirectoryURL?.path ?? "-")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(AppPalette.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppPalette.stroke, lineWidth: 1)
                            )
                    }
                    .padding(16)
                    .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    spacer(32)

                    VStack(spacing: 12) {
                        actionOptionRow(icon: "photo.on.rectangle", title: "Import into Photos", detail: "Create a library asset from the generated JPG + MOV pair.", buttonTitle: "Import", buttonAction: viewModel.importToPhotos, accent: AppPalette.blue, buttonBackground: Color(red: 0.94, green: 0.97, blue: 1.0))
                        actionOptionRow(icon: "dot.radiowaves.left.and.right", title: "Send via AirDrop", detail: "Share the resources to another Apple device.", buttonTitle: "Send", buttonAction: viewModel.sendViaAirDrop, accent: AppPalette.blue, buttonBackground: Color(red: 0.94, green: 0.97, blue: 1.0))
                        actionOptionRow(icon: "desktopcomputer", title: "Set Still as Wallpaper", detail: "Use the exported still frame as your desktop image.", buttonTitle: "Set", buttonAction: viewModel.setWallpaper, accent: AppPalette.primary, buttonBackground: Color(red: 0.98, green: 0.96, blue: 1.0))
                    }

                    spacer(32)

                    HStack(spacing: 12) {
                        secondaryButton("Convert More", action: viewModel.convertMore)
                        Button("Done", action: viewModel.goHome)
                            .buttonStyle(GradientActionButtonStyle())
                    }

                    if let result = viewModel.result {
                        spacer(24)
                        VStack(alignment: .leading, spacing: 10) {
                            outputRow(title: "Still Image", url: result.stillImageURL)
                            outputRow(title: "Motion Video", url: result.pairedVideoURL)
                        }
                    }
                }
                .padding(32)
            }
        }
        .frame(width: 800, height: 920)
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Adjustment Controls")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AppPalette.ink)
                    Text("Fine-tune how your Live Photo is generated.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AppPalette.muted)
                }
                Spacer()
                
                if !isGIFSource {
                    Button(action: viewModel.goToVideoCrop) {
                        HStack(spacing: 8) {
                            Image(systemName: "crop.rotate")
                            Text("Edit Crop & Trim")
                        }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(AppPalette.primary.opacity(0.1), in: Capsule())
                        .foregroundStyle(AppPalette.primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 24) {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 20) {
                        settingSectionTitle("Timing & Motion")
                        
                        if isGIFSource {
                            sliderCard(title: "Duration Multiplier", valueText: durationText((viewModel.previewMetadata?.totalDuration ?? 0) * viewModel.conversionSettings.durationMultiplier), value: $viewModel.conversionSettings.durationMultiplier, range: 0.6 ... 2.4)

                            sliderCard(title: "Frame Rate", valueText: "\(viewModel.conversionSettings.frameRate) FPS", value: Binding(
                                get: { Double(viewModel.conversionSettings.frameRate) },
                                set: { viewModel.conversionSettings.frameRate = Int($0.rounded()) }
                            ), range: 12 ... 30)
                        } else {
                            infoCard(title: "Video Timing", detail: "Natural timing is preserved. Use 'Edit Crop & Trim' to adjust the clip range.")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: 20) {
                        settingSectionTitle("Visual Quality")
                        
                        sliderCard(title: "Export Quality", valueText: "\(Int(viewModel.conversionSettings.quality * 100))%", value: $viewModel.conversionSettings.quality, range: 0.4 ... 1.0)

                        VStack(alignment: .leading, spacing: 12) {
                            if isGIFSource {
                                settingTitle("Loop Mode")
                                HStack(spacing: 8) {
                                    ForEach(LoopMode.allCases) { mode in
                                        selectablePill(title: mode.title, isSelected: viewModel.conversionSettings.loopMode == mode) {
                                            viewModel.conversionSettings.loopMode = mode
                                        }
                                    }
                                }
                            } else {
                                infoCard(title: "Original Motion", detail: "Video inputs keep their original forward playback.")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: 20) {
                        settingSectionTitle("Enhancements")
                        
                        VStack(alignment: .leading, spacing: 10) {
                            toggleCard(title: "Smart Sharpen", isOn: $viewModel.conversionSettings.sharpen)
                            toggleCard(title: "Color Boost", isOn: $viewModel.conversionSettings.enhanceColor)
                        }
                        
                        VStack(alignment: .leading, spacing: 12) {
                            settingTitle("Quick Crop")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 60), spacing: 6)], spacing: 6) {
                                ForEach(CropMode.allCases) { mode in
                                    selectablePill(title: mode.title, isSelected: viewModel.conversionSettings.cropMode == mode) {
                                        viewModel.conversionSettings.cropMode = mode
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .padding(28)
        .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AppPalette.stroke, lineWidth: 1)
        )
    }

    private func settingSectionTitle(_ title: String) -> some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(AppPalette.primary)
                .frame(width: 3, height: 14)
            Text(title.uppercased())
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(AppPalette.muted)
                .kerning(1.2)
        }
    }


    private func previewColumn(title: String, accent: Color, image: NSImage?, info: [String], buttonTitle: String, isLivePreview: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accent)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AppPalette.ink)
            }

            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black)

                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 520, height: 400)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        placeholderPreview(height: 400)
                    }

                    if isLivePreview {
                        Text("LIVE")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.45), in: Capsule())
                            .padding(16)
                    }
                }
                .frame(width: 520, height: 400)

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(info, id: \.self) { item in
                            Text(item)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(AppPalette.muted)
                        }
                    }

                    Spacer()

                    Text(buttonTitle)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(isLivePreview ? AppPalette.primary : AppPalette.ink)
                        .padding(10)
                        .background((isLivePreview ? Color(red: 0.96, green: 0.92, blue: 1.0) : Color(red: 0.95, green: 0.96, blue: 0.97)), in: Circle())
                }
                .padding(16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .background(Color(red: 0.95, green: 0.96, blue: 0.97), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(AppPalette.stroke, lineWidth: 1)
            )
        }
        .frame(width: 520, alignment: .leading)
    }

    private func actionPanel(title: String, subtitle: String, body: String, buttonTitle: String, buttonAction: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AppPalette.ink)

            Text(subtitle)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppPalette.muted)

            Text(body)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(AppPalette.muted)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .topLeading)
                .padding(14)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AppPalette.stroke, lineWidth: 1)
                )

            secondaryButton(buttonTitle, action: buttonAction)
        }
        .padding(20)
        .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func outputRow(title: String, url: URL) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AppPalette.ink)
                Text(url.path)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(AppPalette.muted)
                    .textSelection(.enabled)
            }
            Spacer()
            Button("Reveal") {
                viewModel.revealResult(url)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppPalette.primary)
            .font(.system(size: 13, weight: .bold, design: .rounded))
        }
        .padding(14)
        .background(AppPalette.softCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func summaryCard(value: String, label: String, tint: Color, background: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(tint.opacity(0.82))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func actionOptionRow(icon: String, title: String, detail: String, buttonTitle: String, buttonAction: @escaping () -> Void, accent: Color, buttonBackground: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 38, height: 38)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AppPalette.ink)
                Text(detail)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AppPalette.muted)
            }

            Spacer()

            Button(buttonTitle, action: buttonAction)
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(buttonBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppPalette.stroke, lineWidth: 1)
        )
    }

    private func sliderCard(title: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppPalette.ink)
                Spacer()
                Text(valueText)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AppPalette.primary)
            }

            Slider(value: value, in: range)
                .tint(AppPalette.primary)
        }
    }

    private func settingTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(AppPalette.ink)
    }

    private func selectablePill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
                .foregroundStyle(isSelected ? AppPalette.primary : AppPalette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(isSelected ? Color(red: 0.98, green: 0.96, blue: 1.0) : .white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isSelected ? AppPalette.primary : AppPalette.stroke, lineWidth: isSelected ? 2 : 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func toggleCard(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppPalette.ink)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AppPalette.stroke, lineWidth: 1)
        )
    }

    private func infoCard(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AppPalette.ink)
            Text(detail)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AppPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AppPalette.stroke, lineWidth: 1)
        )
    }

    private func placeholderPreview(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.12), Color.white.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(height: height)
            .overlay(
                VStack(spacing: 12) {
                    Image(systemName: "photo")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                    Text("Preview unavailable")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.86))
                }
            )
    }

    private func progressBar(_ value: Double, gradient: LinearGradient, height: CGFloat = 12) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height, style: .continuous)
                    .fill(Color(red: 0.94, green: 0.95, blue: 0.97))

                RoundedRectangle(cornerRadius: height, style: .continuous)
                    .fill(gradient)
                    .frame(width: max(proxy.size.width * value.clamped(to: 0 ... 1), height))
            }
        }
        .frame(height: height)
    }

    private func miniNavButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AppPalette.ink)
                .frame(width: 40, height: 40)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(AppPalette.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AppPalette.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 20)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AppPalette.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func statusBanner(text: String, tone: StatusTone) -> some View {
        HStack(spacing: 10) {
            Image(systemName: tone.iconName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tone.tint)
            Text(text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(tone.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(tone.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func iconBox(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(AppPalette.primary)
            .frame(width: 40, height: 40)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(AppPalette.stroke, lineWidth: 1)
            )
    }

    private func headline(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 24, weight: .bold, design: .rounded))
            .foregroundStyle(AppPalette.ink)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(AppPalette.muted)
            .multilineTextAlignment(.center)
    }

    private func spacer(_ value: CGFloat) -> some View {
        Color.clear.frame(height: value)
    }

    private var previewTitle: String {
        if let sourceURL = viewModel.sourceURL {
            return "Preview - \(sourceURL.lastPathComponent)"
        }
        return "Preview"
    }

    private var predictedResolutionText: String {
        guard let size = viewModel.previewMetadata?.size else {
            return "-"
        }
        if let ratio = viewModel.conversionSettings.cropMode.aspectRatio {
            let base = max(size.width, size.height)
            let width = ratio >= 1 ? base : base * ratio
            let height = ratio >= 1 ? base / ratio : base
            return "\(Int(width.rounded())) × \(Int(height.rounded()))"
        }
        return viewModel.previewMetadata?.sizeText ?? "-"
    }

    private var predictedDuration: Double {
        guard let metadata = viewModel.previewMetadata else {
            return 0
        }

        switch metadata.kind {
        case .gif:
            return metadata.totalDuration * viewModel.conversionSettings.durationMultiplier
        case .video:
            return viewModel.selectedVideoClipDuration
        }
    }

    private var sourceDetailText: String {
        guard let metadata = viewModel.previewMetadata else {
            return "Source: -"
        }

        return "\(metadata.detailLabel): \(metadata.detailValue)"
    }

    private var isGIFSource: Bool {
        viewModel.previewMetadata?.kind == .gif
    }

    private var estimatedOutputText: String {
        guard let metadata = viewModel.previewMetadata else {
            return "-"
        }

        let multiplier: Double
        switch metadata.kind {
        case .gif:
            multiplier = 1 + viewModel.conversionSettings.quality * 0.55 + (viewModel.conversionSettings.durationMultiplier - 1) * 0.2
        case .video:
            let sourceDuration = max(metadata.totalDuration, 0.1)
            let clipRatio = viewModel.selectedVideoClipDuration / sourceDuration
            multiplier = (0.72 + viewModel.conversionSettings.quality * 0.42) * clipRatio.clamped(to: 0.05 ... 1)
        }

        let estimate = Int64(Double(metadata.fileSize) * multiplier)
        return byteCountText(estimate)
    }

    private func durationText(_ value: Double) -> String {
        String(format: "%.1fs", value)
    }

    private func byteCountText(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    private func percentText(_ value: Double) -> String {
        "\(Int((value.clamped(to: 0 ... 1) * 100).rounded()))%"
    }
}

private enum AppPalette {
    static let primary = Color(red: 0.66, green: 0.33, blue: 0.97)
    static let blue = Color(red: 0.23, green: 0.51, blue: 0.96)
    static let ink = Color(red: 0.12, green: 0.16, blue: 0.23)
    static let muted = Color(red: 0.41, green: 0.45, blue: 0.52)
    static let stroke = Color(red: 0.90, green: 0.91, blue: 0.94)
    static let grayAccent = Color(red: 0.67, green: 0.70, blue: 0.75)
    static let softCard = Color(red: 0.97, green: 0.98, blue: 0.99)

    static let primaryGradient = LinearGradient(
        colors: [primary, blue],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let backgroundGradient = LinearGradient(
        colors: [Color(red: 0.40, green: 0.49, blue: 0.92), Color(red: 0.46, green: 0.29, blue: 0.64)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

private enum StatusTone {
    case info
    case cool

    var iconName: String {
        switch self {
        case .info:
            return "sparkles"
        case .cool:
            return "info.circle"
        }
    }

    var tint: Color {
        switch self {
        case .info:
            return AppPalette.primary
        case .cool:
            return AppPalette.blue
        }
    }

    var text: Color {
        switch self {
        case .info:
            return Color(red: 0.31, green: 0.20, blue: 0.52)
        case .cool:
            return Color(red: 0.12, green: 0.31, blue: 0.69)
        }
    }

    var background: Color {
        switch self {
        case .info:
            return Color(red: 0.97, green: 0.94, blue: 1.0)
        case .cool:
            return Color(red: 0.93, green: 0.96, blue: 1.0)
        }
    }
}

private struct AppWindowCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                trafficLight(.red)
                trafficLight(.yellow)
                trafficLight(.green)
                Spacer()
                Text(title)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AppPalette.ink)
                Spacer()
                Color.clear.frame(width: 55)
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(Color(red: 0.98, green: 0.98, blue: 0.99))

            content()
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 36, y: 24)
        .padding(32)
    }

    private func trafficLight(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 12, height: 12)
    }
}

private struct FeaturePill: View {
    let icon: String
    let title: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
        }
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.12), in: Capsule())
    }
}

private struct FlowStep: View {
    let index: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(index))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AppPalette.primary)
                .frame(width: 28, height: 28)
                .background(Color.white, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SmallStatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AppPalette.ink)
            Text(title)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AppPalette.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppPalette.stroke, lineWidth: 1)
        )
    }
}

private struct GradientActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppPalette.primaryGradient)
                    .opacity(configuration.isPressed ? 0.86 : 1)
            )
            .shadow(color: .black.opacity(configuration.isPressed ? 0.08 : 0.16), radius: configuration.isPressed ? 8 : 16, y: configuration.isPressed ? 4 : 10)
            .scaleEffect(configuration.isPressed ? 0.995 : 1)
    }
}

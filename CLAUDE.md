# GifToLivePhoto Repo Guide

## 项目定位

- 这是一个基于 Swift Package Manager 的 macOS 原生应用，不是 iOS App，也不是通用库。
- 唯一可执行 target 是 `GifToLivePhoto`，平台约束在 `Package.swift` 中固定为 `macOS 13`。
- 核心目标是把 GIF 或短视频转换为一组可被 Photos 识别的 Live Photo 资源：`jpg + mov`。

## 目录结构

- `Package.swift`：项目入口配置，确认平台、target 和测试 target。
- `Sources/GifToLivePhoto/AppMain.swift`：SwiftUI `@main` 入口。
- `Sources/GifToLivePhoto/ContentView.swift`：主界面，按 `home / preview / converting / completed` 四个屏幕切换。
- `Sources/GifToLivePhoto/AppViewModel.swift`：`@MainActor` ViewModel，负责文件选择、状态切换、导出流程、Photos/AirDrop/壁纸等系统交互。
- `Sources/GifToLivePhoto/LivePhotoConverter.swift`：核心转换逻辑，处理 GIF/视频解码、静态图写入、MOV 编码和 Live Photo 元数据。
- `Sources/GifToLivePhoto/GIFDecoder.swift`：GIF 帧解析。
- `Sources/GifToLivePhoto/AppModels.swift`：枚举、设置项、进度状态和结果摘要模型。
- `Tests/GifToLivePhotoTests/LivePhotoConverterTests.swift`：当前唯一测试文件，覆盖 GIF 和视频转换的产物与元数据校验。

## 开发工作流

- 先确认改动落在哪一层：UI 改动优先看 `ContentView.swift`，流程/状态改动优先看 `AppViewModel.swift`，媒体处理改动优先看 `LivePhotoConverter.swift`。
- 行为改动优先补测试或同步更新测试，测试位置通常就在 `Tests/GifToLivePhotoTests/LivePhotoConverterTests.swift`；如果新增独立能力，可以按同样命名方式新增 XCTest 文件。
- 小改动保持最小 diff，不要顺手重构 `ContentView.swift` 或 `LivePhotoConverter.swift` 的无关部分。前者文件较大，后者处于核心转换链路，额外整理都很容易放大风险。
- `AppViewModel` 是 `@MainActor`，UI 状态更新应继续留在主线程语义下；耗时任务保持通过异步任务桥接，不要把 UI 状态直接塞进后台逻辑。
- 选中文件后，`AppViewModel.loadSource` 会直接把界面切到 `preview`；如果你在改导航或状态流转，先确认这个自动跳转是否仍然成立。

## 验证命令

- `swift build`：编译整个项目。
- `swift test`：运行 XCTest；当前测试会生成临时 GIF/视频文件并验证导出的 Live Photo 资源。
- `swift run`：本地启动应用；适合验证文件选择、预览、导出和完成态流程。

## 实现约定

- 保持现有 MVVM 分层，不要把转换细节直接塞回 SwiftUI View。
- 已有错误处理使用 `LocalizedError` 返回用户可见文本；新增错误优先延续这个模式。
- 配置默认值集中在模型或 extension 中，例如 `LivePhotoConversionSettings.default`；同类默认配置不要散落到 View 里。
- 测试模式是“生成临时输入 -> 调用转换器 -> 校验输出文件和 metadata”，新增转换能力时优先复用这个模式。

## 已观察到的项目特性

- 项目没有外部三方依赖，主要依赖 Apple 框架：`SwiftUI`、`AVFoundation`、`CoreImage`、`ImageIO`、`Photos`、`AppKit`。
- 当前代码在 `LivePhotoConverter.swift`、`AppViewModel.swift` 和测试中存在一些 macOS 13 API deprecation warnings。除非你正在修改这些调用点，否则不要把这些既有 warning 误判为本次改动引入的问题。
- README 更像项目来源文章与工具列表，不是完整开发文档；实际修改前请以源码和 `Package.swift` 为准。

## Calicat MCP 使用说明

- 在收到 `calicat.cn` 域名的链接时，不要直接尝试访问，而是通过 Calicat MCP 相关工具获取数据。
- `get_meta_data` 只用于快速查看页面结构和检索图层，不能直接拿来生成前端代码。
- 在开始实际的前端代码生成前，必须先用 `get_design_data` 获取目标图层的详细设计数据，再基于这些数据实现界面。

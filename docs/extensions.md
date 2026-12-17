# xxMac 扩展开发

## xxMac 原生扩展

扩展以 `.xxmacplugin` 包安装，在 xxMac 进程中运行。宿主验证代码签名、包标识和 PluginKit 主版本后才加载。使用与宿主相同的 Apple 签名团队或相同的本地签名证书。临时签名的宿主无法加载原生扩展。

```text
Example.xxmacplugin/
  Contents/
    Info.plist
    MacOS/Example
```

`Info.plist` 包含以下字段。

| 字段 | 示例 |
| --- | --- |
| `CFBundleIdentifier` | `com.example.xxmac.demo` |
| `CFBundleName` | `Demo` |
| `CFBundleExecutable` | `Example` |
| `CFBundlePackageType` | `BNDL` |
| `CFBundleVersion` | `1` |
| `NSPrincipalClass` | `Example.Factory` |
| `XXMacPluginAPIVersion` | 整数 `1` |

入口类继承 `NSObject` 并实现 `XXMacPluginFactory`。扩展可以通过 `settingsView()` 提供界面，通过 `actions` 注册可搜索的操作，并在 `perform(actionID:)` 处理执行。请给操作分配稳定且唯一的 ID，并在 `deactivate()` 中释放监听器、定时器和窗口。启用、停用和执行回调都在主线程运行。停用后宿主立即撤回设置界面和启动器操作，已加载的代码会在退出 xxMac 时释放。

```swift
import SwiftUI
import xxMacPluginKit

final class Factory: NSObject, XXMacPluginFactory {
    static func makePlugin() -> any XXMacPlugin { DemoPlugin() }
}

final class DemoPlugin: XXMacPlugin {
    var actions: [PluginAction] {
        [PluginAction(id: "demo", title: "扩展示例", keywords: ["demo"])]
    }

    func settingsView() -> AnyView? {
        AnyView(Text("扩展示例"))
    }

    func perform(actionID: String) {
        guard actionID == "demo" else { return }
        NSSound.beep()
    }
}
```

在仓库根目录执行 `swift build` 生成 PluginKit。用同一版本的 SDK 构建扩展并动态链接宿主提供的 `libxxMacPluginKit.dylib`。

```bash
xcrun swiftc -target arm64-apple-macosx13.0 -emit-library -module-name Example \
  -I .build/debug/Modules -L .build/debug -lxxMacPluginKit \
  Example.swift -o Example.xxmacplugin/Contents/MacOS/Example
codesign --force --sign "$SIGNING_IDENTITY" Example.xxmacplugin
```

在「设置 → 扩展」中选择这个包并启用。若要替换已加载的扩展，请先移除旧包并重启 xxMac，再安装新包。

随 xxMac 分发的 `.xxmacplugin` 放在应用包的 `Contents/PlugIns` 内，在同一个扩展页面启用或停用。需要菜单栏入口的扩展可以实现 `XXMacMenuBarPlugin`，通过 `statusMenuItem(language:)` 提供右键菜单项，或通过 `statusPopoverView(language:)` 提供左键面板内容。返回 `nil` 时隐藏对应入口。宿主会传入当前界面语言。这些入口只在扩展启用后显示。

「仅充电」扩展使用此接口，入口位置与扩展启用状态记在 macOS 的 xxMac 偏好设置中。显示器切换仅在当前运行的 xxMac 进程内有效。

## Finder 快速查看

macOS 使用随应用打包的 `ImportsPreview.appex` 为 `.imports` 文件生成空格预览。系统通过应用和扩展的 `Info.plist` 匹配文件类型。自定义后缀由 Finder 服务「用 xxMac 预览文本」处理，逐次从 `preferences.json` 读取当前配置。两个入口共用纯文本读取逻辑，预览最多显示文件开头的 1 MiB。

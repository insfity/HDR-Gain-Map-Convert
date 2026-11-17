# HDR Gain Map Convert · macOS / Lightroom Classic

将已编辑的 HDR 照片转换成带增益图的 HEIC。项目包含独立的 SwiftUI App 和 Lightroom Classic 导出插件，两者共用 Swift 转换核心。

## 原作者

- macOS 界面及原项目由 Vincent Tsang（[@vincenttsang](https://github.com/vincenttsang)）开发。[HDR-Gain-Map-Convert](https://github.com/vincenttsang/HDR-Gain-Map-Convert)
- 原项目的 HDR 转换实现参考自 Luyao Peng（[@chemharuka](https://github.com/chemharuka)）。[toGainMapHDR（原名 PQ_HDR_to_Gain_Map_HDR）](https://github.com/chemharuka/toGainMapHDR)

## 改进

- App 默认导出 10 位 Display P3 Adaptive HDR HEIC，包含 ISO HDR 增益图。
- 根据原图亮部和 HDR 余量调整高光曲线，压低容易溢出的峰值，尽量保留亮部层次和饱和红色。
- 新增高光微调（−100 到 +100）。负值压低高光，正值抬高高光。0 为当前默认曲线。
- 新增 Lightroom Classic 批量导出插件。Lightroom 先渲染经编辑的 16 位 P3 HDR PNG，再由同一转换核心生成 HEIC。插件提供图像质量和高光微调，遇到同名文件会加编号。

## 使用

- **macOS App**：解压后打开 HDR Gain Map Convert，选择 HDR 源图和输出文件夹。分发包使用本地临时签名，未做 Apple 公证。
- **Lightroom Classic**：解压后，在「文件 → 插件管理器 → 添加」中选中 `.lrplugin`。在「修改照片」中开启 HDR，导出时在「导出到」菜单选 **HDR Gain Map HEIC**，再选择保存路径和滑块值。

## 测试环境

Apple Silicon（arm64），macOS 15.5（24F74），Swift 6.1.2。Lightroom Classic **14**（本机版本 **14.0.1**）。

已用 P3 HDR TIFF 和由样张生成的 16 位 HDR PNG 验证 10 位 Display P3 HEIC、ISO 增益图以及高光微调。插件用 Lua 5.1 模拟 Lightroom 导出回调，验证了批量导出、参数传递和同名处理。Lightroom Classic 14 界面中的完整导出仍待验证。

## 构建

在 Apple Silicon Mac 上安装 Xcode Command Line Tools，在源码目录运行：

```bash
bash build-local.sh ./build-output
bash build-lightroom-plugin.sh ./build-output
```

App 也可通过 `HDR Gain Map Convert.xcodeproj` 在 Xcode 中构建。插件入口位于 `LightroomPlugin/`，共用转换器位于 `HDR Gain Map Convert/Library/Converter.swift`。

## 授权

chemharuka 的上游代码按其 MIT 许可证署名，许可证附在 `LICENSE-chemharuka.txt`。Vincent Tsang 的 GUI 仓库目前未标明再分发许可证，此处的署名和上游 MIT 许可证仅覆盖各自的来源与权利。

# HDR Gain Map Convert · macOS / Lightroom Classic

将已编辑的 HDR 照片转换成带增益图的 HEIC。项目包含独立的 SwiftUI App 和 Lightroom Classic 导出插件，两者共用 Swift 转换核心。

## 原作者

- macOS 界面及原项目由 Vincent Tsang（[@vincenttsang](https://github.com/vincenttsang)）开发。[HDR-Gain-Map-Convert](https://github.com/vincenttsang/HDR-Gain-Map-Convert)
- 原项目的 HDR 转换实现参考自 Luyao Peng（[@chemharuka](https://github.com/chemharuka)）。[toGainMapHDR（原名 PQ_HDR_to_Gain_Map_HDR）](https://github.com/chemharuka/toGainMapHDR)

## App 2.6 和 Lightroom 插件 1.3

- 默认导出 10 位 Display P3 HEIC。Core Image 根据 HDR 目标与 SDR 底图形成 ISO 增益图。
- **HDR 高光微调设为 0** 时，以源图的线性 HDR 亮度为还原目标。滑块范围为 −100 至 +100，只调整超过 SDR 白点的亮度。在白点 3 倍及以上，滑块两端分别对应 −0.5 EV 和 +0.5 EV。旧预设可能保存了非零值，建议首次使用时归零。
- **大面积高光**。新版测量长边不超过 512 像素的线性缩略图，按亮度介于 3.5 至 4.25 倍白点的程度给每个像素分配 0 至 1 的权重。高光加权面积从 0.3% 增至 3% 时，逐步加大对亮部的压缩。最大通道的第 99.9 百分位决定亮部范围，降低个别反光点的影响。这些数值是本版的调校参数。
- **SDR 底图**。中灰保留系统的 `CIToneMapHeadroom` 映射。零星高光沿用 2.5.1 的处理。高光密集时，在大约 2 倍白点以上逐渐按曝光档位分配剩余的 SDR 亮度。底图不读取 Lightroom 的 SDR 预览设置。
- **HDR 还原**。根据高光面积和测得的范围调整用于计算增益图的显示余量，避免画面中的大片亮部过早触及显示上限。单通道增益图和有损编码仍可能影响极亮小点和高饱和区域。
- Lightroom 先将当前编辑渲染为临时 16 位 P3 HDR PNG，再由同一转换核心生成 HEIC。批量导出遇到同名文件会加编号。

此改动针对默认增益图模式。App 的纯 SDR、PQ、HLG 和 Google 相册兼容模式沿用原有流程。实际 HDR 显示效果还受屏幕亮度余量、查看器的色调映射以及平台是否保留增益图影响。

## 使用

- **macOS App**：解压后打开 HDR Gain Map Convert，选择 HDR 源图和输出文件夹。分发包使用本地临时签名，未做 Apple 公证。
- **Lightroom Classic**：解压后，在「文件 → 插件管理器 → 添加」中选中 `.lrplugin`。在「修改照片」中开启 HDR，导出时在「导出到」菜单选 **HDR Gain Map HEIC**，再选择保存路径和滑块值。

## 测试环境

Apple Silicon（arm64），macOS 15.5（24F74），Swift 6.1.2。Lightroom Classic **14**（本机版本 **14.0.1**）。

使用 P3 HDR TIFF 和由该样张生成的 16 位 HDR PNG 验证了插件转换程序。另有自动测试检查 10 位 HEIC、ISO 增益图、SDR 灰阶与 Core Graphics 默认绘制的偏差、灰阶与彩色色块的 HDR 还原，以及滑块三档的 SDR 底图是否逐像素相同。新版尚未在 Lightroom Classic 界面中完成端到端导出验证。

## 构建

在 Apple Silicon Mac 上安装 Xcode Command Line Tools，在源码目录运行：

```bash
bash build-local.sh ./build-output
bash build-lightroom-plugin.sh ./build-output
swift Tests/GainMapRoundTrip.swift './build-output/HDR Gain Map HEIC.lrplugin/hdr-gain-map-export'
swift Tests/HighlightSweep.swift './build-output/HDR Gain Map HEIC.lrplugin/hdr-gain-map-export' ./build-output/gray-tests
```

灰阶测试要求输出目录为空，最后可附上旧版导出程序路径进行对比。测试以已知线性值生成 16 位 P3 PQ 输入，回读 SDR 和完整 HDR 两个版本。使用 `swift Tests/DisplayHeadroom.swift 输入.tif 输出.HEIC` 可另外测量 Core Graphics 在多档显示余量下接近亮度上限的像素比例，结果为 CSV。离屏测量无法涵盖每台显示器或查看器的行为。

App 也可通过 `HDR Gain Map Convert.xcodeproj` 在 Xcode 中构建。插件入口位于 `LightroomPlugin/`，共用转换器位于 `HDR Gain Map Convert/Library/Converter.swift`。

## 授权

chemharuka 的上游代码按其 MIT 许可证署名，许可证附在 `LICENSE-chemharuka.txt`。Vincent Tsang 的 GUI 仓库目前未标明再分发许可证，此处的署名和上游 MIT 许可证仅覆盖各自的来源与权利。

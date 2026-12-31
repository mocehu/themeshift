# ThemeShift Android 客户端

在手机上把**小米 `.mtz` 主题中的图标**转换为**荣耀 `.hnt` 图标包**。仅支持静态图标和已登记的动态资源，动态效果可能不同。壁纸、锁屏、字体和系统界面不会迁移。

转换和自检都在本机完成，无需启动 Python 服务，也不会上传主题文件。断网时可使用缓存或内置的包名映射规则。

[下载 APK](https://github.com/mocehu/themeshift/releases/latest) · [界面预览](#界面预览) · [本地数据与隐私](#本地数据与隐私) · [构建与签名](#构建与签名) · [返回项目首页](../README.md)

## 安装

支持 Android 7.0+（API 24），包括 `arm64-v8a`、`armeabi-v7a` 和 `x86_64`。应用包名为 `com.themeshift.client`。

在 [GitHub Releases](https://github.com/mocehu/themeshift/releases/latest) 的 **Assets** 中下载 `ThemeShift-Android-<版本>.apk`，打开文件并按系统提示安装。发布页列出了 APK 的 SHA-256。项目使用[公开的调试证书](#签名说明)签名，请从项目发布页获取安装包。

如果使用 ADB，可将下载的文件重命名为 `ThemeShift.apk`，在文件所在目录运行以下命令。

```bash
adb install -r ThemeShift.apk
```

## 使用流程

1. 在 **移植** 页点 **选择文件**，选中一个不超过 128 MiB 的 `.mtz` 文件。初次体验可用[合成示例 demo.mtz](https://raw.githubusercontent.com/mocehu/themeshift/main/client/test/fixtures/demo.mtz)。
2. 确认方向为 `Xiaomi / MIUI → HONOR .hnt`，按需调整下表中的选项，然后点 **开始移植**。
3. 在 **任务** 页查看进度、自检和警告。转换完成后，点 **分享 / 另存主题包** 或 **分享 / 另存报告**，通过系统分享面板选择保存位置。

| 可选设置 | 效果 |
| --- | --- |
| 图标与输出 → 图标边距 | 每侧 0–72 px，默认 10 px。边距越大，可用内容区越小 |
| 图标与输出 → 只分析，不生成主题包 | 点 **开始分析** 查看映射统计和警告。不会生成文件或执行输出自检 |
| 主题信息 | 可修改中英文名称、设计师、版本号和中英文简介。留空沿用源主题信息 |

### 保存和管理任务

- 文件默认留在应用专属目录，**不会自动写入公共下载目录**。导出文件名为 `<标题片段>_honor_icons.hnt` 和 `<标题片段>_honor_icon_mapping.txt`。标题片段只保留 ASCII 字母、数字及 `.`、`-`、`_`，没有可用字符时使用 `theme`。包内的中文标题保持不变。
- 应用一次处理一个任务。点 **任务列表** 返回最近任务，或点 **新建移植** 继续。成功的任务会归档，失败的任务不会进入历史记录。应用重新启动后，未完成的转换会标记为失败。
- 最多保留最近 **5 个成功的历史任务**。超过上限时，最早的记录和对应文件会被移除。点开历史记录可以再次分享。点 **清理任务文件** 并确认后，会删除该任务在应用内的文件和记录。

## 检查更新

**映射策略**决定如何匹配应用包名和动态图标资源。启动时应用会自动检查，也可以在 **设置** 中点 **检查策略更新**。更新通过校验后用于下一次移植，正在运行的任务不受影响。

**应用版本**需要手动检查。

1. 打开 **设置 → 应用更新 → 检查应用更新**。发现新版本后，点 **下载新版本**。
2. 应用按[更新清单](../updates/android.json)中的顺序尝试 HTTPS 下载线路，核对文件大小和 SHA-256。若所有线路均失败，可点 **改用浏览器下载**。
3. 校验通过后，点 **安装新版本**，在 Android 系统安装器中确认。若系统提示允许 ThemeShift 安装未知应用，授权后返回，再点一次 **安装新版本**。

## 本地数据与隐私

[Android 主清单](android/app/src/main/AndroidManifest.xml)声明了以下两项权限。

| 权限 | 用途 |
| --- | --- |
| `INTERNET` | 通过 HTTPS 获取策略、更新清单和用户选择下载的 APK |
| `REQUEST_INSTALL_PACKAGES` | 在用户点击安装后请求系统安装器处理 APK，安装仍需用户确认 |

- **输入**由系统文件选择器授权读取。如果只有内容流，应用会将其临时复制到 `themeshift-picked/`。替换或移除文件、结束任务以及下次启动时会清理缓存副本。
- **输出**保存在应用文档目录的 `ThemeShift/jobs/<任务编号>/artifacts/` 中。`ThemeShift/last_job.json` 保存当前任务，`ThemeShift/history/` 保存历史记录。
- **更新**从 GitHub Releases 或[清单中的镜像](../updates/README.md)下载安装包，存入应用私有缓存 `themeshift-updates/`。素材站点 `mtztheme.com` 和备用浏览器下载页面只会在用户主动点击时打开。

## 界面预览

<p align="center">
  <img src="../docs/screenshots/mobile-workbench.png" width="260" alt="移植首页">
  <img src="../docs/screenshots/mobile-workbench-selected.png" width="260" alt="选择主题后直接开始">
  <img src="../docs/screenshots/mobile-workbench-options.png" width="260" alt="按需展开图标与输出设置">
</p>

<details>
<summary>查看主题信息、任务、设置和清理界面</summary>

<p align="center">
  <img src="../docs/screenshots/mobile-workbench-metadata.png" width="260" alt="主题信息">
  <img src="../docs/screenshots/mobile-task-running.png" width="260" alt="本地转换进度">
  <img src="../docs/screenshots/mobile-task-result.png" width="260" alt="本地转换结果与自检">
</p>

<p align="center">
  <img src="../docs/screenshots/mobile-task-artifacts.png" width="260" alt="自检、分享与更多信息">
  <img src="../docs/screenshots/mobile-task-history.png" width="260" alt="最近完成的任务">
  <img src="../docs/screenshots/mobile-settings.png" width="260" alt="在设置页检查策略与应用更新">
</p>

<p align="center">
  <img src="../docs/screenshots/mobile-settings-engine.png" width="260" alt="转换引擎与支持范围">
  <img src="../docs/screenshots/mobile-about-sheet.png" width="260" alt="关于与本地处理说明">
  <img src="../docs/screenshots/mobile-confirm-dialog.png" width="260" alt="清理任务确认">
</p>

</details>

## 构建与签名

使用 Flutter 3.44（Dart 3.12）、Android SDK Platform 36 和 JDK 17+。在 `client/` 目录执行以下命令。

```bash
flutter pub get
flutter build apk --release
```

产物位于 `client/build/app/outputs/flutter-apk/app-release.apk`（相对于仓库根目录）。

### Windows 路径包含中文时

若 Dart AOT 编译因非 ASCII 路径失败，可在**仓库根目录**使用[构建脚本](../scripts/build_android.ps1)。脚本会把项目复制到纯 ASCII 临时目录构建，并按 [pubspec.yaml](pubspec.yaml) 中的版本号输出 `dist/ThemeShift-Android-<版本>.apk`。

```powershell
pwsh -NoProfile -File scripts/build_android.ps1
```

临时目录也包含中文时，用 `-BuildRoot` 指定专用的纯 ASCII 路径。脚本会重建该路径下的 `client/` 子目录。需要代理时可传入 `-ProxyUrl http://127.0.0.1:7890`。

### 签名说明

本地 release 构建和 GitHub Actions 使用同一份公开调试证书 `android/app/debug.keystore`，方便侧载测试和覆盖升级。该证书无法证明 APK 来自本项目，**请勿将它用于应用商店或正式分发**。

正式发布时请使用自己的签名密钥，按 [Flutter 签名文档](https://docs.flutter.dev/deployment/android#sign-the-app) 修改 [Gradle 签名配置](android/app/build.gradle.kts)，并将私钥保存在仓库之外。若更换证书导致无法覆盖安装，请先另存需要的结果，再卸载旧版并安装新包。

### GitHub Actions 自动构建与发布

[Android Release 工作流](../.github/workflows/android-release.yml) 在推送到 `main`、推送 `v*` 标签或手动触发时，使用 Flutter 3.44.0 和 Temurin JDK 21 执行静态检查、构建并上传 APK。

发布新版本时，同步更新 [pubspec.yaml](pubspec.yaml) 和 [ServiceCatalog.builtIn.version](lib/core/models.dart)，将改动推送到 `main`，再推送匹配的标签（如 `1.6.0+8` 对应 `v1.6.0`）。工作流会创建 GitHub Release 并将[更新清单](../updates/android.json)提交回 `main`。版本字段、下载镜像和发布步骤见[更新清单说明](../updates/README.md)。

## 云端移植策略

[策略清单](../strategy/manifest.json)记录[映射文件](../strategy/xiaomi_to_honor.json)的版本、地址、大小、SHA-256 和最低应用版本。客户端先访问 [GitHub Raw](https://raw.githubusercontent.com/mocehu/themeshift/main/strategy/manifest.json)，失败时尝试 [jsDelivr 镜像](https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/strategy/manifest.json)。

[同步服务](lib/core/strategy_sync.dart)校验版本、大小、SHA-256 和移植方向，再写入 `ThemeShift/strategy/active_strategy.json` 和 `active_meta.json`。校验失败、版本倒退或同版本校验值变化时，应用保留现有策略。

发布新策略时，修改[内置映射](assets/mappings/xiaomi_to_honor.json)，在**仓库根目录**运行[发布脚本](../scripts/publish_strategy.ps1)，检查并提交 `strategy/` 中的改动。

```powershell
pwsh -NoProfile -File scripts/publish_strategy.ps1 -Notes "更新图标包名映射"
```

默认按时间生成版本号，也可用 `-Version` 指定比当前更高的版本。`-SourcePath` 可以指定其他同方向 JSON，`-AlsoUpdateBundled` 会同步更新随包内置的映射。推送后，已安装的客户端在下次成功同步时即可使用新规则。

## 测试与验证

在 `client/` 目录执行以下命令。

```bash
flutter pub get
dart analyze lib test tool
flutter test
```

| 检查内容 | 测试文件 |
| --- | --- |
| 转换、边距、图像透明度、文件缓存和写出 | [转换](test/converter_test.dart) · [图像与文件](test/core_fixes_test.dart) · [文件命名](test/naming_test.dart) |
| ZIP 格式、解压限额和路径检查 | [归档](test/zip_safety_test.dart) |
| 离线移植、历史、重启恢复和界面交互 | [控制器](test/controller_test.dart) · [组件](test/widget_test.dart) |
| 策略同步、镜像回退和内容校验 | [策略](test/strategy_sync_test.dart) |
| 应用版本比较、下载校验与安装交互 | [检查更新](test/update_check_test.dart) · [下载更新](test/update_download_test.dart) |
| 界面截图回归 | [Golden 测试](test/golden_test.dart) |

截图测试使用合成素材和固定演示时间，按 390 × 844 逻辑像素、2 倍像素密度生成[截图](../docs/screenshots/)。仅在 Windows 上具备所需中文字体和 Material 图标字体时运行，其他环境会跳过。

## 本地转换引擎

转换在独立的 Dart isolate 中运行。界面使用 [Forui](https://pub.dev/packages/forui) 的 `FTheme.neutral.light.touch` 内置主题，页面和共享组件位于 [lib/ui/](lib/ui/)。

| 环节 | 实现 |
| --- | --- |
| 选择文件与执行任务 | [文件访问](lib/core/file_gateway.dart) · [后台转换](lib/core/conversion_runner.dart) · [任务管理](lib/core/theme_shift_controller.dart) |
| 读取 MTZ | [转换引擎](lib/core/converter.dart)检查外层和 `icons` 内层 ZIP，解析 `description.xml`，从 `res/drawable*` 和 `dynamic_icons` 收集资源。也支持 `icons/` 目录和非标准目录回退扫描 |
| 映射包名 | [映射逻辑](lib/core/mapping.dart)按候选顺序匹配系统应用，保留第三方包名，仅复制登记的动态资源。一个源图标可映射到多个目标包 |
| 处理图像 | [图像处理](lib/core/imaging.dart)在解码前检查尺寸，缩放时预乘透明度以减少暗边，再居中放入透明的 `192 × 192` 画布。小图不会放大 |
| 打包与自检 | [归档工具](lib/core/zip_safety.dart)写入固定时间戳和 DOS 属性。引擎回读内外层 ZIP，校验图标画布与安全区、4 张预览图、描述文件编码与 `extraContentFlag`。自检失败时不发布结果 |
| 保存结果 | [文件替换](lib/core/atomic_file.dart)及转换引擎先暂存主题包和报告，再逐个替换，失败时尝试恢复备份。两个文件没有整体事务保证 |
| 应用更新 | [清单解析](lib/core/update_check.dart) · [下载与校验](lib/core/update_download.dart) · [系统安装器](android/app/src/main/kotlin/com/themeshift/client/MainActivity.kt) |

### 与 Python 核心的差异

- 两端遵循相同的[荣耀图标规范](../docs/honor-icon-spec.md)。Dart 使用三次插值，大幅缩小时使用区域平均。Python 使用 Pillow 的 Lanczos 和 BOX。两端 JPEG 编码器也不同，预览图像素和文件大小可能不同。
- Android 使用独立的映射策略。排查两端匹配结果差异时，可以比较[客户端策略](../strategy/xiaomi_to_honor.json)和 [Python 映射表](../src/themeshift/data/mappings/xiaomi_to_honor.json)。
- Dart 的解压总量上限为 512 MiB，Python 端为每层 1 GiB。客户端读取 `description.xml` 时支持 UTF-8、UTF-16 LE/BE 和 Latin-1 回退，部分使用 GBK 编码的旧主题可能出现乱码。
- 如果需要 `--packages`、`--modules` 或指定输出路径，请使用[命令行](../README.md#命令行)。

## 许可与素材

客户端采用 [MIT 许可证](../LICENSE)。ThemeShift 是非官方工具，与小米、荣耀无隶属关系。相关商标归各自权利人所有。移植或分发第三方主题前，请确认素材授权。

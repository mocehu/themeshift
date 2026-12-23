# ThemeShift Android 客户端

使用 Flutter 编写的 **本地转换 + 云端策略同步 + 应用内更新下载** 客户端：在 Android 手机上直接完成小米 `.mtz` 图标主题到荣耀 `.hnt` 图标包的转换。主题文件解析与转换全部在设备本地运行，不上传任何文件；只有移植匹配策略会通过 HTTPS 自动同步，应用更新检查仅在手动点击后读取 HTTPS 更新清单，下载与安装也需要用户逐次确认。

当前内置方向与 Python 核心保持一致：`Xiaomi / MIUI .mtz → HONOR .hnt`，仅迁移图标与已登记的动态图标资源。

<p align="center">
  <img src="../docs/screenshots/mobile-workbench.png" width="260" alt="移植首页">
  <img src="../docs/screenshots/mobile-workbench-selected.png" width="260" alt="选择主题后直接开始">
  <img src="../docs/screenshots/mobile-workbench-options.png" width="260" alt="按需展开图标与输出设置">
</p>

<p align="center">
  <img src="../docs/screenshots/mobile-workbench-metadata.png" width="260" alt="主题信息">
  <img src="../docs/screenshots/mobile-task-running.png" width="260" alt="本地转换进度">
  <img src="../docs/screenshots/mobile-task-result.png" width="260" alt="本地转换结果与自检">
</p>

<p align="center">
  <img src="../docs/screenshots/mobile-task-artifacts.png" width="260" alt="自检、分享与更多信息">
  <img src="../docs/screenshots/mobile-task-history.png" width="260" alt="最近完成的任务">
  <img src="../docs/screenshots/mobile-settings.png" width="260" alt="设置：策略与应用更新">
</p>

<p align="center">
  <img src="../docs/screenshots/mobile-settings-engine.png" width="260" alt="转换引擎与支持范围">
  <img src="../docs/screenshots/mobile-about-sheet.png" width="260" alt="关于与本地处理说明">
  <img src="../docs/screenshots/mobile-confirm-dialog.png" width="260" alt="清理任务确认">
</p>

## 功能

- **单页移植**：在“移植”页选择 `.mtz` 后，方向与默认参数自动就绪，点“开始移植”即可；“图标与输出”“主题信息”两个可折叠区域按需展开，不再需要逐步翻页。转换完成后自动进入结果，历史任务集中到“任务”页；完成或失败任务的右上角有“任务列表”按钮，一步归档并返回最近任务。
- **真正的本地业务**：Dart 移植了现有转换核心，包括 MTZ 读取、包名映射、图标归一化、动态资源映射、荣耀描述文件、四张预览图、`.hnt` 打包和输出回读自检。
- **云端策略同步**：移植匹配规则独立于应用版本发布。启动时及在“设置”中点击“检查策略更新”后，从云端拉取带 SHA-256 校验的策略；校验通过后保存到本地缓存并用于下一个任务，无需重新安装应用。无网络时使用缓存或应用内置策略。
- **应用内更新下载**：在“设置 → 应用更新”中手动检查。客户端读取 GitHub 上的更新清单（主源失败时回退 jsDelivr 镜像），校验字段并与当前应用版本比较；发现新版本后可点“下载新版本”，应用会依次尝试 `gh-proxy.com`、`ghproxy.net` 与 GitHub Release 直连线路（均走 HTTPS）并显示进度。只有字节大小与 SHA-256 同时匹配的安装包才可进入下一步；点“安装新版本”后交给 Android 系统安装器确认。应用不静默下载或安装，仍保留“改用浏览器下载”入口。
- **可验证**：输出后自动校验画布尺寸、安全区越界、预览图尺寸、描述文件 LF/无 BOM、`extraContentFlag` 与 ZIP 的 DOS 属性。
- **本机任务记录**：只保留最近 5 个成功历史任务；中断的转换会被标记为失败并说明原因。
- **分享 / 另存**：输出先保存在应用专属目录，通过系统分享面板保存到文件管理器、网盘或发送给主题管理器。
- **安全边界**：读取前检查 ZIP 路径、条目数、压缩比、解压大小、加密标志与 ZIP64 扩展字段；图片在解码前检查声明尺寸。通过 `content://` 选择的文件按 128 MB 上限流式复制到应用临时缓存，关闭、替换文件或任务结束后清理。

## 界面风格

客户端统一使用 [Forui](https://pub.dev/packages/forui) 0.25.0 的 `FTheme.neutral.light.touch` 主题：配色、字体、圆角、控件和反馈都来自这一套内置主题，项目内不再维护自定义色板、`TextStyle` 或 Material 组件样式。`MaterialApp` 只负责本地化、启动与承载 `FTheme`，不设置自定义 `ThemeData`。

页面直接组合 Forui 的 `FScaffold`、`FHeader`、`FBottomNavigationBar`、`FButton`、`FCard`、`FAlert`、`FTextField`、`FSlider`、`FSelect`、`FAccordion`、`FSheet`、`FDialog` 等组件；`lib/ui/widgets/forui_common.dart` 仅保留与业务文案绑定的布局组合（页面滚动容器、品牌标题、信息提示），不定义颜色或文字样式。

## 安装

- 系统要求：Android 7.0+（API 24），支持 `arm64-v8a`、`armeabi-v7a`、`x86_64`。
- 工作区内已构建的 APK：`dist/ThemeShift-Android-1.6.0.apk`（`com.themeshift.client`，`versionName 1.6.0`）。
- 安装方式：把 APK 复制到手机后允许“安装未知应用”，或连接设备后运行：

```powershell
adb install -r dist/ThemeShift-Android-1.6.0.apk
```

> 当前交付 APK 与 CI 构建共用项目内公开的调试证书（`android/app/debug.keystore`），用于直接侧载安装与覆盖升级，不用于应用商店发布。详见下方“构建与签名”。

## 使用流程

1. **选择源主题**：在“移植”页点“选择文件”，选择原始小米 `.mtz`。客户端会先检查扩展名、空文件、128 MB 上限与 ZIP 容器签名。
2. **直接开始**：文件检查通过后自动显示当前方向 `Xiaomi / MIUI → HONOR .hnt` 与“开始移植”按钮，默认参数即可直接转换；只有引擎提供多个来源或目标时才会出现平台选择。
3. **按需调整**：点开“图标与输出”，可拖动图标边距滑块（0–72 px，默认 10 px，实时预览内容区变化），或打开“只分析，不生成主题包”查看映射统计和警告；点开“主题信息”，可选填主题名称、英文名称、设计师、版本号、中英文简介，留空沿用源主题信息。
4. **开始移植**：转换在后台 isolate 中执行，可切到其他页面；完成后自动进入“任务”页，显示结果文件、自检、警告与统计，并会把成功任务收进历史记录。
5. **分享 / 另存**：主题包与映射报告分别通过系统分享面板导出；“转换统计”“主题信息”“任务详情”可在结果下方按需展开。导出文件名只使用 ASCII 字符：主题包为 `<标题片段>_honor_icons.hnt`，映射报告为 `<标题片段>_honor_icon_mapping.txt`；标题片段取自标题中的 ASCII 字母、数字与 `.`、`-`、`_`，没有可用字符时使用 `theme`（包内及界面显示的中文主题名不受影响）。
6. **管理任务**：完成或失败的任务右上角有“任务列表”，点一下即可归档当前结果并回到最近任务（停留在“任务”页，不用切换标签）；点开某条历史即可恢复完整结果。任务底部还可以“新建移植”或“清理任务文件”；清理会删除应用专属目录中的输出与记录，需二次确认。没有进行中的任务时，这里显示最近完成的任务，可直接打开或移除。
7. **检查更新**：到“设置”页点“检查策略更新”或“检查应用更新”。若发现新版本，点“下载新版本”会在应用内依次尝试镜像与 GitHub Release 直连线路，显示“正在下载更新…”与百分比；下载结束后校验大小与 SHA-256。随后点“安装新版本”打开 Android 系统安装器，按系统提示确认安装。首次安装未知来源应用时，应用会跳转到系统的“安装未知应用”授权页，授权后返回再点一次“安装新版本”。也可以点“改用浏览器下载”在系统浏览器中打开下载页。应用不会静默下载或自动安装 APK。

## 云端移植策略

- 云端文件位于仓库 `strategy/`：`manifest.json` 列出策略版本、相对地址、SHA-256、大小与最低应用版本；`xiaomi_to_honor.json` 是实际策略（内置映射加 `schema`、`strategy_id`、`version` 字段）。
- 主地址为 `https://raw.githubusercontent.com/mocehu/themeshift/main/strategy/manifest.json`，镜像为 `https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/strategy/manifest.json`。
- 客户端启动完成引导后自动检查一次；也可在“设置”页点击“检查策略更新”。同步流程：获取清单 → 比较版本 → 下载更新的策略 → 校验大小与 SHA-256 → 解析并校验方向 → 原子写入 `ThemeShift/strategy/active_strategy.json` 与 `active_meta.json`。只接受 HTTPS；云端版本更旧或相同版本校验值不同时会保留当前策略并提示。
- 生效时机：正在运行或已完成的任务保留创建时快照；新策略只用于下一个新任务。客户端启动时优先读取有效的本地缓存，否则使用随包内置策略；内置策略本身也可离线工作。
- 发布新策略（在仓库根目录）：

  ```powershell
  pwsh -NoProfile -File scripts/publish_strategy.ps1 -Version 2026.12.24.1 -Notes "更新说明"
  git add strategy && git commit -m "chore: publish strategy 2026.12.24.1" && git push
  ```

  脚本默认读取 `client/assets/mappings/xiaomi_to_honor.json`，也可用 `-SourcePath` 指定其他同方向 JSON；`-AlsoUpdateBundled` 会同时更新随包内置的兜底策略。版本号由发布者提供（也可省略自动按时间生成），需大于当前版本才能让客户端升级。推送后已安装的客户端会自动获取，无需发版或重新安装。

## 本地数据与隐私

- 应用数据位于系统分配给本应用的文档目录下：`ThemeShift/jobs/<任务编号>/artifacts/`、`ThemeShift/last_job.json` 与 `ThemeShift/history/`。
- 输入文件由系统文件选择器授权读取；没有账号、统计 SDK、文件云同步或第三方上传服务；应用发出的网络请求只有 HTTPS 只读获取上述移植策略清单与 JSON、在你点击“检查应用更新”后获取应用更新清单（`updates/android.json`），以及在你点击“下载新版本”后从更新清单列出的 HTTPS 线路下载 APK。仅当系统只提供 `content://` 句柄时，文件才会复制到应用临时目录的 `themeshift-picked/` 缓存（含 128 MB 大小上限）；直接文件路径不会被复制。应用启动、替换选择、移除文件、转换结束或清理任务时会删除应用拥有的缓存副本。更新 APK 只保存在应用临时目录的 `themeshift-updates/` 中，通过 SHA-256 校验后才会交给系统安装器；重新检查更新或缓存失效时会被替换。
- 输出只保存在本机，直到你主动清理或卸载应用。
- 权限：release 包仅申请 `INTERNET`（用于 HTTPS 获取移植策略与更新清单）以及 AndroidX 自动生成的 `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`；不申请存储、相机、通讯录、安装应用等权限。`usesCleartextTraffic="false"`，策略与更新清单请求仅允许 HTTPS，更新安装包也通过 HTTPS 下载。调试包因 Flutter 工具需要同样带有 `INTERNET`。
- `mtztheme.com` 是第三方素材站点；更新安装包托管在 GitHub Release，并可通过更新清单里的 `gh-proxy.com`、`ghproxy.net` 镜像线路下载。客户端仅在你主动点击时通过系统浏览器打开素材站点或“改用浏览器下载”页面，不读取、不上传任何文件。安装 APK 需要你在系统安装器中确认；若系统尚未授权 ThemeShift 安装未知应用，会先打开对应的系统授权页。

## 构建与签名

环境：Flutter 3.44+（Dart 3.12）、Android SDK Platform 36、JDK 17+。在 `client/` 目录：

```powershell
flutter pub get
flutter build apk --release
```

产物位于 `build/app/outputs/flutter-apk/app-release.apk`。

### 路径包含中文时

Android Gradle Plugin 与 Dart AOT 快照器在 Windows 上对非 ASCII 路径存在限制。项目已加入 `android.overridePathCheck=true`，但 AOT 编译仍可能因中文工作区路径失败。此时可把 `client/` 复制到纯 ASCII 路径后构建，或直接使用仓库根目录脚本：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File scripts/build_android.ps1
```

脚本会复制到 ASCII 临时目录、构建 release APK，并按 `client/pubspec.yaml` 的版本号复制到 `dist/ThemeShift-Android-<版本>.apk`（当前为 `1.6.0`）。需要代理时可传入 `-ProxyUrl http://127.0.0.1:7890`。

### GitHub Actions 自动构建与发布

- [`.github/workflows/android-release.yml`](../.github/workflows/android-release.yml) 在推送到 `main`、推送 `v*` 标签或手动触发时运行：在 `windows-latest` 上安装 Flutter 3.44.0 与 Temurin JDK 21，执行 `dart analyze lib test tool`，并用 `scripts/build_android.ps1` 构建 release APK。构建产物上传为 Actions artifact，名称为 `ThemeShift-Android-<版本>`。
- 只有推送 `v*` 标签才会创建 GitHub Release 并更新更新清单：标签必须等于 `v` 加 `client/pubspec.yaml` 中的 `version`（如 `1.6.0+8` 对应 `v1.6.0`）。工作流会上传 APK、计算 SHA-256 与大小，并把版本、`gh-proxy.com` 主下载地址、`ghproxy.net` 与 GitHub Release 直连镜像地址、校验值、发布时间等写入 [`updates/android.json`](../updates/android.json) 后提交回 `main`。
- 发布步骤：先把 `client/pubspec.yaml` 的版本改为新版本（同时更新 `lib/core/models.dart` 中的 `ServiceCatalog.builtIn.version`），提交并推送到 `main`；再推送匹配的标签，例如：

  ```powershell
  git tag v1.6.0
  git push origin v1.6.0
  ```

  工作流完成后，`updates/android.json` 会出现在 `main` 上，`raw.githubusercontent.com` 主源与 jsDelivr 镜像随之更新；已安装的旧版本客户端无需重装即可检查到新版本。
- 应用更新清单格式、字段与发布说明见 [`updates/README.md`](../updates/README.md)。

### 签名说明

release 构建使用仓库内公开的调试证书 `android/app/debug.keystore`（别名 `androiddebugkey`，store/key 密码均为 `android`），本地脚本与 GitHub Actions 共用同一证书，因此任意一次构建的 APK 都可以覆盖安装其他构建，便于持续测试和通过更新清单升级。该证书是公开的非机密调试证书，**不能用于应用商店或正式分发**；需要正式签名时请生成自己的 keystore，并按 [Flutter 签名文档](https://docs.flutter.dev/deployment/android#sign-the-app) 修改 `android/app/build.gradle.kts` 中的 `signingConfigs.release`，不要把正式签名私钥提交到仓库。更换签名证书后，旧版用户需要卸载一次旧包再安装新包。

## 测试与验证

```powershell
cd client
dart analyze lib test tool
flutter test
```

- `test/converter_test.dart`：真实夹具端到端转换、边距、元数据覆盖、动态资源、目录回退、错误输入、确定性。
- `test/core_fixes_test.dart`：半透明图标缩放、文件选择流式缓存限额/失败清理，以及跨平台原子替换的文件语义。
- `test/controller_test.dart`：表单状态、离线转换流程、只分析、失败持久化、重启恢复、历史与清理。
- `test/strategy_sync_test.dart`：策略清单/文档校验、版本比较、镜像回退、最低应用版本限制、篡改拒绝、缓存读写与控制器启动/手动同步。
- `test/update_check_test.dart`：应用更新清单解析与字段校验、`apk_mirrors` 校验与去重、版本比较、清单镜像回退、错误提示，以及控制器检查更新与打开备用下载页面。
- `test/update_download_test.dart`：下载进度、镜像失败回退、大小与 SHA-256 校验失败、缓存复用、系统安装器三种结果与控制器下载/安装交互；包含使用本地自签 HTTPS 服务的真实 `HttpUpdateDownloader` 测试（校验失败线路会被跳过并继续下一线路）。
- `test/zip_safety_test.dart`：DOS ZIP 写入、路径/条目/压缩比/加密检查，以及中央目录 ZIP64 大小与偏移解析。
- `test/widget_test.dart`：单页移植流程、360×800 小屏无溢出、关于面板、运行/失败状态，以及设置页的策略同步、应用内更新下载进度与系统安装器交互。
- `test/golden_test.dart`：390×844@2x 截图回归；仅在 Windows 且存在微软雅黑（`msyh.ttc`，回退 `simhei.ttf`）/ Material 图标字体时运行，其他环境自动跳过。测试把系统字体注册到 Forui 的默认字体族、并从 `forui_assets` 加载图标字体，应用本身仍使用未经修改的内置主题。截图输出到 `docs/screenshots/mobile-*.png`。

此外已用 Python 的 `zipfile` + Pillow 对 Dart 引擎输出做过独立复核，并与 Python `MigrationService` 对同一夹具的映射统计、产物条目、图标边界、预览图尺寸和自检结果对照一致。

## 本地转换引擎

```
lib/
├── main.dart                     应用入口：加载内置映射与策略同步服务、创建控制器
├── app.dart                      Forui 中性主题、MaterialApp 与启动页
├── core/
│   ├── converter.dart            本地转换主流程、MTZ 读取、HONOR 写入、回读自检
│   ├── mapping.dart              包名/动态资源映射（JSON 驱动）
│   ├── strategy_sync.dart        云端策略清单、校验、缓存与 HTTPS 下载
│   ├── update_check.dart         应用更新清单解析、版本比较与 HTTPS 读取
│   ├── update_download.dart      更新 APK 多线路下载、进度、大小与 SHA-256 校验
│   ├── imaging.dart              有界解码、图标归一化、预览网格
│   ├── zip_safety.dart           有界 ZIP 读取与 DOS 兼容 ZIP 写入
│   ├── models.dart               数据模型与平台能力
│   ├── naming.dart               文件名清理与 Windows 设备名保护
│   ├── conversion_runner.dart    isolate 后台执行
│   ├── file_gateway.dart         文件选择、应用存储、系统分享、外部链接与系统安装器
│   └── theme_shift_controller.dart  离线状态机、策略同步、任务持久化、历史记录
└── ui/                           移植、任务、设置与 Forui 布局组件
```

### 处理流程

1. **读取**：校验输入大小/扩展名/ZIP 签名；预检外层与 `icons` 内层 ZIP；解析 `description.xml` 元数据；收集 `res/drawable*` 静态图标与 `dynamic_icons` 资源（支持 `icons` 内层包或 `icons/` 目录，以及非标准目录回退扫描）。
2. **映射**：优先使用校验通过的云端缓存策略，否则使用内置 `assets/mappings/xiaomi_to_honor.json`；按策略做有向系统应用映射、第三方直通、跳过未匹配系统项，并按登记表转换动态资源；同一源图标可映射到多个目标包。
3. **归一化**：有界解码 PNG；按最长边等比缩小到内容区（不放大）；小倍率使用三次插值，超过 3.5 倍缩小使用区域平均；含透明通道的图标先预乘 alpha、缩放后再还原直通 alpha，避免把透明像素里的隐藏 RGB 混入边缘形成暗边；最后在透明 192×192 画布上居中叠加。
4. **写出**：生成 `description.xml`（UTF-8 无 BOM、LF）、内层 `icons` ZIP、四张 JPEG 预览（510×345、640×640、1080×2160×2）、外层 `.hnt`；ZIP 使用固定时间戳、MS-DOS 来源与 DOS 属性，父目录显式写入。导出的 `.hnt` 与 `.txt` 文件名使用纯 ASCII 的标题片段与英文后缀，避免系统分享面板或外部应用无法处理中文文件名。
5. **自检**：重新打开产物，校验内层 PNG 画布/安全区、预览图尺寸、描述文件格式与 `extraContentFlag`、外层与内层 ZIP 条目的实际 DOS 属性；缺少 `icons` 也判定失败；不通过则不发布输出。
6. **持久化**：主题包与映射报告先写入暂存目录，预检目标后备份旧文件，再分别用 rename 替换；失败会尽力恢复备份并清理暂存目录。`last_job.json` 与 `history/<id>.json` 也通过临时文件加替换写入。注意发布的是两个文件，各自原子替换，**不是主题与报告的整体事务**；平台拒绝覆盖已有文件时，Windows 上会先用备份文件移开旧目标再替换。清理时删除对应任务目录。

### 与 Python 核心的差异

Dart 引擎是独立移植，产物结构、包名映射、统计、安全区边界与自检项目与 Python 核心对齐，但**不是逐字节相同**：

- 图像重采样使用 `package:image` 的三次插值/区域平均，对应 Python Pillow 的 Lanczos/BOX；JPEG 编码器也不同，预览图像素与文件大小会有差异。
- Dart 端解压总量上限为 512 MiB（Python Web 为每层 1 GiB）；单个输入文件上限仍为 128 MiB。
- `description.xml` 支持 UTF-8（含 BOM）、UTF-16 LE/BE 与 Latin-1 回退；未内置 GB18030 转码。极少数旧主题若用 GBK 编码的描述文件，元数据可能无法正确读取。
- 客户端不提供 CLI 的 `--packages`、`--modules` 与任意路径输出；只暴露移动端需要的图标边距、元数据、只分析与清理/分享能力。
- 仅保留最近一个当前任务与 5 个成功历史任务，不实现服务端多任务队列或过期清理。
- 图标缩放、文件缓存与输出发布能防止常见失败下的半成品；但磁盘损坏、备份清理失败或同一目录被外部程序并发修改时，仍可能留下备份/临时文件，需要手动检查释放空间。

### 已知限制

- 只支持 `Xiaomi / MIUI .mtz → HONOR .hnt` 的图标方向；反向与其他品牌尚未实现。
- 不迁移壁纸、锁屏、字体、状态栏或系统 UI；动态图标只转换登记表中的资源，不保证动态行为等价。
- 输出通过系统分享面板导出，不会自动写入公共 `Downloads` 目录（Android 分区存储下由用户选择保存位置）。
- release 包只申请 `INTERNET` 权限用于 HTTPS 同步移植策略、读取应用更新清单与在你确认后下载更新安装包；若网络不可用，会继续使用本地缓存或内置策略，主题转换不依赖网络。应用更新仅做手动检查，下载与安装需用户逐次点击并通过系统安装器确认；首次安装未知来源应用还需在系统设置中授权。单条下载线路失败会继续尝试下一线路，全部失败时仍可“改用浏览器下载”。

## 免责声明

ThemeShift 是非官方工具，与小米、荣耀无隶属关系；相关商标归各自权利人。仓库不附带主题美术素材。使用、分发移植后的主题前，请自行确认原始素材授权。

## License

[MIT](../LICENSE)

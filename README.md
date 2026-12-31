# ThemeShift / 主题移植

把**小米（MIUI）`.mtz` 主题中的图标**转换为**荣耀（HONOR）`.hnt` 图标包**，同时生成一份 `.txt` 包名映射报告。

[下载 Android APK](https://github.com/mocehu/themeshift/releases/latest) · [电脑端安装](#电脑端安装) · [界面预览](#界面预览) · [常见问题](#常见问题) · [English](#english)

目前仅支持**小米 → 荣耀**。可以移植静态图标和已登记的动态图标资源，暂不支持反向转换、其他品牌、壁纸、锁屏、字体或系统界面。

| 使用方式 | 适合的场景 | 如何保存结果 |
| --- | --- | --- |
| [Android 客户端](#android-客户端) | 在手机上离线转换，无需电脑 | 通过系统分享面板另存 |
| [本地 Web 工作台](#本地-web-工作台) | 在浏览器里拖入文件、预览图标边距 | 分别下载主题包和报告 |
| [命令行](#命令行) | 写脚本、筛选目标包名或指定输出路径 | 默认写入当前目录下的 `outputs/` |

准备一个含静态图标的原始 `.mtz` 文件，无需解压。首次试用可以[下载合成示例 demo.mtz](https://raw.githubusercontent.com/mocehu/themeshift/main/client/test/fixtures/demo.mtz)，也可以直接使用[源码中的示例文件](client/test/fixtures/demo.mtz)。

## Android 客户端

1. 在 [GitHub Releases](https://github.com/mocehu/themeshift/releases/latest) 的 **Assets** 中下载 `ThemeShift-Android-<版本>.apk`，在 Android 7.0 或更高版本上安装。
2. 打开 **移植 → 选择文件**，选中 `.mtz`（最大 128 MiB）。可在 **图标与输出** 调整边距，在 **主题信息** 修改名称和作者。
3. 点 **开始移植**。自检通过后，在 **任务** 页点 **分享 / 另存主题包** 或 **分享 / 另存报告**。应用只保留最近 5 个成功的历史任务，请及时另存。

转换在手机上完成，主题文件不会上传。应用启动时通过 HTTPS 同步[包名映射策略](strategy/manifest.json)，断网时使用缓存或内置规则。新策略对下一次任务生效。

在 **设置 → 应用更新** 中手动检查新版本。应用内下载会校验 APK 大小和 SHA-256，安装需在 Android 系统提示中确认。侧载包使用[公开的调试证书](client/README.md#签名说明)签名，请从项目发布页获取。详见[客户端权限说明](client/README.md#本地数据与隐私)。

## 电脑端安装

准备 **Python 3.10+**（含 `pip` 和 `venv`）。[下载源码 ZIP](https://github.com/mocehu/themeshift/archive/refs/heads/main.zip) 并解压，进入包含 `pyproject.toml` 的目录。也可以用 Git 获取源码。

```bash
git clone https://github.com/mocehu/themeshift.git
cd themeshift
```

建议先创建并激活虚拟环境，再选择 Web 或命令行。

| 系统 | 创建环境 | 激活环境 |
| --- | --- | --- |
| Windows PowerShell | `py -m venv .venv` | `.\.venv\Scripts\Activate.ps1` |
| macOS / Linux | `python3 -m venv .venv` | `source .venv/bin/activate` |

如果 PowerShell 禁止运行激活脚本，可跳过激活。安装时用 `.\.venv\Scripts\python.exe -m pip`，运行时用 `.\.venv\Scripts\python.exe -m themeshift`。

### 本地 Web 工作台

在[项目根目录](#电脑端安装)运行以下命令。Web 安装包含命令行工具，无需 Node.js 或数据库。

```bash
python -m pip install ".[web]"
python -m themeshift serve
```

打开 **<http://127.0.0.1:8765>**，保持终端运行。

1. **文件与方向** — 拖入 `.mtz`，确认小米 → 荣耀。默认单个文件最大 128 MiB。
2. **图标设置** — 保留默认值或调整边距、主题信息，点 **开始移植**。
3. **任务结果** — 查看自检结果和警告，分别点 **下载主题包** 和 **下载映射报告**。

结果默认保留 **1 小时**，重启服务后原下载链接失效。下载完成后可按 `Ctrl+C` 停止服务。

> 浏览器只将文件发送到当前运行的服务。服务默认只监听本机，没有账户鉴权，请勿直接暴露到公网。端口、上传限制和 API 用法见 [Web 工作台文档](docs/web.md)。

### 命令行

在[项目根目录](#电脑端安装)安装命令行工具，再转换仓库自带的示例。已安装 Web 工作台时可跳过第一行。

```bash
python -m pip install .
python -m themeshift client/test/fixtures/demo.mtz
```

使用当前内置映射，示例会生成 **13 个静态图标和 2 项动态资源**。自检通过后，你会在 `outputs/` 中看到两个文件。

```text
outputs/
├── 晨光图标_荣耀图标移植.hnt
└── 晨光图标_荣耀图标移植_荣耀图标包名映射.txt
```

`themeshift` 与 `python -m themeshift` 等价。把下面的 `theme.mtz` 换成自己的文件路径，路径含空格时加引号。重复转换会替换同名文件，保留多个版本时请用 `-o` 指定不同的输出文件名。

```bash
# 查看主题名称、作者、静态图标数和动态资源数
themeshift inspect theme.mtz

# 先查看映射统计和警告，不生成文件
themeshift migrate theme.mtz --dry-run

# 使用默认设置转换，等价于 themeshift migrate theme.mtz
themeshift theme.mtz

# 修改主题名称，增加留白，指定输出文件名
themeshift migrate theme.mtz --name "晨光" --icon-margin 16 -o outputs/compact.hnt

# 只移植静态图标，按清单筛选系统应用，第三方应用仍保留原包名
themeshift migrate theme.mtz --modules icons --packages examples/package-list.json -o outputs/static.hnt
```

<details>
<summary>命令参考、Excel 包名清单与退出码</summary>

运行 `themeshift platforms` 查看可用方向和模块，运行 `themeshift migrate --help` 查看全部移植参数。

| `migrate` 参数 | 用途 |
| --- | --- |
| `-f, --from` / `-t, --to` | 默认按扩展名识别来源，目标默认为 `honor` |
| `--name` / `--name-en` | 覆盖中文名、英文名 |
| `--author` / `--version-number` | 覆盖设计师和版本号 |
| `--brief` / `--brief-en` | 覆盖中文简介、英文简介 |
| `--icon-margin` | 设置每侧边距，取 0–72 的整数，默认 10 px |
| `--modules` | 默认包含 `icons` 和 `dynamic_icons`，只要静态图标时用 `--modules icons` |
| `--packages` | 按目标包名筛选系统应用和动态资源，支持 [JSON 示例](examples/package-list.json) 和 Excel |
| `-o, --out` | 指定 `.hnt` 文件路径，报告随主题包保存在同一目录 |
| `--dry-run` | 仅分析映射，不打包、不执行输出自检 |
| `--workdir` / `--keep-work` | 在指定父目录下创建并保留独立工作目录，或保留自动创建的临时目录 |
| `--data-dir` | 用可信的外部平台数据目录整体替换内置目录，也可设置 `THEMESHIFT_DATA` |
| `-q, --quiet` / `--debug` | 仅输出警告和错误，或开启调试日志 |

使用 `.xlsx` 清单前运行 `python -m pip install ".[xlsx]"`，在首行用“包名”标记目标包名列。需要同时安装 Web 和 Excel 支持时，运行 `python -m pip install ".[web,xlsx]"`。

成功时退出码为 `0`。常见错误码有 `2`（参数或路径）、`3`（源主题格式）、`4`（配置或映射）和 `5`（输出自检失败）。自检失败不会替换已有产物。

</details>

## 如何看转换结果

- **主题包 `.hnt`** 内含 `description.xml`、`icons` 压缩包和 4 张 JPEG 预览图。打包后会重新打开文件，检查图标画布与边距、预览图尺寸、描述文件和 ZIP 属性。
- **映射报告 `.txt`** 记录系统应用包名的对应关系、保留的第三方应用数量、动态资源映射和警告。

用 `demo.mtz` 可以看到两种[系统应用映射](src/themeshift/data/mappings/xiaomi_to_honor.json)。

| 应用 | 匹配规则 | 示例结果 |
| --- | --- | --- |
| 浏览器 | 多个候选图标按顺序取第一个 | `com.android.browser` 和 `com.miui.browser` 都存在，选用前者生成 `com.honor.browser` |
| 音乐 | 同一个图标可用于多个目标包 | `com.miui.player` 同时生成 `com.hihonor.music` 和 `com.hihonor.cloudmusic` 两个图标 |

第三方应用保留原包名。动态图标只迁移已登记的资源，日历、时钟、天气等在目标系统上的动态效果可能不同。

## 常见问题

**图标太小或太贴边，怎么调整？**

在 Android 或 Web 调整 **图标边距**，命令行用 `--icon-margin`，范围均为 0–72 px。图标太小时可以减小边距，太贴边时则增大边距。

荣耀画布固定为 192 × 192 px。默认每侧留 10 px，内容区为 172 × 172 px。增大到 16 px 后，内容区缩为 160 × 160 px。小图不会放大，所有图标都保持原始比例并居中。详见[荣耀图标规范](docs/honor-icon-spec.md)。

**为什么自检通过了，还有“缺失目标”或“已跳过”？**

这项统计表示有多少个目标系统应用没找到对应的源图标。已有图标仍可正常打包并通过自检。在报告中搜索 `(skip)` 可以查看具体包名。

**提示“没有可输出的图标”怎么办？**

打包至少需要一个匹配成功或保留原包名的静态图标。先用 `themeshift inspect theme.mtz` 查看静态图标数。若为 0，请检查源主题的 `icons` 包或目录中是否有 PNG 图标。若设置了 `--packages`，可以去掉该参数重试。

**分析成功后，为什么没有文件？**

分析模式返回映射统计和警告，跳过图像处理、打包和输出自检。取消勾选 **只分析，不生成主题包** 或去掉 `--dry-run` 后重新移植，即可生成主题包和映射报告。

## 界面预览

| Android · 选择主题 | 调整图标边距 | 自检与导出 |
| --- | --- | --- |
| ![选中文件后确认移植方向](docs/screenshots/mobile-workbench-selected.png) | ![图标边距和只分析选项](docs/screenshots/mobile-workbench-options.png) | ![查看转换结果并分享主题包](docs/screenshots/mobile-task-result.png) |

<details>
<summary>查看 Web 工作台截图</summary>

| 文件与方向 | 图标设置 |
| --- | --- |
| ![拖入源主题并选择移植方向](docs/screenshots/web-upload.png) | ![图标边距预览和主题信息](docs/screenshots/web-settings.png) |

![任务结果、自检和下载入口](docs/screenshots/web-result.png)

[查看手机浏览器布局](docs/screenshots/web-mobile.png)

</details>

截图使用合成测试素材。更多手机端界面见 [Android 客户端文档](client/README.md#界面预览)。

## 开发与贡献

CLI 与 Web 共用 Python [转换服务](src/themeshift/service.py)。Android 使用独立的 Dart 引擎，图像缩放和 JPEG 编码方式有差异，输出文件可能大小不同。

在[虚拟环境](#电脑端安装)中使用可编辑安装，修改 Python 源码后重启 Web 服务即可生效。

```bash
python -m pip install -e ".[web,dev,xlsx]"
python run_tests.py
ruff check src tests scripts
```

若要复现 [Python CI](.github/workflows/ci.yml) 的其他检查，可用 `node --check src/themeshift/web/static/app.js` 检查前端脚本语法，用 `python -m build` 构建发行包。

| 任务 | 参考文档 |
| --- | --- |
| 补充包名映射、提交改动 | [贡献指南](CONTRIBUTING.md) · [更新日志](CHANGELOG.md) |
| 添加平台或模块 | [架构说明](docs/architecture.md) · [扩展指南](docs/adding-a-platform.md) |
| 调用 API、验证 Web 界面 | [Web 工作台、API 与部署](docs/web.md) |
| 构建 Android 应用、更新映射 | [构建与签名](client/README.md#构建与签名) · [云端移植策略](client/README.md#云端移植策略) |
| 发布 Android 版本 | [发布工作流](.github/workflows/android-release.yml) · [更新清单](updates/README.md) |
| 报告安全问题 | [安全策略](SECURITY.md) |

## 许可与素材

代码采用 [MIT 许可证](LICENSE)。ThemeShift 是非官方工具，与小米、荣耀无隶属关系，相关商标归各自权利人所有。仓库提供合成测试样例。移植或分发第三方主题前，请确认已获得原始素材的相应授权。

## English

ThemeShift converts **Xiaomi / MIUI `.mtz` icons into HONOR `.hnt` icon packs** and produces a text report of package mappings. It supports static icons and selected dynamic assets. Reverse conversion, other brands, wallpapers, lock screens, fonts and system UI are unsupported.

- **Android 7.0+** — [Download the APK](https://github.com/mocehu/themeshift/releases/latest). Conversion runs on the device. The app checks for mapping updates at launch and works offline with cached or bundled rules. Use the system share sheet to save the results.
- **Desktop** — [Download the source ZIP](https://github.com/mocehu/themeshift/archive/refs/heads/main.zip), extract it and open a terminal in the directory containing `pyproject.toml`. Activate a Python 3.10+ virtual environment. The Web installation includes the CLI.

```bash
python -m pip install ".[web]"
python -m themeshift client/test/fixtures/demo.mtz
python -m themeshift serve
```

The sample writes a verified `.hnt` file and a `.txt` report to `outputs/`. Open <http://127.0.0.1:8765> to use the local Web interface. Web downloads expire after one hour by default or when the server stops. Keep this single-user service local.

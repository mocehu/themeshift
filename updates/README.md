# Android 应用更新清单

`android.json` 由 GitHub Actions 的 [Android Release](../.github/workflows/android-release.yml)
工作流在推送 `v*` 标签后自动生成并提交，不要手动编辑。

应用内“平台能力 → 应用更新”会通过 HTTPS 读取以下地址（前者为主源，后者为镜像）：

- <https://raw.githubusercontent.com/mocehu/themeshift/main/updates/android.json>
- <https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/updates/android.json>

清单字段：

| 字段 | 说明 |
| --- | --- |
| `schema` | 清单格式版本，当前为 `1` |
| `platform` | 固定为 `android` |
| `version` | 应用版本号，需与 `client/pubspec.yaml` 的 `version` 一致 |
| `version_code` | Android 构建编号，对应 `version+x` 中的 `x` |
| `apk_url` | GitHub Release 中安装包的 HTTPS 地址 |
| `sha256` | 安装包 SHA-256（小写十六进制） |
| `size` | 安装包字节数 |
| `published_at` | 发布时间（UTC，ISO 8601） |
| `notes` | 版本说明 |

发布流程：

1. 更新 `client/pubspec.yaml` 的版本号（例如 `1.4.0+5`）并提交到 `main`。
2. 推送匹配的标签：`git tag v1.4.0 && git push origin v1.4.0`。
3. 工作流构建 APK、上传构建产物、创建 GitHub Release，并把清单提交回 `main`。

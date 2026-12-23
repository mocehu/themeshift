# Android 应用更新清单

`android.json` 由 GitHub Actions 的 [Android Release](../.github/workflows/android-release.yml)
工作流在推送 `v*` 标签后自动生成并提交，不要手动编辑。

应用内“设置 → 应用更新”会通过 HTTPS 读取以下地址（前者为主源，后者为镜像）：

- <https://raw.githubusercontent.com/mocehu/themeshift/main/updates/android.json>
- <https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/updates/android.json>

jsDelivr 的分支地址有 CDN 缓存。发布工作流在提交新清单后会主动刷新该地址的缓存，
确保主源不可用时镜像也尽快返回新版本；缓存刷新短暂失败不会影响已经完成的发布和主源。

清单字段：

| 字段 | 说明 |
| --- | --- |
| `schema` | 清单格式版本，当前为 `1` |
| `platform` | 固定为 `android` |
| `version` | 应用版本号，需与 `client/pubspec.yaml` 的 `version` 一致 |
| `version_code` | Android 构建编号，对应 `version+x` 中的 `x` |
| `apk_url` | 主下载线路的 HTTPS 地址（当前为 `gh-proxy.com` 的 Release 镜像） |
| `apk_mirrors` | 可选备用下载线路（当前为 `ghproxy.net` 镜像与 GitHub Release 直连）；客户端按 `apk_url` 后接 `apk_mirrors` 的顺序逐条回退 |
| `sha256` | 安装包 SHA-256（小写十六进制） |
| `size` | 安装包字节数 |
| `published_at` | 发布时间（UTC，ISO 8601） |
| `notes` | 版本说明 |

客户端的“下载新版本”会按顺序尝试 `apk_url` 与 `apk_mirrors` 中的 HTTPS 地址，所有线路都使用同一份 `sha256` 与 `size` 校验；只有校验通过的安装包才会交给 Android 系统安装器。若全部线路失败，界面仍提供“改用浏览器下载”入口。

发布流程：

1. 更新 `client/pubspec.yaml` 的版本号（例如 `1.6.0+8`）并提交到 `main`。
2. 推送匹配的标签：`git tag v1.6.0 && git push origin v1.6.0`。
3. 工作流构建 APK、上传构建产物、创建 GitHub Release，并把清单提交回 `main`。

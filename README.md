# OnlyPaste

一个纯本地、无网络的 iOS 自定义键盘：把复制过的文字留存为历史，点一条即可上屏，并自动切回你原来的键盘。支持把常用条目收藏到独立收藏夹长期保存。

它刻意做成**贴近系统键盘手感**的粘贴工具：地球仪切过来 → 点条目 → 自动返回，整条链路只有两步，和原生 Emoji 面板一样顺手，但可选范围是 200 条历史 + 收藏，而不是系统剪贴板的单条内容。

## 特性

- **剪切板历史**：键盘打开时自动收录当前纯文本剪贴板，按内容去重，最多保留 200 条。
- **点按上屏**：点任意一条立即插入输入框，随后自动切回上一个键盘（可在工具栏锁定以连续粘贴）。
- **收藏夹**：左滑历史条目点星标即可长期收藏，不受 200 条上限影响；星标按钮在「全部历史 / 收藏夹」间切换。已收藏条目不会重复出现星标按钮。
- **接近原生的手感**：遵循系统按键音开关、点击/删除带触感反馈、支持深浅色模式、竖屏/横屏自适应高度。
- **隐私优先**：纯本地存储，不联网、无埋点、不使用 App Group。数据只存在于键盘扩展自己的沙盒中。
- **零依赖**：只用系统框架（UIKit / SwiftUI / Foundation），无第三方库。

## 键盘用法

1. 安装后前往 **设置 → 通用 → 键盘 → 键盘 → 添加新键盘**，添加 OnlyPaste。
2. 点进 OnlyPaste，开启 **「允许完全访问」**。
3. 在其他 App 复制文字，回到输入框并切换到 OnlyPaste，当前剪贴板会自动收录。
4. 点列表中的记录即可上屏并自动返回原键盘；向左滑动可对条目操作。

顶部工具栏三个按钮：

| 按钮 | 作用 |
|---|---|
| 🔒 锁形 | 锁定键盘：锁定后上屏不再自动切走，方便连续粘贴多条 |
| ⭐ 星标 | 在「全部历史」与「收藏夹」之间切换；收藏夹内为实心黄色星 |
| 换行 | 插入一个换行符 |

左滑操作：

- **全部历史**：点黄色星标加入收藏（按内容去重）；点红色垃圾桶删除历史。
- **收藏夹**：点红色垃圾桶将该条从收藏夹移除（不影响历史记录）。

每次切回键盘都会回到「全部历史」，保证快速粘贴流程不被打断；列表为空时有对应操作提示。

## 编译

需要 **macOS + Xcode 26 或更高版本**（部署目标 iOS 26.0，Swift 5）。

```bash
git clone https://github.com/ying-zi/OnlyPaste.git
cd OnlyPaste
open OnlyPaste.xcodeproj
```

选择 `OnlyPaste` scheme 和目标设备后即可构建。默认 Bundle ID：

- 主 App：`ltd.lone.OnlyPaste`
- 键盘扩展：`ltd.lone.OnlyPaste.keyboard`

用自己的开发团队签名时，可在两个 Target 的 *Signing & Capabilities* 中设置一对**具有前缀关系**的 Bundle ID（扩展 ID 必须以主 App ID + `.` 开头）。项目不使用 App Group。

## Release 与安装

GitHub Actions 会在推送 `v*` 标签时导出**未签名 IPA** 并发布到 Releases。

由于本项目带键盘扩展，需要「主 App + 扩展」两个 Bundle ID，普通超级签的精确 App ID 描述文件无法同时授权二者，因此 Release 提供未签名 IPA，请自行用 **免费 Apple ID + 轻松签 / SideStore** 在手机上签名安装：

- 签名时保持两个 Bundle ID 的前缀关系，**不要**改成同一个。
- 安装后按上文「键盘用法」添加键盘并开启「允许完全访问」。

## iOS 限制与隐私

- 读取系统剪贴板需要用户开启「允许完全访问」。
- iOS 不向第三方键盘提供后台读取剪贴板或完整历史剪贴板的能力。本应用只在键盘可见时收录当前剪贴板，安装前未收录过的内容无法找回。
- 仅收录纯文本，不支持直接插入图片。
- 数据存储在键盘扩展自己的容器中，不联网、不使用 App Group。卸载应用会删除本地数据。

## 技术架构

| 目录 | 说明 |
|---|---|
| `OnlyPaste/` | 主 App：SwiftUI 启用引导页，不保存数据 |
| `OnlyPaste/Shared/` | `Models.swift` 数据模型 + `SharedStore.swift` 本地存储单例 |
| `OnlyPasteKeyboard/` | `KeyboardViewController.swift`：UIKit 键盘扩展，核心交互 |
| `.github/workflows/` | `build.yml` 编译验证、`release.yml` 构建并发布未签名 IPA |

数据流：键盘出现时从 `appdata.json` 加载 `AppData`（`history` + `favorites`）→ 捕获系统剪贴板追加到历史 → 用户操作（上屏 / 收藏 / 删除）→ 原子写回 JSON。存储层对旧版 JSON 做兼容解码，缺失字段补默认值，避免升级丢数据。

## GitHub Actions

- `build.yml`：push / pull request 时做模拟器编译验证。
- `release.yml`：推送 `v*` 标签后构建并发布未签名 IPA（也支持 `workflow_dispatch` 手动触发）。

## 协议

本项目基于 [MIT License](LICENSE) 开源，可自由使用、修改与分发。

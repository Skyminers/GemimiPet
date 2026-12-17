<p align="center">
  <img src="docs/banner.png" alt="Gemimi — GemimiPet for macOS" width="880" />
</p>

<h1 align="center">GemimiPet</h1>

<p align="center">
  基于 <b>Swift + Metal</b> 原生开发的 macOS 桌面打字伴侣 <b>Gemimi</b>，也是你的 <b>Antigravity</b> 多会话状态守望者。
</p>

<p align="center">
  <a href="https://github.com/Skyminers/GemimiPet/actions/workflows/ci-and-release.yml"><img src="https://github.com/Skyminers/GemimiPet/actions/workflows/ci-and-release.yml/badge.svg" alt="CI & Release" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-4B3F8C" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138" alt="Swift 5.9+" />
  <img src="https://img.shields.io/badge/Renderer-Metal%2060--120fps-7A5AF8" alt="Metal 60-120fps" />
  <img src="https://img.shields.io/badge/License-MIT-34A853" alt="MIT License" />
</p>

---

**Gemimi** 是一只克制、纯粹、零数值负担的 macOS 桌面陪伴挂件。没有金币、没有商店、没有饥饿条——她安静地常驻在屏幕角落，实时呼应你的每一次物理键盘敲击，并在后台为你守望 **Antigravity** 的思考、查阅、编码与子 Agent 进度。

## 核心特性

- **60–120fps Metal 类 Live2D 渲染 · 3D 立体猫耳 · 16 态软萌表情**
  - **16 态自然表情 + 瞳孔联动眨眼**：内置日常大圆眼、温柔浅笑、呆萌思考、软萌打哈欠、嘴馋舔嘴、呆萌惊叹、弯眼开心笑、俏皮眨眼、亮晶晶自豪、好奇盯屏、害羞脸红、宁静闭眼、软糯鼓脸及 3 种实时参数微表情；上眼皮下垂与眨眼时瞳孔高光同步自然下沉，全程零半透明重影。
  - **3D 立体灵动猫耳**：耳根藏于发丝后零缝隙；鼠标轻扫耳尖外沿即触发真猫式「3D 折耳下探 → 65ms 欻地弹回 → 轻巧 `duang~` 两下」单耳忽闪；支持倾听立耳与害羞/犯困时的可爱飞机耳。
  - **18 节等长骨骼链猫尾 & 昼夜拿铁杯**：猫尾柔顺摆动不形变，桌角星芒拉花拿铁杯飘起程序化热气，深夜自动切换舒缓洋甘菊茶氛围。

- **Antigravity 开箱即连 · 3D 全息查阅屏 · 多会话守望**
  - **零配置自动接入**：首次启动 **GemimiPet.app** 时，自动在 `~/.gemini/config/plugins/gemimi-pet` 部署并保持更新全局联动插件（[`integrations/antigravity/gemimi-pet`](integrations/antigravity/gemimi-pet)），支持 **`键盘` / `AI` / `双端`** 三档模式一键切换。
  - **3D 等轴全息屏 & 非重复微动作**：AI 查阅文件与推理时，Gemimi 眼前展开与键盘同透视角的 3D 半透明全息屏幕（代码行与眼球扫视联动），编码时自然串联歪头沉思、变速连打、敲错改写与完工欢呼，同时追踪多工作区目标与子 Agent 动态。

- **5×14 逐键星光同源映射（Apple Silicon + Intel 通用）**
  - 基于 macOS `IOHIDManager` + 去重 `CGEventTap` 双通道融合，覆盖内置/外接机械键盘、蓝牙键盘、安全输入与通用控制（Universal Control）。
  - 5 行 × 14 列等轴键帽定位，**按下哪颗键就点亮哪颗键帽并从同一中心升起星光**，搭配等轴空格光带与回车三连星尘；左右手独立敲击、高频防抽搐。

- **极简原生控制与低能耗桌面体验**
  - **极简 `Gemimi` 控制面板**：原生适配浅色/深色毛玻璃，轻量呈现今日敲击与 AI 完工计数，支持 **70%–135% 无级缩放**、常规/穿透双透明度独立调节、原生开机自启与多显示器防丢归位。
  - **无焦点悬浮与温柔穿透**：采用 `NSPanel`（`.nonactivatingPanel`），点击互动绝不抢夺编辑器焦点；支持分部位触觉交互（摸头顶 / 挠下巴 / 戳脸颊 / 碰尾尖）、拖入日志/JSON/文件净化投喂、穿透模式下**按住 `Option (⌥)` 临时互动**（穿透状态下频繁点摸时概率轻声提醒）。
  - **低能耗 & 100% 离线零网络**：ProMotion 60/120fps 智能帧率调度，稳态空载 CPU 极低；纯本地运行零网络请求，按键监听模块（[`GlobalTypingMonitor.swift`](Sources/GemimiPet/Services/GlobalTypingMonitor.swift)）绝不记录、存储或上传任何按键内容。

---

## 下载与安装

### 1. 直接安装（推荐）

1. 前往 [**Releases**](https://github.com/Skyminers/GemimiPet/releases) 下载最新版本的 `GemimiPet-v*-macOS-universal.dmg`（或 `.zip`）。
2. 双击打开 `.dmg`，将 **GemimiPet.app** 拖入 `Applications（应用程序）`。
3. **首次打开未公证开源包提示**：如提示“无法验证开发者”或“已损坏”，在终端执行一次移除隔离属性命令即可：
   ```bash
   xattr -cr /Applications/GemimiPet.app
   open /Applications/GemimiPet.app
   ```

### 2. 开启键盘感应 & Antigravity 自动接入

1. **Antigravity 自动接入**：启动一次 **GemimiPet.app** 即可自动部署全局插件至 `~/.gemini/config/plugins/gemimi-pet`，无需重启 Antigravity。
2. **开启键盘感应**：点击 Gemimi 下方的 **「开启键盘感应」** 胶囊，在 **系统设置 → 隐私与安全性 → 输入监控** 中打开 **Gemimi** 开关，随后点击重启图标生效。

---

## 日常交互指南

| 操作 | 效果 |
| :--- | :--- |
| **任意软件敲击键盘** | 左右手独立敲击迷你键盘，对应键帽柔光亮起并飘散四角星尘 |
| **Antigravity 运行中** | 顶部状态胶囊同步工作区目标与子 Agent，展开 3D 全息查阅屏，完工星光欢呼 |
| **点拿铁杯 / 摸不同部位** | 点杯惬意品茶；碰尾尖甩尾惊叹，挠下巴闭眼呼噜，戳脸颊歪头脸红，连戳 4 下软糯鼓脸 |
| **轻扫耳尖“聪明毛”** | 鼠标靠近耳尖外沿，单耳 3D 折耳下探并 65ms 欻地弹回 `duang~duang~` |
| **拖入文件 / 报错 / JSON** | 拖到 Gemimi 身上松手，一键净化剪贴板或生成 Antigravity 诊断提示词 |
| **按住 `Option (⌥)` 临时互动** | 穿透模式下随时按住 `Option` 即可临时摸猫、拖拽或右键，松开自动恢复穿透 |
| **顶部菜单栏 `✦`** | 左键打开极简 **Gemimi** 控制面板，右键快速切换模式、透明度或鼠标穿透 |

---

## 源码构建与发布

### 环境要求
- macOS 14.0 (Sonoma) 或更高版本
- Xcode 15.0+ 或 Swift 5.9+ Command Line Tools

### 常用开发命令

```bash
# 运行全部单元测试（纹理、键区映射、交互状态机、UI 网格与 Metal 管线）
make test

# 编译 Release 并组装本地 dist/GemimiPet.app（自动生成 AppIcon.icns）
make app

# 编译并直接启动
make run
```

> 本地覆盖编译 `.app` 后若系统「输入监控」仍缓存旧签名，可执行 `tccutil reset All com.skyminer.GemimiPet` 重置后再重新授权。

### 本地构建 Universal 发行包

```bash
# 默认构建 Apple Silicon + Intel 双架构通用包（版本号读取 VERSION）
make release
# 或指定版本：UNIVERSAL=1 ./scripts/release.sh 1.5.2
```

产出目录 `dist/`：

```text
dist/
├── GemimiPet.app                                 # 双架构通用应用包 (arm64 + x86_64)
├── GemimiPet-v1.5.2-macOS-universal.dmg          # 拖拽安装镜像
├── GemimiPet-v1.5.2-macOS-universal.zip          # 归档压缩包
└── SHA256SUMS.txt                                # SHA-256 完整性校验清单
```

如需使用 Apple Developer 证书签名与公证：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notarytool-keychain-profile" \
UNIVERSAL=1 ./scripts/release.sh 1.5.2
```

### GitHub Actions 自动化 CI & 发版

[`.github/workflows/ci-and-release.yml`](.github/workflows/ci-and-release.yml) 在 `macos-15` 环境自动执行：
- **推送 / PR**：自动运行 `swift test`。
- **推送 `v*` 标签**：自动测试、构建 Universal 双架构 `.dmg` / `.zip` 与 `SHA256SUMS.txt`，并发布至 GitHub Releases。

---

## 目录结构

```text
.
├── Package.swift                 # SwiftPM 工程清单
├── VERSION                       # 当前发行版本号
├── Makefile                      # 开发与发布快捷入口
├── assets/
│   └── AppIconArtwork.png        # Gemimi 应用图标原画
├── docs/
│   └── banner.png                # README 展示头图
├── scripts/
│   ├── generate_icon.swift       # 生成全尺寸 macOS AppIcon.icns
│   ├── bundle_app.sh             # 编译、打包与签名 GemimiPet.app
│   └── release.sh                # 测试 + DMG/ZIP 打包 + SHA256 流水线
├── integrations/antigravity/     # Antigravity 生命周期联动全局插件 (gemimi-pet)
├── Sources/GemimiPet/
│   ├── App/                      # 生命周期、菜单栏控制、透明悬浮窗与穿透提醒
│   ├── Models/                   # 伴侣偏好、自然日计数与多会话状态快照
│   ├── Resources/                # 分层角色差分、3D 独立猫耳与骨骼猫尾纹理
│   ├── Services/                 # IOHIDManager + CGEventTap 按键监听与 Antigravity 管道
│   └── Views/                    # 三通道 Metal 类 Live2D 渲染器与极简 Gemimi 控制面板
└── Tests/GemimiPetTests/         # 键区映射、多会话守望、穿透交互、UI 与 Metal 单元测试
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

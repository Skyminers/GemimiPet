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

- **Antigravity 全模式深度适配 · 3D 全息屏 · 多会话并发星轨**
  - **零配置自动接入**：首次启动 **GemimiPet.app** 时，自动在 `~/.gemini/config/plugins/gemimi-pet` 部署并保持更新全局联动插件（[`integrations/antigravity/gemimi-pet`](integrations/antigravity/gemimi-pet)），支持 **`键盘` / `AI` / `双端`** 三档模式一键切换。
  - **全模式专属视觉与动作演艺**：自动识别 `/swarm`（蜂群）、`/boost`（极速）、`/plan`（规划）、`/goal`（守望）、`/browser`（浏览）以及 `update_steps` 步骤进度、`ask_question` 待确认与报错预警：
    - **蜂群 `/swarm`**：键盘下方的状态条为每个成员点亮一颗 Gemini 风格星芒（渐变转动=运行中，灰色=等待，红色抖动=异常），3D 全息屏切换为暖金六边形蜂群节点网，Gemimi 化身指挥官左右巡视节点点头调度；
    - **极速 `/boost`**：星芒发夹泛起青金双色超频流光，3D 全息屏切为旋转双星棱镜 + 高频双波纹，进入顺滑高频连打节奏；
    - **规划 `/plan` & 守望 `/goal` & 待确认**：分别对应蓝图步骤进度条全息屏、守望星灯微光，以及等待用户拍板时的柔和立耳微笑提醒。Agent 提问或交出计划后，「待确认」会一直保留到你回复（最长 30 分钟）。
  - **分级提醒**：会话待确认时先换表情，20 秒没回应会动一动提醒你，满 1 分钟才发 macOS 通知；异常中断立即通知。点击通知或状态卡即可回到 Antigravity，Antigravity 已在前台时不打扰。前台任务 10 分钟没有新进展，或同一条命令连续失败 3 次，会标记为「可能卡住」。
  - **离开回顾 & 今日时间线**：离开 5 分钟以上再回来，会用一张小卡片汇总待确认、中断与完工的会话；点控制面板里的「敲击 / 完工」卡片可查看今日每个任务的时长与等你的时间。
  - **全屏安静**：其他应用全屏时不弹气泡和通知，退出全屏后统一汇总。通知与全屏安静都可在右键菜单中关闭。
  - **多会话并发星轨系统（防抽搐焦点仲裁）**：多个 Antigravity 会话并行时，顶部星轨切换条一眼看清各工作区模式与异常状态（支持点击即刻切换聚焦，15 秒静默轮播，悬停暂停）；同级会话更新采用防抢焦滞回机制绝不左右横跳，后台并发会话以独立外环星灵卫星环绕（报错会话变为珊瑚红脉冲预警并自动置顶提示），确保角色、全息屏与状态卡始终 100% 同步。

- **5×14 逐键星光同源映射（Apple Silicon + Intel 通用）**
  - 基于 macOS `IOHIDManager` + 去重 `CGEventTap` 双通道融合，覆盖内置/外接机械键盘、蓝牙键盘、安全输入与通用控制（Universal Control）。
  - 5 行 × 14 列等轴键帽定位，**按下哪颗键就点亮哪颗键帽并从同一中心升起星光**，搭配等轴空格光带与回车三连星尘；左右手独立敲击、高频防抽搐。

- **极简原生控制与低能耗桌面体验**
  - **极简 `Gemimi` 控制面板**：原生适配浅色/深色毛玻璃，轻量呈现今日敲击与 AI 完工计数，支持 **70%–135% 无级缩放**、常规/穿透双透明度独立调节、原生开机自启与多显示器防丢归位。
  - **无焦点悬浮与温柔穿透**：采用 `NSPanel`（`.nonactivatingPanel`），点击互动绝不抢夺编辑器焦点；支持分部位触觉交互（摸头顶 / 挠下巴 / 戳脸颊 / 碰尾尖）、拖入日志/JSON/文件净化投喂、穿透模式下**按住 `Option (⌥)` 临时互动**（穿透状态下频繁点摸时概率轻声提醒）。
  - **低能耗 & 本地优先**：ProMotion 60/120fps 智能帧率调度，稳态空载 CPU 极低；唯一的网络请求是每天向 GitHub 查询一次最新版本号（不附带使用数据，可在菜单栏右键关闭），只有你确认更新后才会下载；按键监听模块（[`GlobalTypingMonitor.swift`](Sources/GemimiPet/Services/GlobalTypingMonitor.swift)）绝不记录、存储或上传任何按键内容。时间线只在本机保存最近 48 小时的工作区名称、会话编号、起止时间与结果，不保存你的提问内容。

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

首次启动会有一个三步引导，带你选择模式、开启键盘感应并确认提醒设置，之后可在菜单栏 `✦` 右键「重新查看引导」。也可以手动完成：

1. **Antigravity 自动接入**：启动一次 **GemimiPet.app** 即可自动部署全局插件至 `~/.gemini/config/plugins/gemimi-pet`，无需重启 Antigravity。
2. **开启键盘感应**：点击 Gemimi 下方的 **「开启键盘感应」** 胶囊，在 **系统设置 → 隐私与安全性 → 输入监控** 中打开 **Gemimi** 开关，随后点击重启图标生效。

### 3. 更新

从 v1.6.0 起，发现新版本时 Gemimi 会提醒你，点控制面板里的「更新」即可下载、校验、替换并重启；也可以在菜单栏 `✦` 右键「检查更新…」。如果更新后键盘感应失效，会自动打开重新授权的引导。更早的版本需要手动下载一次。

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

# 编译并安装到 /Applications（有 Apple Development 证书时自动用它签名，更新后更容易保住输入监控授权）
make install
```

> 本地覆盖编译 `.app` 后若系统「输入监控」仍缓存旧签名，可执行 `tccutil reset All com.skyminer.GemimiPet` 重置后再重新授权。

### 本地构建 Universal 发行包

```bash
# 默认构建 Apple Silicon + Intel 双架构通用包（版本号读取 VERSION）
make release
# 或指定版本：UNIVERSAL=1 ./scripts/release.sh 1.6.0
```

产出目录 `dist/`：

```text
dist/
├── GemimiPet.app                                 # 双架构通用应用包 (arm64 + x86_64)
├── GemimiPet-v1.6.0-macOS-universal.dmg          # 拖拽安装镜像
├── GemimiPet-v1.6.0-macOS-universal.zip          # 归档压缩包
└── SHA256SUMS.txt                                # SHA-256 完整性校验清单
```

如需使用 Apple Developer 证书签名与公证：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notarytool-keychain-profile" \
UNIVERSAL=1 ./scripts/release.sh 1.6.0
```

### 让更新保住输入监控授权

macOS 按签名识别应用。未配置证书时发行包使用临时签名，用户每次更新后都要重新授权。生成一张固定的自签名证书并配置到仓库 Secrets 后，之后的版本会使用同一身份：

```bash
./scripts/make_signing_cert.sh ~/gemimi-signing   # 只需执行一次，文件请妥善备份，不要提交到仓库
```

按脚本提示添加 `SIGNING_P12_BASE64` 与 `SIGNING_P12_PASSWORD` 两个 Secret 即可。这不等于公证，首次打开时的系统提示仍然存在。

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
│   ├── make_signing_cert.sh      # 生成发行包使用的固定自签名证书
│   └── release.sh                # 测试 + DMG/ZIP 打包 + SHA256 流水线
├── integrations/antigravity/     # Antigravity 生命周期联动全局插件 (gemimi-pet)
├── Sources/GemimiPet/
│   ├── App/                      # 生命周期、菜单栏控制、透明悬浮窗与穿透提醒
│   ├── Models/                   # 伴侣偏好、自然日计数与多会话状态快照
│   ├── Resources/                # 分层角色差分、3D 独立猫耳与骨骼猫尾纹理
│   ├── Services/                 # 按键监听、Antigravity 管道、会话看护、活动日志与应用更新
│   └── Views/                    # 三通道 Metal 类 Live2D 渲染器、极简 Gemimi 控制面板与首次引导
└── Tests/GemimiPetTests/         # 键区映射、多会话守望、穿透交互、UI 与 Metal 单元测试
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

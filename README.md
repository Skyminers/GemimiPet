<p align="center">
  <img src="docs/banner.png" alt="GemimiPet Banner" width="880" />
</p>

<h1 align="center">星芒哈基米 · GemimiPet</h1>

<p align="center">
  基于 <b>Swift + Metal</b> 原生开发的 macOS 桌面打字伴侣与 <b>Antigravity</b> 状态守望者。
</p>

<p align="center">
  <a href="https://github.com/Skyminers/KeyboardPet/actions/workflows/ci-and-release.yml"><img src="https://github.com/Skyminers/KeyboardPet/actions/workflows/ci-and-release.yml/badge.svg" alt="CI & Release" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-4B3F8C" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138" alt="Swift 5.9+" />
  <img src="https://img.shields.io/badge/Renderer-Metal%2060fps-7A5AF8" alt="Metal 60fps" />
  <img src="https://img.shields.io/badge/License-MIT-34A853" alt="MIT License" />
</p>

---

**GemimiPet（星芒哈基米）** 是一只克制、纯粹、零游戏数值负担的 macOS 桌面陪伴挂件。没有金币、没有商店、没有饥饿条——她安静地常驻在屏幕角落，既能实时映射你的每一次物理键盘敲击，也能作为 **Antigravity** 的多会话后台状态雷达与你的日常心流/护眼提醒小助手。

## 核心亮点

- **Antigravity 原生多会话状态守望者（三档模式自由切换）**
  - 内置标准 Antigravity 插件（[`integrations/antigravity/gemimi-pet`](integrations/antigravity/gemimi-pet)），支持 **`仅键盘` / `仅AI` / `双端兼听`** 三档监听模式一键切换（双端模式下手指敲字优先跟手，停手自动切回 AI 律动）。
  - **多会话并发感知 & 8 幕随机猫猫微剧场**：支持同时守望多个 Antigravity 会话；AI 运行时自动串联「歪头沉思、词组簇变速连打、敲错扁嘴退格重写、逐行扫读双点头、闭眼抖耳伸懒腰」等非重复微动作，彻底告别机械死板循环。
  - **完工清脆风铃 & 异常预警**：后台长任务跑完时触发开心弹跳 + 清脆大九度风铃 + 完工气泡；命令报错或异常中断时第一时间傲娇提醒。
- **双通道 Metal 类 Live2D 实时渲染**
  - **独立 18 节等长骨骼链猫尾**：猫尾独立于角色底图之后，采用等弧长条带骨骼网格驱动，体积恒定不拉伸，自然穿插在长卷发后方柔顺摆动。
  - **刚体微歪头与敲键打击感**：支持鼠标光标视线跟随、自然眨眼（含偶发双眨眼）、敲击瞬间上半身整体发力微沉回弹，以及呆毛与猫耳尖的二次弹簧追随。
- **硬件级键盘分区映射**
  - 基于 macOS `IOHIDManager`（搭配 `CGEventTap` 备选通道），无论在中文拼音输入法组词、终端安全输入模式还是双指极速连打下均零漏键。
  - 按面对面真实视角映射左右手与键帽列位，支持同手连拍微抬手、**空格键**金紫长条光带与**回车键**三连星尘飘散。
- **心流脉搏与智能护眼/番茄专注**
  - 一页式极简原生控制卡片，按自然日无压力展示**今日敲击、有效心流时长、AI 完工次数**。
  - 支持一键开启 **25 分钟番茄专注钟**，以及**离席 5 分钟自动重置的智能久坐护眼提醒**；采用无焦点悬浮窗（`NSPanel` `.nonactivatingPanel`），点击互动绝不抢夺当前编辑器焦点。
- **100% 离线与隐私安全**
  - 纯本地单机运行，**零网络请求**。
  - 键盘监听模块（[`GlobalTypingMonitor.swift`](Sources/GemimiPet/Services/GlobalTypingMonitor.swift)）仅在内存中将瞬时按键映射为左右手动作与光效坐标，**绝不记录、存储或上传任何按键内容**。

---

## 下载与安装

### 1. 直接安装（推荐）

1. 前往 [**Releases**](https://github.com/Skyminers/KeyboardPet/releases) 页面下载最新版本的 `GemimiPet-v*-macOS-*.dmg`（或 `.zip`）。
2. 双击打开 `.dmg`，将 **GemimiPet.app** 拖入 `Applications（应用程序）` 文件夹。
3. **首次打开未公证开源包的提示处理**：若从浏览器下载后首次启动提示“无法验证开发者”或“已损坏”，请在终端执行一次以下命令移除下载隔离属性后再打开：
   ```bash
   xattr -cr /Applications/GemimiPet.app
   open /Applications/GemimiPet.app
   ```

### 2. 开启键盘联动权限

macOS 安全机制要求第三方打字精灵类应用获得授权后才能感知后台按键节奏：

1. 首次启动后，点击桌宠正下方的紫色 **「开键盘权限」** 按钮（会自动打开 **系统设置 → 隐私与安全性 → 输入监控**）。
2. 在列表中勾选开启 **GemimiPet（或 星芒哈基米）**。
3. 点击桌宠下方右侧的 **「↻生效」** 按钮重启连接，底部提示条自动消失即代表硬件级键盘联动已接通。

---

## 日常交互指南

| 操作 | 效果 |
| :--- | :--- |
| **任意软件敲击键盘** | 对应左右手敲击迷你键盘，键帽柔光亮起并飘散四角星尘（可选温润麻将键音） |
| **Antigravity 联动运行** | 顶栏丝绒流光胶囊同步状态，串联歪头沉思、慢速扫读、扁嘴改字等微动作，完工风铃播报 |
| **点击热奶咖杯 / 轻点宠物** | 点击桌角奶咖杯触发惬意眯眼品茶；轻点宠物呼噜冒爱心，连戳 4 下触发傲娇吐槽 |
| **按住任意位置拖拽** | 自由移动挂件停靠在屏幕任意角落（位置自动记忆） |
| **顶部菜单栏 `✦` / 悬停栏** | 左键打开一页式控制卡片（心流脉搏、监听模式、番茄钟与护眼提醒），右键快速切换模式或鼠标穿透 |

---

## 源码构建与 `dist` 发布流程

### 环境要求
- macOS 14.0 (Sonoma) 或更高版本
- Xcode 15.0+ 或 Swift 5.9+ Command Line Tools

### 常用开发命令

仓库内置了 `Makefile` 与完整构建脚本：

```bash
# 1. 运行单元测试（包含纹理加载、键区映射与 Metal 着色器管线编译校验）
make test

# 2. 编译 Release 并打包本地 dist/GemimiPet.app（自动生成 AppIcon.icns）
make app

# 3. 编译并直接启动应用
make run
```

> 本地重新编译覆盖 `.app` 后，macOS「输入监控」若绑定了旧版二进制指纹，可执行 `tccutil reset All com.skyminer.GemimiPet` 重置后再重新勾选一次。

### 构建 `dist` 发行包（本地一键发布）

执行发布脚本会自动跑完单元测试、生成圆角应用图标、封装 `.app`、制作带 `/Applications` 快捷方式的压缩 `.dmg` 镜像、打包 `.zip` 归档并输出 `SHA256SUMS.txt` 校验文件：

```bash
# 构建当前架构发行包（版本号默认读取根目录 VERSION 文件，也可手动传入如 1.1.0）
make release
# 或等价执行：./scripts/release.sh 1.0.0

# 构建 Apple Silicon + Intel 双架构通用包 (Universal Binary)
make release-universal
```

构建完成后，`dist/` 目录将产出以下标准发行文件：

```text
dist/
├── GemimiPet.app                              # 原生 macOS 应用包
├── GemimiPet-v1.0.0-macOS-arm64.dmg           # 标准拖拽安装镜像
├── GemimiPet-v1.0.0-macOS-arm64.zip           # 归档压缩包（适配直接分发 / Homebrew Cask）
└── SHA256SUMS.txt                             # SHA-256 完整性校验清单
```

#### 可选：Developer ID 签名与 Apple 公证
若拥有 Apple Developer 证书，可在执行发布脚本时传入环境变量自动完成硬化运行时签名与公证装订：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notarytool-keychain-profile" \
UNIVERSAL=1 ./scripts/release.sh 1.0.0
```

### GitHub Actions 自动化发布

仓库已配置 [`.github/workflows/ci-and-release.yml`](.github/workflows/ci-and-release.yml)：
- **日常推送 / PR**：自动在 `macos-14` 环境运行 `swift test` 持续集成检查。
- **版本发版**：更新 `VERSION` 文件后推送 `v*` 标签，GitHub Actions 将自动构建 Universal 双架构 `.dmg`、`.zip` 与 `SHA256SUMS.txt` 并创建 GitHub Release：
  ```bash
  echo "1.0.0" > VERSION
  git add VERSION
  git commit -m "chore: release v1.0.0"
  git tag v1.0.0
  git push origin main --tags
  ```

---

## 目录结构

```text
.
├── Package.swift                 # SwiftPM 工程清单
├── VERSION                       # 当前发行版本号
├── Makefile                      # 开发与发布快捷入口
├── scripts/
│   ├── generate_icon.swift       # 自动渲染全尺寸 macOS AppIcon.icns
│   ├── bundle_app.sh             # 编译并组装签名 GemimiPet.app
│   └── release.sh                # 完整测试 + DMG/ZIP 打包 + SHA256 生成流水线
├── integrations/antigravity/     # 标准 Antigravity 生命周期联动全局插件 (gemimi-pet)
├── Sources/GemimiPet/
│   ├── App/                      # 应用生命周期、菜单栏控制与无焦点透明悬浮窗
│   ├── Models/                   # 伴侣偏好、自然日心流统计与多会话快照模型
│   ├── Resources/                # 分层高清角色差分（含星芒拉花奶咖杯）与独立猫尾纹理
│   ├── Services/                 # IOHIDManager 硬件按键监听、Antigravity 本地管道与麻将音合成器
│   └── Views/                    # 双通道 Metal 呼吸骨骼渲染器、Liquid Glass 悬浮胶囊与一页式控制面板
└── Tests/GemimiPetTests/         # 键区对齐、多会话守望、护眼节律与 Metal 管线单元测试
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

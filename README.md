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
  <img src="https://img.shields.io/badge/Renderer-Metal%2060--120fps-7A5AF8" alt="Metal 60-120fps" />
  <img src="https://img.shields.io/badge/License-MIT-34A853" alt="MIT License" />
</p>

---

**GemimiPet（星芒哈基米）** 是一只克制、纯粹、零游戏数值负担的 macOS 桌面陪伴挂件。没有金币、没有商店、没有饥饿条——她安静地常驻在屏幕角落，既能实时映射你的每一次物理键盘敲击，也能作为 **Antigravity** 的多会话后台状态守望伴侣。

## 核心亮点

- **Antigravity 原生开箱即连 & 3D 悬浮全息查阅屏（三档模式自由切换）**
  - **任意 Mac 启动即自动配好插件**：应用启动时自动在 `~/.gemini/config/plugins/gemimi-pet` 部署并保持更新标准 Antigravity 全局插件（[`integrations/antigravity/gemimi-pet`](integrations/antigravity/gemimi-pet)），无需手动搬运配置、无需重启 Antigravity。支持 **`键盘` / `AI` / `双端`** 三档模式一键切换。
  - **3D 等轴全息透明屏 & 8 幕随机猫猫微剧场**：AI 查阅文件与深度推理时，哈基米视线正前方会展开与桌面键盘同透视角的 3D 半透明全息屏幕（代码行与眼球扫视实时联动）；编码时自动串联「歪头沉思、词组簇变速连打、敲错扁嘴退格重写、逐行扫读双点头、闻拿铁微笑抖耳」等非重复微动作，任务完工时触发星光欢呼与轻气泡提醒。
- **三通道 60–120fps Metal 类 Live2D 渲染、3D 立体灵动猫耳 & 16 态软萌表情系统**
  - **16 态日常与互动表情 + 瞳孔联动眨眼桥接**：内置日常大圆眼、温柔浅笑、呆萌思考、软萌打哈欠、嘴馋舔嘴、呆萌惊叹、弯眼开心笑、俏皮眨眼、亮晶晶自豪、好奇盯屏、害羞脸红、宁静闭眼、软糯鼓脸及 3 种实时参数微表情；上眼皮下垂与眨眼时瞳孔高光自然同步下沉居中，全程零半透明重影。
  - **3D 立体猫耳系统（“聪明毛”单耳忽闪 + 倾听立耳 + 可爱飞机耳）**：耳根深度藏于头顶发丝后 0 缝隙；鼠标靠近任意耳尖外沿即触发真猫式单耳「3D 折耳下探 → 65ms 欻地弹回 → 轻巧 duang～两下」；支持认真倾听时耳窝前张立耳与害羞/鼓脸/犯困时的 3D 压扁飞机耳。
  - **独立 18 节等长骨骼链猫尾 & 热拿铁蒸汽**：猫尾采用等弧长条带骨骼网格驱动，体积恒定柔顺摆动；桌角星芒拉花拿铁杯飘起零 CPU 开销的程序化热气。
- **全机型 5×14 逐键星光同源映射（Apple Silicon + Intel 通用）**
  - 基于 macOS `IOHIDManager` + 去重 `CGEventTap` 双通道融合，完美覆盖内置/外接机械键盘、蓝牙键盘、安全输入模式以及 Apple 通用控制（Universal Control）/ 远程桌面输入。
  - 5 行 × 14 列逐键等轴键帽定位，**按下哪颗键就点亮哪颗键帽并从同一键帽中心升起星光**，配备等轴切变严丝合缝的空格光带与回车三连星尘。
- **极简陪伴控制卡与旗舰级 macOS 桌面体验**
  - 一页式极简原生 **Gemimi** 控制面板，适配系统浅色/深色毛玻璃，按自然日无压力展示**今日敲击与 AI 完工次数**；支持 **70%–135% 挂件尺寸无级缩放**、常规/穿透双透明度独立调节、**穿透模式下按住 `Option (⌥)` 临时摸猫**（频繁点摸时概率轻声提示互动方式）、原生开机自启开关与多显示器热拔插自动防丢归位。
  - 采用无焦点悬浮窗（`NSPanel` `.nonactivatingPanel`），点击互动绝不抢夺当前编辑器焦点；支持分部位触觉交互（摸头顶 / 挠下巴 / 戳左右脸颊 / 碰尾巴尖）与长离席打盹敲键惊醒闭环。
  - 深度优化低能耗架构：ProMotion 智能 60/120fps 帧率调度、Metal 双通道早期像素剔除与零冗余 `@Published` 刷新，稳态空载 CPU 占用极低。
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

### 2. 开启键盘联动权限 & Antigravity 自动接入

1. **Antigravity 自动接入（零配置）**：只要启动过一次 **GemimiPet.app**，全局联动插件就会自动写入 `~/.gemini/config/plugins/gemimi-pet` 并即时生效，直接在任意项目中使用 Antigravity 即可看到联动。
2. **开启键盘感应**：首次启动后点击哈基米下方的 **「开启键盘感应」** 胶囊（若为版本升级会自动清理旧版签名缓存），在自动弹出的 **系统设置 → 隐私与安全性 → 输入监控** 中打开 **星芒哈基米** 开关，按提示重启应用即可接通全键盘联动。

---

## 日常交互指南

| 操作 | 效果 |
| :--- | :--- |
| **任意软件敲击键盘** | 对应左右手敲击迷你键盘，键帽柔光亮起并飘散四角星尘 |
| **Antigravity 联动运行** | 顶栏流光胶囊同步多工作区目标与子 Agent，串联歪头沉思、慢速扫读、扁嘴改字等微动作，完工星光欢呼播报 |
| **点击奶咖杯 / 摸不同部位** | 点击奶咖杯惬意品茶；碰尾巴尖“嗖”地甩尾惊叹，挠下巴闭眼呼噜，戳脸颊歪头脸红，连戳 4 下软糯鼓脸 |
| **悬停耳尖“聪明毛”** | 鼠标靠近任意一侧耳尖外沿，单耳即刻 3D 折耳下探并 65ms 欻地弹回 `duang~duang~` |
| **按住 `Option (⌥)` 临时互动** | 即使开启了鼠标穿透，随时按住 `Option` 即可临时摸猫、调位置或打开右键菜单，松开自动恢复穿透；穿透下频繁尝试点摸时也会轻声提醒 |
| **按住任意位置拖拽** | 自由移动挂件停靠在屏幕任意角落（位置自动记忆） |
| **顶部菜单栏 `✦`** | 左键打开极简 **Gemimi** 控制面板（敲击/完工统计、键盘/AI/双端切换、大小与双透明度调节、自启与归位），右键快速切换模式或鼠标穿透 |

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
# 默认构建 Apple Silicon + Intel 双架构通用发行包 (Universal Binary，版本号默认读取 VERSION)
make release
# 或等价执行：UNIVERSAL=1 ./scripts/release.sh 1.5.2
```

构建完成后，`dist/` 目录将产出以下标准发行文件：

```text
dist/
├── GemimiPet.app                                 # 原生 macOS 双架构通用应用包 (arm64 + x86_64)
├── GemimiPet-v1.5.2-macOS-universal.dmg          # 标准拖拽安装镜像
├── GemimiPet-v1.5.2-macOS-universal.zip          # 归档压缩包（适配直接分发 / Homebrew Cask）
└── SHA256SUMS.txt                                # SHA-256 完整性校验清单
```

#### 可选：Developer ID 签名与 Apple 公证
若拥有 Apple Developer 证书，可在执行发布脚本时传入环境变量自动完成硬化运行时签名与公证装订：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="your-notarytool-keychain-profile" \
UNIVERSAL=1 ./scripts/release.sh 1.5.2
```

### GitHub Actions 自动化发布

仓库已配置 [`.github/workflows/ci-and-release.yml`](.github/workflows/ci-and-release.yml)：
- **日常推送 / PR**：自动在 `macos-15` 环境运行 `swift test` 持续集成检查。
- **版本发版**：更新 `VERSION` 文件后推送 `v*` 标签，GitHub Actions 将自动构建 Universal 双架构 `.dmg`、`.zip` 与 `SHA256SUMS.txt` 并创建 GitHub Release：
  ```bash
  echo "1.5.2" > VERSION
  git add VERSION
  git commit -m "chore: release v1.5.2"
  git tag v1.5.2
  git push origin main --tags
  ```

---

## 目录结构

```text
.
├── Package.swift                 # SwiftPM 工程清单
├── VERSION                       # 当前发行版本号
├── Makefile                      # 开发与发布快捷入口
├── assets/
│   └── AppIconArtwork.png        # 元气特写 Gemimi 应用图标原画
├── scripts/
│   ├── generate_icon.swift       # 自动渲染全尺寸 macOS AppIcon.icns
│   ├── bundle_app.sh             # 编译并组装签名 GemimiPet.app
│   └── release.sh                # 完整测试 + DMG/ZIP 打包 + SHA256 生成流水线
├── integrations/antigravity/     # 标准 Antigravity 生命周期联动全局插件 (gemimi-pet)
├── Sources/GemimiPet/
│   ├── App/                      # 应用生命周期、菜单栏控制、无焦点透明悬浮窗与穿透轻提醒
│   ├── Models/                   # 伴侣偏好、自然日计数与多会话状态快照模型
│   ├── Resources/                # 分层高清角色差分（含星芒拉花奶咖杯）、3D 独立猫耳与猫尾纹理
│   ├── Services/                 # IOHIDManager + CGEventTap 硬件按键监听与 Antigravity 本地管道
│   └── Views/                    # 三通道 Metal 类 Live2D 渲染器、悬浮胶囊与极简 Gemimi 控制面板
└── Tests/GemimiPetTests/         # 键区对齐、多会话守望、穿透交互、UI 网格与 Metal 管线单元测试
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

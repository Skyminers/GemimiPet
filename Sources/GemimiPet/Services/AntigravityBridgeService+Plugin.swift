import Foundation

/// The `gemimi-pet` hook plugin that Antigravity loads, bundled as source and installed on launch.
extension AntigravityBridgeService {
    nonisolated public static func globalPluginDirectoryURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/plugins/\(pluginDirectoryName)", isDirectory: true)
    }

    nonisolated public static func isGlobalPluginInstalled() -> Bool {
        let root = globalPluginDirectoryURL()
        let pluginJSON = root.appendingPathComponent("plugin.json")
        let hooksJSON = root.appendingPathComponent("hooks.json")
        let hookScript = root.appendingPathComponent("hooks/notify_pet.sh")
        return FileManager.default.fileExists(atPath: pluginJSON.path)
            && FileManager.default.fileExists(atPath: hooksJSON.path)
            && FileManager.default.fileExists(atPath: hookScript.path)
    }

    /// Every file of the bundled plugin, keyed by path relative to the plugin root.
    nonisolated static func bundledPluginFiles() -> [(path: String, contents: String)] {
        let logoSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128">
          <defs>
            <linearGradient id="bgGrad" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stop-color="#6B52E8"/>
              <stop offset="100%" stop-color="#36226A"/>
            </linearGradient>
            <linearGradient id="starGrad" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stop-color="#63F2FF"/>
              <stop offset="55%" stop-color="#C98BFF"/>
              <stop offset="100%" stop-color="#FFE07D"/>
            </linearGradient>
          </defs>
          <rect x="14" y="14" width="100" height="100" rx="26" fill="url(#bgGrad)"/>
          <path d="M36 44 L44 26 L56 40 Z" fill="#C98BFF"/>
          <path d="M92 44 L84 26 L72 40 Z" fill="#C98BFF"/>
          <path d="M64 30 Q68 58 96 64 Q68 70 64 98 Q60 70 32 64 Q60 58 64 30 Z" fill="url(#starGrad)"/>
          <circle cx="90" cy="38" r="5" fill="#FFE07D"/>
        </svg>
        """

        let pluginJSON = """
        {
          "name": "gemimi-pet",
          "displayName": "Gemimi · Antigravity Bridge",
          "version": "\(currentPluginVersion)",
          "description": "连接 Gemimi 桌面伴侣与 Antigravity：实时同步 AI 思考、3D 全息查阅、改写代码与终端动作，并在后台任务完工或报错时通过星光与气泡提醒。",
          "logo": "assets/logo.svg",
          "repository": "https://github.com/Skyminers/GemimiPet",
          "suggestedPrompts": [
            "帮我运行全量单元测试并汇报结果",
            "重构当前模块并保持所有测试通过",
            "检查当前仓库状态并总结最近的改动"
          ]
        }
        """

        let hooksJSON = """
        {
          "gemimi-pet-companion": {
            "SessionStart": [
              {
                "type": "command",
                "command": "/bin/sh ./hooks/notify_pet.sh session_start",
                "timeout": 5
              }
            ],
            "PreInvocation": [
              {
                "type": "command",
                "command": "/bin/sh ./hooks/notify_pet.sh pre_invocation",
                "timeout": 5
              }
            ],
            "PreToolUse": [
              {
                "matcher": "ask_question",
                "hooks": [
                  {
                    "type": "command",
                    "command": "/bin/sh ./hooks/notify_pet.sh pre_question",
                    "timeout": 5
                  }
                ]
              }
            ],
            "PostToolUse": [
              {
                "matcher": "",
                "hooks": [
                  {
                    "type": "command",
                    "command": "/bin/sh ./hooks/notify_pet.sh post_tool",
                    "timeout": 5
                  }
                ]
              }
            ],
            "Stop": [
              {
                "type": "command",
                "command": "/bin/sh ./hooks/notify_pet.sh stop",
                "timeout": 5
              }
            ]
          }
        }
        """

        let script = """
        #!/bin/sh
        # Ultra-fast (< 2ms) passive bridge from Antigravity lifecycle hooks to GemimiPet.
        PATH="/usr/bin:/bin:$PATH"
        MODE="${1:-other}"
        DIR="$HOME/Library/Application Support/GemimiPet"
        FLAG="$DIR/agy_listening.flag"
        OUT="$DIR/agy_events.jsonl"

        # `dd` buffers the whole event into ONE append so parallel sessions never interleave half-written JSON lines.
        if [ -f "$FLAG" ]; then
          if [ ! -f "$OUT" ] || [ "$(wc -c < "$OUT" 2>/dev/null || echo 0)" -lt 262144 ]; then
            { LC_ALL=C tr -d '\\r\\n'; printf '\\n'; } 2>/dev/null | dd ibs=65536 obs=1048576 2>/dev/null >> "$OUT" || true
          else
            cat >/dev/null 2>&1 || true
          fi
        else
          cat >/dev/null 2>&1 || true
        fi

        if [ "$MODE" = "stop" ]; then
          printf '{"decision":"stop"}\\n'
        else
          printf '{}\\n'
        fi
        """

        let readme = """
        # Gemimi · Antigravity Bridge

        Connects Antigravity agent lifecycle events (`SessionStart`, `PreInvocation`, `PostToolUse`, `Stop`) to the local **Gemimi** (GemimiPet) macOS desktop companion via a zero-network local pipe (`~/Library/Application Support/GemimiPet/agy_events.jsonl`).
        """

        return [
            ("assets/logo.svg", logoSVG),
            ("plugin.json", pluginJSON),
            ("hooks.json", hooksJSON),
            ("hooks/notify_pet.sh", script),
            ("README.md", readme)
        ]
    }

    /// Automatically installs or upgrades `~/.gemini/config/plugins/gemimi-pet/` on launch so ANY Mac connects to Antigravity out-of-the-box!
    /// Compares actual contents (not just the version), so hook fixes ship even without a version bump.
    @discardableResult
    nonisolated public static func ensureGlobalPluginUpToDate() -> Bool {
        let root = globalPluginDirectoryURL()
        let isCurrent = bundledPluginFiles().allSatisfy { file in
            (try? String(contentsOf: root.appendingPathComponent(file.path), encoding: .utf8)) == file.contents
        }
        let scriptPath = root.appendingPathComponent("hooks/notify_pet.sh").path
        if isCurrent, FileManager.default.isExecutableFile(atPath: scriptPath) {
            return true
        }
        return installOrUpdateGlobalPlugin()
    }

    /// Installs or refreshes the lightweight `gemimi-pet` plugin into `~/.gemini/config/plugins/gemimi-pet/`
    /// without touching `~/.gemini/config/config.json`.
    @discardableResult
    nonisolated public static func installOrUpdateGlobalPlugin() -> Bool {
        let root = globalPluginDirectoryURL()
        do {
            for file in bundledPluginFiles() {
                let url = root.appendingPathComponent(file.path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try file.contents.write(to: url, atomically: true, encoding: .utf8)
            }
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: root.appendingPathComponent("hooks/notify_pet.sh").path
            )
            return true
        } catch {
            return false
        }
    }
}

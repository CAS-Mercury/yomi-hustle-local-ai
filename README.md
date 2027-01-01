# YomiGeminekoAI (Gemineko Local AI)

Standalone, zero-dependency Singleplayer AI mod for **Your Only Move Is HUSTLE** (Godot 3.5.1, tested on v1.11.5).

The heuristic policy engine and real-time headless combo planner are implemented directly in pure GDScript inside `YomiGeminekoAI/`, requiring no Python runtime, external executables, or WebSocket bridge processes.

## Singleplayer-Only Guarantee

This mod is strictly designed for offline practice and AI-vs-AI testing:

- Automatically disables itself whenever online multiplayer (`Network.multiplayer_active`), relay spectating, lobby spectating, or non-singleplayer/replay states are active.
- Zero network requests, zero external binaries, zero telemetry.
- Fully open-source and readable pure GDScript (`12` `.gd` files).

## Features

- **In-game overlay (`[F8]`)**:
  - **Mode**: `Off` | `P2` | `P1` | `AIvAI`
  - **Difficulty**: `Casual` | `Standard` | `Brutal`
  - **Combo**: `Off` | `On` — real-time headless ghost-rollout planner running on a sandboxed game clone (`Casual` keeps rollouts off; `Standard` evaluates top 8 candidates; `Brutal` evaluates top 14 candidates with away-DI verification, lethal ender priority, chase extends, and whiff punishes).
  - **Log**: `Off` | `On` — when enabled, writes compact per-turn JSONL match logs to `user://yomi_gemineko_ai_logs/`.
  - Settings persist locally to `user://yomi_gemineko_ai_config.json`.
- **Full parameterized action & DI support**:
  - Supports `count`, `horiz_slider`, `xy`, multi-child XY/checkbox moves (e.g., Cowboy `Shoot2`, `ShootDodge2`, `Grab`), `checkbox`, `enum`, and `direction8` payloads, plus string-encoded DI vectors.
  - Exact inverse aiming for Cowboy `LightningSlice` / `LightningSliceCancel`.
  - Proper `ParryHigh` / `ParryAfterWhiff` payload handling (`Melee Parry Timing` + `Block Height`).
- **Safe headless simulation & modded character compatibility**:
  - Resets simulation state stacks and sanitizes object references before/after cloning to avoid dangling-object crashes across vanilla and modded characters.

## Installation

1. Download `YomiGeminekoAI.zip` from [GitHub Releases](https://github.com/CAS-Mercury/yomi-hustle-local-ai/releases).
2. Copy `YomiGeminekoAI.zip` into your game's `mods/` directory (for example, `<YourOnlyMoveIsHUSTLE>/mods/YomiGeminekoAI.zip`).
3. If an external bridge mod (such as `YomiGeminekoBridge.zip`) is installed, remove or disable it so two controllers do not act on the same fighter.
4. Launch the game, enter **Singleplayer**, and press **`F8`** to toggle the AI panel in the top-left corner.

## Development & Verification

Run the validator and packager script from any Python 3.10+ environment:

```powershell
python build_and_verify.py
```

The script checks:
- `_metadata` and `config/default_config.json` schema validity.
- Godot 3.5.1 static safety checks across all 12 `.gd` files.
- `LocalPolicy.gd` constant table parsing (and exact parity check if an external `yomih_policy.py` reference is present or passed via `YOMIH_POLICY_SRC`).
- Packaging and CRC verification of `YomiGeminekoAI.zip` (14 POSIX-path entries).

## Optional Extension: Agent Bridge (MCP / LLM / Python SDK)

The base `YomiGeminekoAI` mod stays strictly offline with zero network code. If you want to connect an **MCP assistant**, **OpenAI Codex**, an **OpenAI-compatible LLM bot**, or a **custom Python agent**, install the optional companion mod in [`extensions/agent-bridge/`](extensions/agent-bridge/README.md) (`YomiGeminekoAgentBridge.zip`, hotkey `[F9]`, localhost-only `ws://127.0.0.1:18765`, zero third-party Python dependencies):

1. Put `YomiGeminekoAgentBridge.zip` into `<YourOnlyMoveIsHUSTLE>/mods/` (requires Python 3.10+ on the host; no `pip install`).
2. Enter Singleplayer and press **`F9`**. If `YomiGeminekoAI` is also installed, set **`[F8]`** Mode to `Off` (or `P1` for Local AI vs External Agent).
3. Click **`Open Kit`** (or **`Copy MCP`**) to export the bundled kit, ready-to-use `mcp_config.json` (JSON), `codex_config.toml` (TOML for Codex), `QUICKSTART_AGENT_PROMPT.txt`, and one-click `launchers/start_heuristic_bot.bat` / `start_openai_llm_bot.bat`.

See the full guide (including Codex TOML notes, starter prompt, and troubleshooting) in [`extensions/agent-bridge/README.md`](extensions/agent-bridge/README.md).

## Development Transparency & License

This project was built collaboratively by **CAS-Mercury** with AI-assisted engineering. Released under the [MIT License](LICENSE).

---

## 中文简介

**YomiGeminekoAI** 是面向 **Your Only Move Is HUSTLE**（Godot 3.5.1，已在 v1.11.5 实测）的独立、零依赖纯 GDScript **单机对战 AI Mod**。

- **严格限定单机使用**：进入联机对战（`Network.multiplayer_active`）、观战或回放时会自动禁用；无任何联网请求或外部程序依赖，代码完全开源透明。
- **游戏内 `[F8]` 面板控制**：
  - 模式：`Off` / `P2` / `P1` / `AIvAI`
  - 难度：`Casual` / `Standard` / `Brutal`
  - 连招规划：`Combo` 开关（无头沙盒模拟推演，支持远离 DI 校验、斩杀收尾优先、追击延伸与确反评估）
  - 对战日志：`Log` 开关（开启后将每回合 JSONL 记录保存到 `user://yomi_gemineko_ai_logs/`）
- **安装方法**：从 [Releases](https://github.com/CAS-Mercury/yomi-hustle-local-ai/releases) 下载 `YomiGeminekoAI.zip`，放入游戏根目录的 `mods/` 文件夹，进入单人模式后按 **`F8`** 即可打开面板。
- **可选智能体桥接拓展（MCP / Codex / LLM / Python SDK）**：如需接入外部 AI 助手或自定义 Python 策略，请使用独立的 [`extensions/agent-bridge/`](extensions/agent-bridge/README.md) 拓展（`YomiGeminekoAgentBridge.zip`，快捷键 **`F9`**，仅限本机 `127.0.0.1`，Python 3.10+ 零第三方依赖）。放入 `mods/` 后进单机按 **`F9`**，即可通过 **`Copy MCP`** / **`Open Kit`** 一键导出 `mcp_config.json`、`codex_config.toml`、开场指令与双击启动脚本（`start_heuristic_bot.bat` / `start_openai_llm_bot.bat`）。完整步骤与排错见 [`extensions/agent-bridge/README.md`](extensions/agent-bridge/README.md)。本体 Mod 始终保持纯离线零联网。
- **开发说明与协议**：由 CAS-Mercury 与 AI 协作开发，基于 [MIT License](LICENSE) 开源。

# Agent Bridge Extension (`YomiGeminekoAgentBridge`)

Optional localhost-only external agent extension designed to pair with **YomiGeminekoAI** (or run completely standalone) in **Your Only Move Is HUSTLE** Singleplayer.

The base `YomiGeminekoAI` mod remains **100% offline with zero networking code**. This extension lives separately so users who want to connect an **MCP assistant**, an **OpenAI-compatible LLM bot**, or a **custom Python agent / RL script** can opt in cleanly.

## Security & Compatibility

- **Strictly Singleplayer-only**: automatically disables itself in online multiplayer (`Network.multiplayer_active`), relay/lobby spectating, and replay mode.
- **Loopback-only (`127.0.0.1` / `localhost` / `::1`)**: both the Godot mod and Python WebSocket server refuse non-loopback hosts by default.
- **Zero third-party Python dependencies**: the included RFC 6455 WebSocket server, MCP stdio JSON-RPC 2.0 server, SDK, and example LLM bot all run on the **Python 3.10+ standard library**.
- **Conflict-safe pairing with `YomiGeminekoAI`**:
  - Uses **`[F9]`** positioned neatly below `YomiGeminekoAI`'s **`[F8]`** overlay.
  - Detects overlapping control sides and displays a clear warning if both mods target the same fighter.

## Prerequisites

- **Your Only Move Is HUSTLE** (Godot 3.5.1, tested on v1.11.5).
- **Python 3.10+** (no `pip install` needed).
  - On Windows, verify `python --version` in a terminal prints Python 3.10+ instead of opening the Microsoft Store stub.

## Installation & `[F9]` Panel Guide

1. Download `YomiGeminekoAgentBridge.zip` from [GitHub Releases](https://github.com/CAS-Mercury/yomi-hustle-local-ai/releases).
2. Place `YomiGeminekoAgentBridge.zip` into `<YourOnlyMoveIsHUSTLE>/mods/`.
3. Launch the game and enter **Singleplayer**. Press **`F9`** to expand the Agent Bridge panel.
   - **Mode**: `Off` | `P2` | `P1` | `AIvAI` (default: `P2`).
   - **Port**: local WebSocket port (default: `18765`, loopback `ws://127.0.0.1:18765`).
   - **Timeout**: `Wait` (recommended for reasoning LLMs and MCP assistants so the game waits for a decision) or `Fallback` (applies a safe fallback action if a deadline expires).
   - **Kit: `Copy MCP`** — extracts the bundled kit (if needed) to `%APPDATA%\YourOnlyMoveIsHUSTLE\agent_bridge_kit\` (macOS/Linux: Godot `user://agent_bridge_kit/`), writes port/side-matched `mcp_config.json` and `codex_config.toml`, and copies `mcp_config.json` to your clipboard.
   - **Kit: `Open Kit`** — opens the exported kit folder containing `README.md`, `mcp_config.json`, `codex_config.toml`, `QUICKSTART_AGENT_PROMPT.txt`, `python/`, and `launchers/`.

### Pairing with `YomiGeminekoAI` (`[F8]`)

| Matchup | `[F8]` Local AI Mode | `[F9]` Agent Bridge Mode | External `--side` |
| --- | --- | --- | --- |
| Human (P1) vs External Agent (P2) | `Off` (or not installed) | `P2` | `p2` |
| Local AI (P1) vs External Agent (P2) | `P1` | `P2` | `p2` |
| External Agent (P1) vs External Agent (P2) | `Off` | `AIvAI` | `both` |

---

## Connection Modes

Pick the mode that fits your setup (ordered from fastest test to most customizable):

### Mode 1: 10-Second Smoke Test (Built-in Heuristic Bot)

No API key and no MCP client required. Ideal for verifying a fresh install.

1. Click **`[F9]` -> `Open Kit`**.
2. Double-click **`launchers/start_heuristic_bot.bat`** (macOS/Linux: run `./launchers/start_heuristic_bot.sh` or `python python/examples/heuristic_bot.py --port 18765 --side p2`).
3. Confirm the **`[F9]`** overlay shows Connected, then start a Singleplayer match. The bot should immediately take over the selected side.

### Mode 2: OpenAI-Compatible LLM Bot (API Key or Local Ollama / vLLM)

1. Click **`[F9]` -> `Open Kit`** and double-click **`launchers/start_openai_llm_bot.bat`** (macOS/Linux: `./launchers/start_openai_llm_bot.sh`).
2. Enter `OPENAI_BASE_URL`, `OPENAI_MODEL`, and `OPENAI_API_KEY` when prompted (keys are never saved to disk).
3. Or run it directly from a shell:

```powershell
$env:OPENAI_BASE_URL = "https://api.openai.com/v1"
$env:OPENAI_API_KEY  = "your-api-key"
$env:OPENAI_MODEL    = "gpt-4o-mini"
python python/examples/openai_llm_bot.py --port 18765 --side p2
```

Common `OPENAI_BASE_URL` examples:
- **OpenAI**: `https://api.openai.com/v1`
- **DeepSeek**: `https://api.deepseek.com/v1`
- **OpenRouter**: `https://openrouter.ai/api/v1`
- **Ollama (local, no key)**: `http://127.0.0.1:11434/v1`

### Mode 3: MCP Clients — JSON (Antigravity / Claude Desktop / Cursor)

No `pip install` required.

1. Click **`[F9]` -> `Copy MCP`** (or open `mcp_config.json` in the kit folder).
2. Paste the entry into your MCP client configuration file and reload/restart the MCP server.

Example configuration:

```json
{
  "mcpServers": {
    "yomih-agent-bridge": {
      "command": "python",
      "args": ["-X", "utf8", "-u", "path/to/agent_bridge_kit/python/mcp_server.py", "--port", "18765", "--side", "p2"],
      "env": {
        "PYTHONUTF8": "1"
      }
    }
  }
}
```

3. Once the server is running, paste this starter prompt into your assistant (also saved in `QUICKSTART_AGENT_PROMPT.txt`):

```text
You are connected to Your Only Move Is HUSTLE via the yomih-agent-bridge MCP server.
Call get_status first to verify the connection and controlled side (p2).
Then call wait_for_turn to receive the first turn request.
On each turn, choose a legal action (matching payload_spec and optional di)
and call submit_and_wait to submit your move and wait for the next turn.
If a tool returns validation_error, fix the parameters and retry.
Stop and report the result when match_ended is returned.
```

Available MCP tools:
- `get_status` — connection state, controlled side, active pending turn summary, and `ended_match`.
- `wait_for_turn` — waits for the next actionable turn and returns `request_id`, `observation`, and `legal_actions` (or `match_ended` with `match_id`, `winner`, and `total_turns` when available).
- `submit_action` — validates `action`, `data` against `payload_spec`, and `di`, then sends the decision to the game (returns structured `validation_error` so the AI can self-correct).
- `submit_and_wait` — validates and submits the current decision, then immediately waits for the next actionable turn in a single tool call.

By default, `mcp_server.py` returns lossless compact `observation` snapshots and `legal_actions` specs to reduce token usage (pass `--no-compact` to return raw payloads).

### Mode 4: OpenAI Codex (`~/.codex/config.toml`, TOML Format)

Codex uses **TOML** instead of JSON. After opening **`[F9]`**, open **`codex_config.toml`** from the kit folder (`Open Kit`) and paste its block into `~/.codex/config.toml` (Windows: `%USERPROFILE%\.codex\config.toml`):

```toml
[mcp_servers.yomih-agent-bridge]
command = "python"
args = ["-X", "utf8", "-u", "C:/Users/<you>/AppData/Roaming/YourOnlyMoveIsHUSTLE/agent_bridge_kit/python/mcp_server.py", "--port", "18765", "--side", "p2"]
env = { PYTHONUTF8 = "1" }
```

Three important Codex rules:
- `args` must be a **TOML array of separate strings** — do not merge the script path and `--port` flags into one string.
- Set explicit env vars with **`env = { PYTHONUTF8 = "1" }`** — do not put `KEY=VALUE` entries into `env_vars` (which is a pass-through allowlist of env var names).
- On Windows, if `command = "python"` hits the Microsoft Store / `WindowsApps` alias and fails to launch inside Codex, replace `command` with the real `python.exe` path (using forward slashes, e.g. `C:/Users/<you>/AppData/Local/Python/pythoncore-3.13-64/python.exe`).

After saving `config.toml`, restart the MCP server in Codex and send the starter prompt from Mode 3.

### Mode 5: Custom Python Agent SDK (`yomih_agent_sdk`)

Write your own agent in ~15 lines using Python 3.10+ stdlib only:

```python
from yomih_agent_sdk import Decision, SyncAgent, TurnRequest, run_agent

class MyAgent(SyncAgent):
    policy_id = "custom/my_agent"

    def decide_sync(self, turn: TurnRequest) -> Decision:
        move = turn.find_action("Wait") or turn.legal_actions[0]
        return Decision(action=move["action"])

run_agent(MyAgent(), port=18765, side="p2")
```

---

## Troubleshooting

- **Port `18765` already in use / client cannot connect**: Only one MCP server or launcher bot can listen on `127.0.0.1:18765` at a time. Disable any other active MCP client (or stop lingering `python` `mcp_server.py` processes), or change the port in both **`[F9]`** and `--port`.
- **Red side-conflict warning in `[F9]`**: Both `YomiGeminekoAI` (`[F8]`) and `YomiGeminekoAgentBridge` (`[F9]`) default to `P2`. Set **`[F8]`** Mode to `Off` (or `P1` for Local AI vs External Agent).
- **Windows `python` opens Microsoft Store or fails inside sandboxed apps**: Install Python 3.10+ from python.org and, if needed, point MCP `command` to the real `python.exe` path rather than `WindowsApps/python.exe`.
- **Web chat apps cannot connect**: Browser-only chat interfaces (such as web ChatGPT, Claude, or Gemini) cannot reach localhost `127.0.0.1:18765`. Use a local MCP client (Antigravity, Claude Desktop, Cursor, or Codex) or run `launchers/start_openai_llm_bot.bat`.
- **Slow LLM turns timing out**: Set **`[F9]`** Timeout behavior to `Wait` so the game waits for slow reasoning responses.

## Protocol Summary (`v2`)

All WebSocket messages are UTF-8 JSON envelopes:

```json
{"type": "...", "version": "v2", "ts": "2026-12-31T00:00:00Z", "payload": {}}
```

- Mod -> Agent: `hello`, `decision_request`, `match_ended`
- Agent -> Mod: `hello_ack`, `action_decision`

## Build & Verification

```powershell
python extensions/agent-bridge/build_extension.py
python -m unittest discover -s extensions/agent-bridge/python/tests -v
```

---

## 中文使用指南

**YomiGeminekoAgentBridge** 是搭配 `YomiGeminekoAI`（或单独运行）的**可选外部智能体桥接拓展**，让 MCP 助手、OpenAI 兼容大模型或自定义 Python 脚本可以直接在单机模式中接管角色对战。

- **本体零污染**：基础 Mod `YomiGeminekoAI` 依然保持 100% 离线零联网代码；本拓展作为独立可选 Mod 存在。
- **双安全锁**：仅限单人模式（联机/观战/回放自动禁用），且只允许本机回环地址（`127.0.0.1` / `localhost` / `::1`）。
- **Python 零第三方依赖**：WebSocket `v2` 服务端、MCP stdio 服务、Python SDK 与 LLM 示例 Bot 全部仅用 Python 3.10+ 标准库编写，无需 `pip install`。

### 环境准备与安装

1. 确认已安装 **Python 3.10+**（Windows 终端输入 `python --version` 应正常输出版本号，而不是弹出微软商店）。
2. 从 [GitHub Releases](https://github.com/CAS-Mercury/yomi-hustle-local-ai/releases) 下载 `YomiGeminekoAgentBridge.zip`，放入 `<YourOnlyMoveIsHUSTLE>/mods/`。
3. 启动游戏进入**单人模式**，按 **`F9`** 展开面板：
   - **Mode**：`Off` / `P2` / `P1` / `AIvAI`（默认 `P2`）。
   - **Port**：本机回环端口（默认 `18765`，地址 `ws://127.0.0.1:18765`）。
   - **Timeout**：`Wait`（推荐给大模型与 MCP 助手，避免思考慢时被强制跳过）或 `Fallback`。
   - **Kit: `Copy MCP`**：自动释放内置工具箱到 `%APPDATA%\YourOnlyMoveIsHUSTLE\agent_bridge_kit\`（macOS/Linux 为 Godot `user://agent_bridge_kit/`），生成匹配当前端口与阵营的 `mcp_config.json` 与 `codex_config.toml`，并把 `mcp_config.json` 复制到剪贴板。
   - **Kit: `Open Kit`**：直接打开上述工具箱目录，内含 `README.md`、`mcp_config.json`、`codex_config.toml`、`QUICKSTART_AGENT_PROMPT.txt`、`python/`、`launchers/`。

### 与本体 `[F8]` 搭配方式

| 对战组合 | `[F8]` 本地 AI | `[F9]` 桥接拓展 | 外部 `--side` |
| --- | --- | --- | --- |
| 玩家 (P1) vs 外部智能体 (P2) | `Off`（或未安装） | `P2` | `p2` |
| 本地 AI (P1) vs 外部智能体 (P2) | `P1` | `P2` | `p2` |
| 外部智能体 (P1) vs 外部智能体 (P2) | `Off` | `AIvAI` | `both` |

### 五种接入方式（从最简单到最灵活）

1. **方式 1：10 秒冒烟测试（内置启发式 Bot，无需 Key / 无需 MCP）**
   - 在 `[F9]` 点击 **`Open Kit`**，双击 **`launchers/start_heuristic_bot.bat`**（macOS/Linux 运行 `./launchers/start_heuristic_bot.sh`）。
   - 看到 `[F9]` 状态变绿已连接后进入单人对战，Bot 就会自动接管对应角色。
2. **方式 2：OpenAI 兼容大模型 Bot（API Key 或本地 Ollama / vLLM）**
   - 双击 **`launchers/start_openai_llm_bot.bat`**（或 `.sh`），按提示填入 `OPENAI_BASE_URL`、`OPENAI_MODEL`、`OPENAI_API_KEY`（Key 不会保存到磁盘）。
   - 常用地址：OpenAI `https://api.openai.com/v1`、DeepSeek `https://api.deepseek.com/v1`、OpenRouter `https://openrouter.ai/api/v1`、本地 Ollama `http://127.0.0.1:11434/v1`。
3. **方式 3：MCP 客户端 — JSON（Antigravity / Claude Desktop / Cursor）**
   - 在 `[F9]` 点击 **`Copy MCP`**，粘贴到客户端 MCP 配置中并重启/刷新 MCP 服务。
   - 然后把 **`QUICKSTART_AGENT_PROMPT.txt`** 里的开场指令发给助手即可（让它先调 `get_status`，再循环 `wait_for_turn` / `submit_and_wait` 直到 `match_ended`）。
   - 可用工具：`get_status`、`wait_for_turn`、`submit_action`、`submit_and_wait`（默认启用无损压缩，传 `--no-compact` 可返回原始数据）。
4. **方式 4：OpenAI Codex（`~/.codex/config.toml`，TOML 格式）**
   - Codex 使用 TOML 而非 JSON。点击 **`Open Kit`** 打开自动生成的 **`codex_config.toml`**，将整段内容粘贴到 `~/.codex/config.toml`（Windows：`%USERPROFILE%\.codex\config.toml`）。
   - 三个关键注意点：
     - `args` 必须是独立的 TOML 字符串数组，**不要**把脚本路径和 `--port` 拼成同一串字符串。
     - 环境变量写法是 **`env = { PYTHONUTF8 = "1" }`**，**不要**把 `KEY=VALUE` 写进 `env_vars`。
     - Windows 下如果 `command = "python"` 在 Codex 中启动失败，请改成真实 `python.exe` 完整路径（正斜杠，避开 `WindowsApps/python.exe` 别名）。
   - 保存后重启 Codex 的 MCP 服务，再发送方式 3 的开场指令即可。
5. **方式 5：自定义 Python Agent SDK**
   - 直接导入 `yomih_agent_sdk`（见上方英文示例代码），约 15 行即可接入自定义策略或强化学习脚本。

### 常见问题

- **端口 `18765` 被占用 / 连不上**：同一时间只能有一个 MCP 客户端或启动器监听 `127.0.0.1:18765`。请先关闭其他占用的客户端（或结束残留的 `mcp_server.py` 进程），或者同时修改 `[F9]` 面板端口与 `--port`。
- **`[F9]` 出现阵营冲突红灯告警**：`[F8]` 与 `[F9]` 默认都控 `P2`，把 `[F8]` 切到 `Off` 或 `P1` 即可。
- **Windows 下 `python` 弹出微软商店或在沙盒客户端里启动失败**：请从 python.org 安装 Python 3.10+，并把配置里的 `command` 指向真实的 `python.exe` 路径。
- **网页版对话客户端无法连接**：浏览器版 ChatGPT / Claude / Gemini 无法直连本机 `127.0.0.1:18765`，请使用本地 MCP 客户端或运行 `launchers/start_openai_llm_bot.bat`。
- **大模型思考较慢导致超时**：把 `[F9]` 的 Timeout 设为 `Wait`。

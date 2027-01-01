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
  - Supports **Local AI (P1) vs External Agent (P2)** or **Human (P1) vs External Agent (P2)** or **Dual External Agent (`AIvAI`)**.

## Quick Start (One-Click Bundled Kit)

`YomiGeminekoAgentBridge.zip` now bundles the full Python kit, `README.md`, and one-click launchers directly inside the mod archive.

1. Download `YomiGeminekoAgentBridge.zip` from [GitHub Releases](https://github.com/CAS-Mercury/yomi-hustle-local-ai/releases).
2. Place `YomiGeminekoAgentBridge.zip` into `<YourOnlyMoveIsHUSTLE>/mods/`.
3. Launch the game and enter **Singleplayer**. Press **`F9`** to expand the Agent Bridge panel (default endpoint: `ws://127.0.0.1:18765`, mode: `P2`).
4. If `YomiGeminekoAI` is also installed, set its **`[F8]`** Mode to `Off` (or `P1` if you want Local AI vs External Agent).
5. Use the bundled **`Kit:`** buttons inside **`[F9]`**:
   - **`Copy MCP`** — extracts the kit (if needed) to `%APPDATA%\YourOnlyMoveIsHUSTLE\agent_bridge_kit\` (macOS/Linux: Godot `user://agent_bridge_kit/`), writes a ready-to-use `mcp_config.json` matching the current port/side, and copies that JSON directly to your clipboard.
   - **`Open Kit`** — opens `%APPDATA%\YourOnlyMoveIsHUSTLE\agent_bridge_kit\`, containing `README.md`, `mcp_config.json`, `QUICKSTART_AGENT_PROMPT.txt`, `python/`, and `launchers/`.
6. Paste the copied MCP config into a local MCP client (Antigravity, Claude Desktop, Cursor, or Codex), **or** double-click a launcher in `launchers/` (`start_openai_llm_bot.bat` / `start_heuristic_bot.bat`).

> **Note:** Browser-only chat interfaces (such as web ChatGPT) cannot connect directly to localhost `127.0.0.1:18765`. Use a local MCP client or run `launchers/start_openai_llm_bot.bat` with an API key (or local Ollama/vLLM).

---

### Mode 1: MCP Server (Antigravity / Claude Desktop / Cursor)

No `pip install` required. Add this entry to your MCP client config (replace the script path):

```json
{
  "mcpServers": {
    "yomih-agent-bridge": {
      "command": "python",
      "args": ["-u", "path/to/extensions/agent-bridge/python/mcp_server.py", "--port", "18765", "--side", "p2"]
    }
  }
}
```

Available MCP tools:
- `get_status` — connection state, controlled side, and active pending turn summary.
- `wait_for_turn` — waits for the next actionable turn and returns `request_id`, `observation`, and `legal_actions` (or `match_ended` with `match_id`, `winner`, and `total_turns` when available).
- `submit_action` — validates `action`, `data` against `payload_spec`, and `di`, then sends the decision to the game (returns structured `validation_error` so the AI can self-correct).
- `submit_and_wait` — validates and submits the current decision, then immediately waits for the next actionable turn in a single tool call.

By default, `mcp_server.py` returns lossless compact `observation` snapshots and `legal_actions` specs to reduce token usage (pass `--no-compact` to return raw payloads).

### Mode 2: Custom Python Agent SDK

Run the built-in heuristic example:

```powershell
python extensions/agent-bridge/python/examples/heuristic_bot.py --port 18765 --side p2
```

Write your own agent in ~15 lines:

```python
from yomih_agent_sdk import Decision, SyncAgent, TurnRequest, run_agent

class MyAgent(SyncAgent):
    policy_id = "custom/my_agent"

    def decide_sync(self, turn: TurnRequest) -> Decision:
        move = turn.find_action("Wait") or turn.legal_actions[0]
        return Decision(action=move["action"])

run_agent(MyAgent(), port=18765, side="p2")
```

### Mode 3: OpenAI-Compatible LLM Bot

Works with OpenAI, DeepSeek, Gemini OpenAI-compatible endpoints, OpenRouter, Ollama, or vLLM:

```powershell
$env:OPENAI_BASE_URL = "https://api.openai.com/v1"
$env:OPENAI_API_KEY  = "your-api-key"
$env:OPENAI_MODEL    = "gpt-4o-mini"
python extensions/agent-bridge/python/examples/openai_llm_bot.py --port 18765 --side p2
```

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

## 中文简介

**YomiGeminekoAgentBridge** 是搭配 `YomiGeminekoAI`（或单独运行）的**可选外部智能体桥接拓展**，让 MCP 助手、OpenAI 兼容大模型或自定义 Python 脚本可以直接在单机模式中接管角色对战。

- **本体零污染**：基础 Mod `YomiGeminekoAI` 依然保持 100% 离线零联网代码；本拓展作为独立可选 Mod 存在。
- **双安全锁**：仅限单人模式（联机/观战/回放自动禁用），且只允许本机回环地址（`127.0.0.1` / `localhost` / `::1`）。
- **快捷键 `[F9]`**：状态条自动堆叠在本体 `[F8]` 面板正下方，若两侧控制角色重叠会主动红灯告警，支持 **本地 AI (P1) vs 外部智能体 (P2)**。
- **Python 零第三方依赖**：WebSocket `v2` 服务端、MCP stdio 服务、Python SDK 与 LLM 示例 Bot 全部仅用 Python 3.10+ 标准库编写，开箱即用。
- **一键内置工具箱**：`YomiGeminekoAgentBridge.zip` 已内置 `README.md`、`python/`、`launchers/` 启动脚本。游戏内按 **`[F9]`**：
  - 点击 **`Copy MCP`** 自动释放工具箱到 `%APPDATA%\YourOnlyMoveIsHUSTLE\agent_bridge_kit\`，生成匹配当前端口与阵营的 `mcp_config.json` 并直接复制到剪贴板。
  - 点击 **`Open Kit`** 直接打开该文件夹，内含 `README.md`、`mcp_config.json`、`QUICKSTART_AGENT_PROMPT.txt` 和可双击启动的 `launchers/start_openai_llm_bot.bat` / `launchers/start_heuristic_bot.bat`。
- **提醒**：网页版对话客户端（如浏览器版 ChatGPT）无法直连本机 `127.0.0.1:18765`；请使用本地 MCP 客户端（Antigravity / Claude Desktop / Cursor / Codex），或双击 `start_openai_llm_bot.bat` 填入 API Key（或本地 Ollama/vLLM）运行。

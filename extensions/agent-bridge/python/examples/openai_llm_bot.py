# -*- coding: utf-8 -*-
"""Zero-dependency OpenAI-compatible LLM agent for YomiGeminekoAgentBridge.

Supports any OpenAI-compatible Chat Completions API via environment variables:
  OPENAI_API_KEY   API key (optional for local Ollama / vLLM endpoints)
  OPENAI_BASE_URL  Base URL (default: https://api.openai.com/v1)
  OPENAI_MODEL     Model name (default: gpt-4o-mini)
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import os
import sys
import urllib.request
from pathlib import Path
from typing import Any

SDK_ROOT = Path(__file__).resolve().parent.parent
if str(SDK_ROOT) not in sys.path:
    sys.path.insert(0, str(SDK_ROOT))

from yomih_agent_sdk import BaseAgent, Decision, TurnRequest, run_agent, validate_action_data  # noqa: E402

LOG = logging.getLogger("yomih_llm_bot")

SYSTEM_PROMPT = (
    "You are playing Your Only Move Is HUSTLE. Pick ONE legal action from legal_actions. "
    "Respond with strict JSON only: "
    '{"action": "<exact name>", "data": <object or null>, "di": {"x": int, "y": int} or null, "feint": false, "reverse": false}.'
)


def _extract_json_object(text: str) -> dict[str, Any]:
    stripped = text.strip()
    if stripped.startswith("```"):
        lines = stripped.splitlines()
        if lines and lines[0].startswith("```"):
            lines = lines[1:]
        if lines and lines[-1].strip() == "```":
            lines = lines[:-1]
        stripped = "\n".join(lines).strip()
    start = stripped.find("{")
    end = stripped.rfind("}")
    if start == -1 or end == -1 or end <= start:
        raise ValueError("No JSON object found in LLM response")
    parsed = json.loads(stripped[start : end + 1])
    if not isinstance(parsed, dict):
        raise ValueError("LLM response JSON must be an object")
    return parsed


def call_chat_completions(
    base_url: str,
    api_key: str,
    model: str,
    user_prompt: str,
    timeout_seconds: float = 30.0,
) -> str:
    url = base_url.rstrip("/") + "/chat/completions"
    body = json.dumps(
        {
            "model": model,
            "temperature": 0.2,
            "messages": [
                {"role": "system", "content": SYSTEM_PROMPT},
                {"role": "user", "content": user_prompt},
            ],
        }
    ).encode("utf-8")
    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"
    req = urllib.request.Request(url, data=body, headers=headers, method="POST")
    with urllib.request.urlopen(req, timeout=timeout_seconds) as resp:
        payload = json.loads(resp.read().decode("utf-8"))
    return str(payload["choices"][0]["message"]["content"])


def build_prompt(turn: TurnRequest) -> str:
    compact_moves = [
        {
            "action": m.get("action"),
            "payload_spec": m.get("payload_spec", {}),
            "supports": m.get("supports", {}),
        }
        for m in turn.legal_actions[:60]
    ]
    return json.dumps(
        {
            "player_id": turn.player_id,
            "observation": turn.observation,
            "legal_actions": compact_moves,
        },
        ensure_ascii=False,
    )


def _fallback_decision(turn: TurnRequest, reason: str) -> Decision:
    safe_names = ["Wait", "Hold", "Block", "WalkForward"]
    for name in safe_names:
        move = turn.find_action(name)
        if move is not None and not move.get("payload_spec"):
            return Decision(action=name, notes=f"fallback:{reason}")
    for move in turn.legal_actions:
        if not move.get("payload_spec"):
            return Decision(action=str(move["action"]), notes=f"fallback:{reason}")
    first = turn.legal_actions[0]
    return Decision(action=str(first["action"]), notes=f"fallback:{reason}")


class OpenAILLMAgent(BaseAgent):
    policy_id = "example/openai_llm"

    def __init__(self, base_url: str, api_key: str, model: str, timeout_seconds: float = 30.0) -> None:
        self.base_url = base_url
        self.api_key = api_key
        self.model = model
        self.timeout_seconds = timeout_seconds

    async def decide(self, turn: TurnRequest) -> Decision:
        prompt = build_prompt(turn)
        try:
            content = await asyncio.to_thread(
                call_chat_completions,
                self.base_url,
                self.api_key,
                self.model,
                prompt,
                self.timeout_seconds,
            )
            obj = _extract_json_object(content)
            action = str(obj.get("action", ""))
            move = turn.find_action(action)
            if move is None:
                return _fallback_decision(turn, "unknown_action")
            data = validate_action_data(move.get("payload_spec", {}), obj.get("data"))
            di = obj.get("di") if isinstance(obj.get("di"), dict) else None
            return Decision(
                action=action,
                data=data,
                di=di,
                feint=bool(obj.get("feint", False)),
                reverse=bool(obj.get("reverse", False)),
                notes=f"llm:{self.model}",
            )
        except Exception as exc:
            LOG.warning("LLM decision failed (%s); using safe fallback", exc)
            return _fallback_decision(turn, "error")


def main() -> int:
    parser = argparse.ArgumentParser(description="Run OpenAI-compatible LLM agent")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18765)
    parser.add_argument("--side", choices=("p1", "p2", "both"), default="p2")
    parser.add_argument("--base-url", default=os.environ.get("OPENAI_BASE_URL", "https://api.openai.com/v1"))
    parser.add_argument("--api-key", default=os.environ.get("OPENAI_API_KEY", ""))
    parser.add_argument("--model", default=os.environ.get("OPENAI_MODEL", "gpt-4o-mini"))
    args = parser.parse_args()

    agent = OpenAILLMAgent(base_url=args.base_url, api_key=args.api_key, model=args.model)
    run_agent(agent, host=args.host, port=args.port, side=args.side)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

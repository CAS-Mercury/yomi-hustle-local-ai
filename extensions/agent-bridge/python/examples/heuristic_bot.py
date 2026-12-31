# -*- coding: utf-8 -*-
"""Example custom Python agent built on yomih_agent_sdk."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import Any

SDK_ROOT = Path(__file__).resolve().parent.parent
if str(SDK_ROOT) not in sys.path:
    sys.path.insert(0, str(SDK_ROOT))

from yomih_agent_sdk import Decision, SyncAgent, TurnRequest, run_agent  # noqa: E402


def _default_param_value(schema: dict[str, Any]) -> Any:
    if "enum" in schema and isinstance(schema["enum"], list) and schema["enum"]:
        return schema["enum"][0]
    t = schema.get("type")
    if t == "integer":
        return int(schema.get("minimum", 0))
    if t == "number":
        return float(schema.get("minimum", 0.0))
    if t == "boolean":
        return False
    if t in ("string", "direction"):
        return "Forward"
    if t == "object":
        props = schema.get("properties", {})
        if "x" in props and "y" in props:
            return {"x": 100, "y": 0}
        return {k: _default_param_value(v) for k, v in props.items() if isinstance(v, dict)}
    return None


def _build_minimal_data(payload_spec: dict[str, Any]) -> dict[str, Any] | None:
    if not payload_spec:
        return None
    props = payload_spec.get("properties", {})
    if not props and all(isinstance(v, dict) for v in payload_spec.values()):
        props = payload_spec
    if not props:
        return None
    required = payload_spec.get("required") or list(props.keys())
    return {
        key: _default_param_value(props[key])
        for key in required
        if key in props and isinstance(props[key], dict)
    }


class HeuristicAgent(SyncAgent):
    """Simple distance-aware example agent."""

    policy_id = "example/heuristic"

    def decide_sync(self, turn: TurnRequest) -> Decision:
        fighters = turn.observation.get("fighters", [])
        me = next((f for f in fighters if f.get("id") == turn.player_id), None)
        opp = next((f for f in fighters if f.get("id") != turn.player_id), None)
        dist = 150
        if me and opp:
            mx, my = me["position"]["x"], me["position"]["y"]
            ox, oy = opp["position"]["x"], opp["position"]["y"]
            dist = abs(ox - mx) + abs(oy - my)

        preferred = (
            ["Grab", "Jab", "Slash", "HSlash", "Block", "Wait"]
            if dist < 90
            else ["DashForward", "ForwardDash", "WalkForward", "Shuriken", "Wait"]
        )
        chosen = None
        for name in preferred:
            chosen = turn.find_action(name)
            if chosen is not None:
                break
        if chosen is None:
            chosen = turn.legal_actions[0]

        data = _build_minimal_data(chosen.get("payload_spec", {}))
        di = {"x": -100, "y": 0} if chosen.get("supports", {}).get("di") else None
        return Decision(action=chosen["action"], data=data, di=di, notes=f"dist={dist}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Run example heuristic agent")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18765)
    parser.add_argument("--side", choices=("p1", "p2", "both"), default="p2")
    args = parser.parse_args()
    run_agent(HeuristicAgent(), host=args.host, port=args.port, side=args.side)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

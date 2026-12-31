# -*- coding: utf-8 -*-
"""Protocol v2 envelope helpers and pure-stdlib action payload validation."""

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Any

PROTOCOL_VERSION = "v2"
Obj = dict[str, Any]


def encode_envelope(msg_type: str, payload: Obj, version: str = PROTOCOL_VERSION) -> str:
    envelope = {
        "type": msg_type,
        "version": version,
        "ts": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "payload": payload,
    }
    return json.dumps(envelope, ensure_ascii=False, allow_nan=False, separators=(",", ":"))


def _reject_constant(value: str) -> None:
    raise ValueError(f"Invalid JSON number constant: {value}")


def decode_envelope(raw: str | bytes) -> tuple[str, Obj]:
    msg = json.loads(raw, parse_constant=_reject_constant)
    if not isinstance(msg, dict) or msg.get("version") != PROTOCOL_VERSION:
        raise ValueError(f"Expected a {PROTOCOL_VERSION} envelope object")
    msg_type = msg.get("type")
    payload = msg.get("payload")
    if not isinstance(msg_type, str) or not isinstance(payload, dict):
        raise ValueError("Envelope must contain string 'type' and object 'payload'")
    return msg_type, payload


def build_hello_ack(
    daemon_version: str = "yomih-agent-sdk/1.0.0",
    policy_mapping: Obj | None = None,
    decision_timeout_ms: int = 120_000,
) -> Obj:
    return {
        "accepted_protocol_version": PROTOCOL_VERSION,
        "accepted_schema_version": PROTOCOL_VERSION,
        "daemon_version": daemon_version,
        "policy_mapping": policy_mapping or {"p1": "human", "p2": "external_agent"},
        "config": {"decision_timeout_ms": int(decision_timeout_ms)},
    }


def valid_di(value: Any) -> Obj | None:
    if (
        isinstance(value, dict)
        and set(value.keys()) == {"x", "y"}
        and all(type(v) is int and -100 <= v <= 100 for v in value.values())
    ):
        return {"x": value["x"], "y": value["y"]}
    return None


def _is_int(value: Any) -> bool:
    return type(value) is int


def _is_number(value: Any) -> bool:
    return type(value) in (int, float)


def _check_schema(schema: Obj, value: Any, path: str = "data") -> None:
    enum_vals = schema.get("enum")
    if isinstance(enum_vals, list) and value not in enum_vals:
        raise ValueError(f"{path} must be one of {enum_vals}, got {value!r}")

    expected_type = schema.get("type")
    if expected_type is None:
        return

    if expected_type == "direction":
        if not isinstance(value, str):
            raise ValueError(f"{path} must be a direction string, got {type(value).__name__}")
        return
    if expected_type == "string":
        if not isinstance(value, str):
            raise ValueError(f"{path} must be a string, got {type(value).__name__}")
        return
    if expected_type == "boolean":
        if not isinstance(value, bool):
            raise ValueError(f"{path} must be a boolean, got {type(value).__name__}")
        return
    if expected_type == "integer":
        if not _is_int(value):
            raise ValueError(f"{path} must be an integer, got {type(value).__name__}")
        if "minimum" in schema and value < schema["minimum"]:
            raise ValueError(f"{path} must be >= {schema['minimum']}, got {value}")
        if "maximum" in schema and value > schema["maximum"]:
            raise ValueError(f"{path} must be <= {schema['maximum']}, got {value}")
        return
    if expected_type == "number":
        if not _is_number(value):
            raise ValueError(f"{path} must be a number, got {type(value).__name__}")
        if "minimum" in schema and value < schema["minimum"]:
            raise ValueError(f"{path} must be >= {schema['minimum']}, got {value}")
        if "maximum" in schema and value > schema["maximum"]:
            raise ValueError(f"{path} must be <= {schema['maximum']}, got {value}")
        return
    if expected_type == "array":
        if not isinstance(value, list):
            raise ValueError(f"{path} must be an array, got {type(value).__name__}")
        item_schema = schema.get("items")
        if isinstance(item_schema, dict):
            for idx, item in enumerate(value):
                _check_schema(item_schema, item, f"{path}[{idx}]")
        return
    if expected_type == "object":
        if not isinstance(value, dict):
            raise ValueError(f"{path} must be an object, got {type(value).__name__}")
        props = schema.get("properties")
        required = schema.get("required")
        if isinstance(required, list):
            for req in required:
                if req not in value:
                    raise ValueError(f"{path}.{req} is required")
        if isinstance(props, dict):
            allow_extra = schema.get("additionalProperties", True)
            for key, val in value.items():
                if key in props:
                    if isinstance(props[key], dict):
                        _check_schema(props[key], val, f"{path}.{key}")
                elif allow_extra is False:
                    raise ValueError(f"{path}.{key} is not allowed")


def validate_action_data(payload_spec: Obj, data: Obj | None) -> Obj | None:
    """Validate action parameters against a move's payload_spec."""
    if not payload_spec:
        if data:
            raise ValueError("This action accepts no parameters; omit data or pass null.")
        return None

    spec = payload_spec
    if "properties" not in spec and "type" not in spec and all(
        isinstance(v, dict) for v in spec.values()
    ):
        spec = {"type": "object", "properties": spec, "additionalProperties": False}

    target = {} if data is None else data
    _check_schema(spec, target, "data")
    return data


def build_decision_payload(
    request: Obj,
    action: str,
    data: Obj | None = None,
    di: Obj | None = None,
    feint: bool = False,
    reverse: bool = False,
    policy_id: str = "external_agent",
    notes: str = "",
) -> Obj:
    legal_actions = request.get("legal_actions", [])
    move = next((m for m in legal_actions if m.get("action") == action), None)
    if move is None:
        raise ValueError(f"Action {action!r} is not in legal_actions (case-sensitive).")
    supports = move.get("supports", {})
    payload: Obj = {
        "match_id": request["match_id"],
        "turn_id": request["turn_id"],
        "player_id": request["player_id"],
        "policy_id": policy_id,
        "action": move["action"],
        "data": validate_action_data(move.get("payload_spec", {}), data),
        "extra": {
            "di": valid_di(di) if supports.get("di") is True else None,
            "feint": bool(supports.get("feint") is True and feint is True),
            "reverse": bool(supports.get("reverse") is True and reverse is True),
            "prediction": None,
        },
    }
    if notes:
        payload["notes"] = str(notes)[:160]
    return payload

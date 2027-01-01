# -*- coding: utf-8 -*-
"""Validate and package the optional YomiGeminekoAgentBridge companion mod."""

from __future__ import annotations

import ast
import hashlib
import json
import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent
MOD_DIR = ROOT / "YomiGeminekoAgentBridge"
ZIP_PATH = ROOT / "YomiGeminekoAgentBridge.zip"

EXPECTED_FILES = [
    "_metadata",
    "config/default_config.json",
    "modmain.gd",
    "bridge/ActionApplier.gd",
    "bridge/BridgeClient.gd",
    "bridge/BridgeTurnHook.gd",
    "bridge/DecisionValidator.gd",
    "bridge/FallbackHandler.gd",
    "bridge/IdentifierFactory.gd",
    "bridge/KitExporter.gd",
    "bridge/LegalActionBuilder.gd",
    "bridge/ObservationBuilder.gd",
    "bridge/ProtocolCodec.gd",
    "bridge/RuntimeCompatibility.gd",
    "ui/BridgeOptions.gd",
]

KIT_BUNDLED_FILES = [
    ("README.md", "README.md"),
    ("python/mcp_server.py", "python/mcp_server.py"),
    ("python/yomih_agent_sdk/__init__.py", "python/yomih_agent_sdk/__init__.py"),
    ("python/yomih_agent_sdk/protocol.py", "python/yomih_agent_sdk/protocol.py"),
    ("python/yomih_agent_sdk/server.py", "python/yomih_agent_sdk/server.py"),
    ("python/yomih_agent_sdk/ws_server.py", "python/yomih_agent_sdk/ws_server.py"),
    ("python/examples/heuristic_bot.py", "python/examples/heuristic_bot.py"),
    ("python/examples/openai_llm_bot.py", "python/examples/openai_llm_bot.py"),
    ("launchers/start_heuristic_bot.bat", "launchers/start_heuristic_bot.bat"),
    ("launchers/start_openai_llm_bot.bat", "launchers/start_openai_llm_bot.bat"),
    ("launchers/start_heuristic_bot.sh", "launchers/start_heuristic_bot.sh"),
    ("launchers/start_openai_llm_bot.sh", "launchers/start_openai_llm_bot.sh"),
]

FORBIDDEN_SUBSTRINGS = [
    ".is_empty()",
    "is_finite(",
    "/tmp/",
    "YomiLLMBridge",
]

LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}


def strip_strings_and_comments(text: str) -> str:
    """Replace string literals and comments with spaces while keeping newlines."""
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "#":
            while i < n and text[i] != "\n":
                out.append(" ")
                i += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            if text[i : i + 3] == quote * 3:
                out.append("   ")
                i += 3
                while i < n and text[i : i + 3] != quote * 3:
                    out.append("\n" if text[i] == "\n" else " ")
                    i += 1
                if i < n:
                    out.append("   ")
                    i += 3
                continue
            out.append(" ")
            i += 1
            while i < n and text[i] != quote:
                if text[i] == "\\" and i + 1 < n:
                    out.append("  ")
                    i += 2
                else:
                    out.append("\n" if text[i] == "\n" else " ")
                    i += 1
            if i < n:
                out.append(" ")
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def validate_json() -> None:
    meta = json.loads((MOD_DIR / "_metadata").read_text(encoding="utf-8"))
    for key in ("name", "friendly_name", "description", "author", "version", "id", "client_side"):
        if key not in meta:
            raise AssertionError(f"_metadata missing required key: {key}")
    if meta["id"] != "YomiGeminekoAgentBridge" or meta["client_side"] is not True:
        raise AssertionError("_metadata id/client_side mismatch")

    cfg = json.loads((MOD_DIR / "config" / "default_config.json").read_text(encoding="utf-8"))
    if cfg.get("ai_mode") not in ("off", "p2", "p1", "ai_vs_ai"):
        raise AssertionError(f"Invalid default ai_mode: {cfg.get('ai_mode')}")
    if str(cfg.get("host", "")).lower() not in LOOPBACK_HOSTS:
        raise AssertionError(f"Default host must be loopback, got: {cfg.get('host')}")
    port = cfg.get("port")
    if not isinstance(port, int) or port < 1 or port > 65535:
        raise AssertionError(f"Invalid default port: {port}")
    if cfg.get("timeout_behavior") not in ("wait", "fallback"):
        raise AssertionError(f"Invalid default timeout_behavior: {cfg.get('timeout_behavior')}")
    print("EXTENSION JSON VALIDATION: PASS")


def validate_gdscript() -> None:
    gd_files = sorted(MOD_DIR.rglob("*.gd"))
    if len(gd_files) != 13:
        raise AssertionError(f"Expected 13 .gd files, found {len(gd_files)}")

    errors: list[str] = []
    pair_map = {")": "(", "]": "[", "}": "{"}
    strict_files = {
        "modmain.gd",
        "bridge/BridgeClient.gd",
        "bridge/BridgeTurnHook.gd",
        "bridge/KitExporter.gd",
        "bridge/ProtocolCodec.gd",
        "bridge/RuntimeCompatibility.gd",
        "ui/BridgeOptions.gd",
    }

    for gd in gd_files:
        rel = gd.relative_to(MOD_DIR).as_posix()
        raw = gd.read_text(encoding="utf-8")
        lines = raw.splitlines()
        first_code = next((ln.strip() for ln in lines if ln.strip() and not ln.strip().startswith("#")), "")
        if not first_code.startswith("extends "):
            errors.append(f"{rel}: does not start with 'extends ...' (got {first_code!r})")

        cleaned = strip_strings_and_comments(raw)

        stack: list[tuple[str, int]] = []
        line_no = 1
        for ch in cleaned:
            if ch == "\n":
                line_no += 1
            elif ch in "([{":
                stack.append((ch, line_no))
            elif ch in ")]}":
                if not stack or stack[-1][0] != pair_map[ch]:
                    errors.append(f"{rel}:{line_no}: unbalanced '{ch}'")
                    break
                stack.pop()
        if stack:
            errors.append(f"{rel}:{stack[0][1]}: unclosed '{stack[0][0]}'")

        for bad in FORBIDDEN_SUBSTRINGS:
            if bad in raw:
                errors.append(f"{rel}: contains forbidden substring {bad!r}")

        if "**" in cleaned:
            errors.append(f"{rel}: contains Python '**' operator")

        for m in re.finditer(r"\b(None|True|False)\b", cleaned):
            ln = cleaned.count("\n", 0, m.start()) + 1
            errors.append(f"{rel}:{ln}: contains Python identifier {m.group(1)!r}")

        for m in re.finditer(
            r'load\(\s*(?:[A-Za-z_][A-Za-z0-9_]*|get_script\(\)\.resource_path\.get_base_dir\(\))\s*\+\s*"(/[^"]+\.gd)"\s*\)',
            raw,
        ):
            target_rel = m.group(1).lstrip("/")
            base_candidate = (gd.parent / target_rel).resolve()
            root_candidate = (MOD_DIR / target_rel).resolve()
            if not base_candidate.exists() and not root_candidate.exists():
                errors.append(f"{rel}: missing loaded script {m.group(1)!r}")

        if rel in strict_files:
            for m in re.finditer(r"\bvar\s+[A-Za-z_][A-Za-z0-9_]*\s*:=", cleaned):
                ln = cleaned.count("\n", 0, m.start()) + 1
                errors.append(f"{rel}:{ln}: avoid 'var ... :=' type inference in Godot 3.5.1")
            for m in re.finditer(r"\.pressed\s*=", cleaned):
                ln = cleaned.count("\n", 0, m.start()) + 1
                errors.append(f"{rel}:{ln}: use set_pressed_no_signal() instead of '.pressed ='")

    if errors:
        for e in errors:
            print(f"  ERROR: {e}")
        raise AssertionError(f"GDScript static checks failed with {len(errors)} error(s)")

    print(f"EXTENSION GDSCRIPT 3.5 STATIC CHECKS: PASS ({len(gd_files)} .gd files, 0 errors)")


def build_and_verify_zip() -> None:
    actual = sorted(p.relative_to(MOD_DIR).as_posix() for p in MOD_DIR.rglob("*") if p.is_file())
    if actual != sorted(EXPECTED_FILES):
        raise AssertionError(f"File set mismatch:\n  actual={actual}\n  expected={sorted(EXPECTED_FILES)}")

    meta = json.loads((MOD_DIR / "_metadata").read_text(encoding="utf-8"))
    kit_payloads: list[tuple[str, bytes]] = []
    hasher = hashlib.sha256()
    for kit_rel, src_rel in sorted(KIT_BUNDLED_FILES, key=lambda pair: pair[0]):
        src = ROOT / src_rel
        if not src.is_file():
            raise AssertionError(f"Missing kit bundled file: {src}")
        data = src.read_bytes()
        if kit_rel.endswith(".py"):
            ast.parse(data.decode("utf-8"), filename=kit_rel)
        elif kit_rel.endswith(".bat") or kit_rel.endswith(".sh"):
            try:
                data.decode("ascii")
            except UnicodeDecodeError as exc:
                raise AssertionError(f"Launcher must be pure ASCII: {kit_rel} ({exc})") from exc
        hasher.update(kit_rel.encode("utf-8"))
        hasher.update(b"\0")
        hasher.update(data)
        hasher.update(b"\0")
        kit_payloads.append((kit_rel, data))

    content_hash = hasher.hexdigest()[:16]
    manifest = {
        "kit_version": str(meta["version"]),
        "content_hash": content_hash,
        "files": [kit_rel for kit_rel, _ in KIT_BUNDLED_FILES],
    }
    manifest_bytes = (json.dumps(manifest, indent=2) + "\n").encode("utf-8")

    with zipfile.ZipFile(ZIP_PATH, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for rel in sorted(EXPECTED_FILES):
            src = MOD_DIR / rel
            arcname = f"YomiGeminekoAgentBridge/{rel}"
            zf.write(src, arcname=arcname)
        zf.writestr("YomiGeminekoAgentBridge/kit/manifest.json", manifest_bytes)
        for kit_rel, data in kit_payloads:
            zf.writestr(f"YomiGeminekoAgentBridge/kit/{kit_rel}", data)

    expected_count = len(EXPECTED_FILES) + 1 + len(KIT_BUNDLED_FILES)
    with zipfile.ZipFile(ZIP_PATH, "r") as zf:
        bad_entry = zf.testzip()
        if bad_entry is not None:
            raise AssertionError(f"ZIP CRC error in {bad_entry}")
        names = zf.namelist()
        if len(names) != expected_count:
            raise AssertionError(f"Expected {expected_count} ZIP entries, got {len(names)}")
        if any("\\" in n for n in names):
            raise AssertionError("ZIP contains Windows backslash paths")
        parsed_manifest = json.loads(zf.read("YomiGeminekoAgentBridge/kit/manifest.json").decode("utf-8"))
        if parsed_manifest.get("content_hash") != content_hash:
            raise AssertionError("ZIP kit manifest content_hash mismatch")
        for kit_rel in parsed_manifest.get("files", []):
            arcname = f"YomiGeminekoAgentBridge/kit/{kit_rel}"
            if arcname not in names:
                raise AssertionError(f"ZIP missing manifest entry: {arcname}")

    size = ZIP_PATH.stat().st_size
    print(f"EXTENSION ZIP BUILD & CRC CHECK: PASS ({ZIP_PATH.name}, {len(names)} entries, {size} bytes, testzip() == None)")


def main() -> int:
    validate_json()
    validate_gdscript()
    build_and_verify_zip()
    return 0


if __name__ == "__main__":
    sys.exit(main())

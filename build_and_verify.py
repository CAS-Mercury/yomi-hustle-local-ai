# -*- coding: utf-8 -*-
"""Validate, verify policy parity, and package YomiGeminekoAI.zip."""

from __future__ import annotations

import ast
import json
import os
import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent
MOD_DIR = ROOT / "YomiGeminekoAI"
ZIP_PATH = ROOT / "YomiGeminekoAI.zip"
SRC_POLICY = pathlib.Path(
    os.environ.get("YOMIH_POLICY_SRC", str(ROOT.parent / "yomih-gemineko-v2" / "yomih_policy.py"))
)

EXPECTED_FILES = [
    "_metadata",
    "config/default_config.json",
    "modmain.gd",
    "bridge/ActionApplier.gd",
    "bridge/ComboPlanner.gd",
    "bridge/DecisionValidator.gd",
    "bridge/FallbackHandler.gd",
    "bridge/IdentifierFactory.gd",
    "bridge/LegalActionBuilder.gd",
    "bridge/LocalPolicy.gd",
    "bridge/LocalTurnHook.gd",
    "bridge/ObservationBuilder.gd",
    "bridge/RuntimeCompatibility.gd",
    "ui/ModOptions.gd",
]

FORBIDDEN_SUBSTRINGS = [
    ".is_empty()",
    "is_finite(",
    "BridgeClient",
    "WebSocketClient",
    "127.0.0.1",
    "8766",
    "/tmp/",
    "YomiLLMBridge",
]

FORBIDDEN_IDENTIFIERS = {"None", "True", "False"}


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
            # Triple quotes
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
    if meta["id"] != "YomiGeminekoAI" or meta["client_side"] is not True:
        raise AssertionError("_metadata id/client_side mismatch")

    cfg = json.loads((MOD_DIR / "config" / "default_config.json").read_text(encoding="utf-8"))
    if cfg.get("ai_mode") not in ("off", "p2", "p1", "ai_vs_ai"):
        raise AssertionError(f"Invalid default ai_mode: {cfg.get('ai_mode')}")
    if cfg.get("difficulty") not in ("casual", "standard", "brutal"):
        raise AssertionError(f"Invalid default difficulty: {cfg.get('difficulty')}")
    if not isinstance(cfg.get("combo_planner"), bool):
        raise AssertionError(f"Invalid default combo_planner: {cfg.get('combo_planner')}")
    if cfg.get("fallback_mode") != "safe_continue":
        raise AssertionError(f"Invalid default fallback_mode: {cfg.get('fallback_mode')}")
    print("JSON VALIDATION: PASS")


def validate_gdscript() -> None:
    gd_files = sorted(MOD_DIR.rglob("*.gd"))
    if len(gd_files) != 12:
        raise AssertionError(f"Expected 12 .gd files, found {len(gd_files)}")

    errors: list[str] = []
    pair_map = {")": "(", "]": "[", "}": "{"}

    for gd in gd_files:
        rel = gd.relative_to(MOD_DIR).as_posix()
        raw = gd.read_text(encoding="utf-8")
        lines = raw.splitlines()
        first_code = next((ln.strip() for ln in lines if ln.strip() and not ln.strip().startswith("#")), "")
        if not first_code.startswith("extends "):
            errors.append(f"{rel}: does not start with 'extends ...' (got {first_code!r})")

        cleaned = strip_strings_and_comments(raw)

        # Balance check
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

        # Forbidden substrings (raw file)
        for bad in FORBIDDEN_SUBSTRINGS:
            if bad in raw:
                errors.append(f"{rel}: contains forbidden substring {bad!r}")

        # Forbidden '**' operator outside strings/comments
        if "**" in cleaned:
            errors.append(f"{rel}: contains Python '**' operator")

        # Forbidden standalone Python booleans/None outside strings/comments
        for m in re.finditer(r"\b(None|True|False)\b", cleaned):
            ln = cleaned.count("\n", 0, m.start()) + 1
            errors.append(f"{rel}:{ln}: contains Python identifier {m.group(1)!r}")

        # Check relative load(...) paths exist on disk
        for m in re.finditer(r'load\(\s*(?:[A-Za-z_][A-Za-z0-9_]*|get_script\(\)\.resource_path\.get_base_dir\(\))\s*\+\s*"(/[^"]+\.gd)"\s*\)', raw):
            target_rel = m.group(1).lstrip("/")
            base_candidate = (gd.parent / target_rel).resolve()
            root_candidate = (MOD_DIR / target_rel).resolve()
            if not base_candidate.exists() and not root_candidate.exists():
                errors.append(f"{rel}: missing loaded script {m.group(1)!r}")

        # Strict Godot 3.5.1 checks on newly authored scripts
        if rel in (
            "modmain.gd",
            "ui/ModOptions.gd",
            "bridge/ComboPlanner.gd",
            "bridge/LocalPolicy.gd",
            "bridge/LocalTurnHook.gd",
            "bridge/RuntimeCompatibility.gd",
        ):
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

    print(f"GDSCRIPT 3.5 STATIC CHECKS: PASS ({len(gd_files)} .gd files, 0 errors)")


def _load_py_constants() -> dict:
    tree = ast.parse(SRC_POLICY.read_text(encoding="utf-8"))
    names = [
        "TAGS",
        "_PROJECTILE_TYPES",
        "_IGNORED_OBJ_TYPES",
        "_CHAR_OWNED_OBJS",
        "_PROJ_SPAWN_ACTIONS",
        "_SUPER_THREAT_KEYWORDS",
        "_RUSH_THREAT_KEYWORDS",
        "_ATTACKING_KEYWORDS",
        "_SITUATION_WEIGHTS",
        "_NON_SCORED_TAGS",
    ]
    out = {}
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for t in node.targets:
                if isinstance(t, ast.Name) and t.id in names:
                    out[t.id] = ast.literal_eval(node.value)
        elif isinstance(node, ast.AnnAssign):
            if isinstance(node.target, ast.Name) and node.target.id in names:
                out[node.target.id] = ast.literal_eval(node.value)
    missing = set(names) - set(out.keys())
    if missing:
        raise AssertionError(f"Missing constants in yomih_policy.py: {sorted(missing)}")
    return out


def _extract_gd_const(text: str, name: str):
    m = re.search(rf"^const {re.escape(name)} := ", text, flags=re.M)
    if not m:
        raise AssertionError(f"Missing const {name} in LocalPolicy.gd")
    start = m.end()
    opener = text[start]
    closer = "}" if opener == "{" else "]"
    depth = 0
    in_str = False
    esc = False
    for i in range(start, len(text)):
        ch = text[i]
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            continue
        if ch == '"':
            in_str = True
        elif ch == opener:
            depth += 1
        elif ch == closer:
            depth -= 1
            if depth == 0:
                snippet = text[start : i + 1]
                # Remove trailing commas so JSON parser accepts GDScript literals.
                snippet = re.sub(r",\s*([}\]])", r"\1", snippet)
                return json.loads(snippet)
    raise AssertionError(f"Unclosed const {name} in LocalPolicy.gd")


def validate_policy_parity() -> None:
    gd_text = (MOD_DIR / "bridge" / "LocalPolicy.gd").read_text(encoding="utf-8")

    const_names = [
        "TAGS",
        "SITUATION_WEIGHTS",
        "PROJECTILE_TYPES",
        "IGNORED_OBJ_TYPES",
        "PROJ_SPAWN_ACTIONS",
        "SUPER_THREAT_KEYWORDS",
        "RUSH_THREAT_KEYWORDS",
        "ATTACKING_KEYWORDS",
        "NON_SCORED_TAGS",
        "CHAR_OWNED_OBJS",
    ]

    if not SRC_POLICY.exists():
        for name in const_names:
            _extract_gd_const(gd_text, name)
        print(
            "POLICY PARITY CHECK: SKIPPED "
            "(external reference yomih_policy.py not present; local LocalPolicy.gd constants parsed cleanly)"
        )
        return

    py = _load_py_constants()

    gd_tags = _extract_gd_const(gd_text, "TAGS")
    assert set(gd_tags.keys()) == set(py["TAGS"].keys()), "TAGS keys mismatch"
    for k, v in py["TAGS"].items():
        if set(gd_tags[k]) != set(v):
            raise AssertionError(f"TAGS[{k!r}] mismatch: gd={gd_tags[k]} py={sorted(v)}")

    gd_sit = _extract_gd_const(gd_text, "SITUATION_WEIGHTS")
    assert set(gd_sit.keys()) == set(py["_SITUATION_WEIGHTS"].keys()), "SITUATION_WEIGHTS bands mismatch"
    for band, wdict in py["_SITUATION_WEIGHTS"].items():
        assert set(gd_sit[band].keys()) == set(wdict.keys()), f"SITUATION_WEIGHTS[{band}] keys mismatch"
        for tk, tv in wdict.items():
            if abs(float(gd_sit[band][tk]) - float(tv)) > 1e-9:
                raise AssertionError(f"SITUATION_WEIGHTS[{band}][{tk}] mismatch")

    set_pairs = [
        ("PROJECTILE_TYPES", "_PROJECTILE_TYPES"),
        ("IGNORED_OBJ_TYPES", "_IGNORED_OBJ_TYPES"),
        ("PROJ_SPAWN_ACTIONS", "_PROJ_SPAWN_ACTIONS"),
        ("SUPER_THREAT_KEYWORDS", "_SUPER_THREAT_KEYWORDS"),
        ("RUSH_THREAT_KEYWORDS", "_RUSH_THREAT_KEYWORDS"),
        ("ATTACKING_KEYWORDS", "_ATTACKING_KEYWORDS"),
        ("NON_SCORED_TAGS", "_NON_SCORED_TAGS"),
    ]
    for gd_name, py_name in set_pairs:
        gd_val = _extract_gd_const(gd_text, gd_name)
        py_val = py[py_name]
        if set(gd_val) != set(py_val):
            raise AssertionError(f"{gd_name} mismatch: gd_only={set(gd_val)-set(py_val)} py_only={set(py_val)-set(gd_val)}")

    gd_owned = _extract_gd_const(gd_text, "CHAR_OWNED_OBJS")
    assert set(gd_owned.keys()) == set(py["_CHAR_OWNED_OBJS"].keys()), "CHAR_OWNED_OBJS keys mismatch"
    for k, v in py["_CHAR_OWNED_OBJS"].items():
        if set(gd_owned[k]) != set(v):
            raise AssertionError(f"CHAR_OWNED_OBJS[{k!r}] mismatch")

    print(
        f"POLICY PARITY CHECK: PASS ({len(gd_tags)} TAGS, "
        f"{len(gd_sit)} bands, 0 missing keys, 0 mismatches)"
    )


def build_and_verify_zip() -> None:
    actual = sorted(p.relative_to(MOD_DIR).as_posix() for p in MOD_DIR.rglob("*") if p.is_file())
    if actual != sorted(EXPECTED_FILES):
        raise AssertionError(f"File set mismatch:\n  actual={actual}\n  expected={sorted(EXPECTED_FILES)}")

    with zipfile.ZipFile(ZIP_PATH, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for rel in sorted(EXPECTED_FILES):
            src = MOD_DIR / rel
            arcname = f"YomiGeminekoAI/{rel}"
            zf.write(src, arcname=arcname)

    with zipfile.ZipFile(ZIP_PATH, "r") as zf:
        bad_entry = zf.testzip()
        if bad_entry is not None:
            raise AssertionError(f"ZIP CRC error in {bad_entry}")
        names = zf.namelist()
        if len(names) != 14:
            raise AssertionError(f"Expected 14 ZIP entries, got {len(names)}")
        if any("\\" in n for n in names):
            raise AssertionError("ZIP contains Windows backslash paths")

    size = ZIP_PATH.stat().st_size
    print(f"ZIP BUILD & CRC CHECK: PASS ({ZIP_PATH.name}, {len(names)} entries, {size} bytes, testzip() == None)")


def main() -> int:
    validate_json()
    validate_gdscript()
    validate_policy_parity()
    build_and_verify_zip()
    return 0


if __name__ == "__main__":
    sys.exit(main())

extends Reference

const KIT_USER_DIR = "user://agent_bridge_kit"
const KIT_STATE_FILE = "user://agent_bridge_kit/.kit_state.json"


func ensure_exported(mod_base_dir: String, config: Dictionary, force: bool = false) -> Dictionary:
	var manifest_path = mod_base_dir + "/kit/manifest.json"
	var manifest = _read_json_dict(manifest_path)
	if manifest.empty():
		return _err("Bundled kit manifest not found in mod package.")

	var raw_files = manifest.get("files", [])
	if not (raw_files is Array) or raw_files.empty():
		return _err("Bundled kit manifest has no files list.")

	var files = []
	for item in raw_files:
		var rel = str(item).replace("\\", "/")
		if rel == "" or rel.begins_with("/") or rel.begins_with("\\") or rel.find("..") != -1 or rel.find(":") != -1:
			return _err("Invalid kit file path in manifest: %s" % rel)
		files.append(rel)

	var content_hash = str(manifest.get("content_hash", ""))
	var kit_version = str(manifest.get("kit_version", ""))
	var dir_tool = Directory.new()
	var mk_root_err = dir_tool.make_dir_recursive(KIT_USER_DIR)
	if mk_root_err != OK and not dir_tool.dir_exists(KIT_USER_DIR):
		return _err("Failed to create kit directory: %s" % str(mk_root_err))

	var need_extract = force
	if not need_extract:
		var state = _read_json_dict(KIT_STATE_FILE)
		var f_check = File.new()
		if state.empty() or str(state.get("content_hash", "")) != content_hash:
			need_extract = true
		elif not f_check.file_exists(KIT_USER_DIR + "/python/mcp_server.py"):
			need_extract = true

	var written = 0
	if need_extract:
		for rel in files:
			var src_path = mod_base_dir + "/kit/" + rel
			var dst_path = KIT_USER_DIR + "/" + rel
			var dst_dir = dst_path.get_base_dir()
			if dst_dir != "" and not dir_tool.dir_exists(dst_dir):
				var mk_err = dir_tool.make_dir_recursive(dst_dir)
				if mk_err != OK and not dir_tool.dir_exists(dst_dir):
					return _err("Failed to create directory: %s" % dst_dir)

			var src = File.new()
			if src.open(src_path, File.READ) != OK:
				return _err("Missing bundled kit file: %s" % rel)
			var buf = src.get_buffer(src.get_len())
			src.close()

			var dst = File.new()
			if dst.open(dst_path, File.WRITE) != OK:
				return _err("Failed to write kit file: %s" % rel)
			dst.store_buffer(buf)
			dst.close()
			written += 1

		var state_payload = {
			"kit_version": kit_version,
			"content_hash": content_hash,
		}
		if not _write_text_file(KIT_STATE_FILE, JSON.print(state_payload, "  ")):
			return _err("Failed to write kit state file.")

	var abs_kit_dir = ProjectSettings.globalize_path(KIT_USER_DIR).replace("\\", "/")
	if abs_kit_dir.ends_with("/"):
		abs_kit_dir = abs_kit_dir.substr(0, abs_kit_dir.length() - 1)

	var port = int(config.get("port", 18765))
	var side = _map_mode_to_side(str(config.get("ai_mode", "p2")))
	var mcp_script = abs_kit_dir + "/python/mcp_server.py"
	var mcp_json = build_mcp_config_json(abs_kit_dir, config)
	var codex_toml = build_codex_config_toml(abs_kit_dir, config)

	if not _write_text_file(KIT_USER_DIR + "/mcp_config.json", mcp_json):
		return _err("Failed to write mcp_config.json.")

	if not _write_text_file(KIT_USER_DIR + "/codex_config.toml", codex_toml):
		return _err("Failed to write codex_config.toml.")

	var prompt_text = _build_quickstart_prompt(abs_kit_dir, mcp_script, port, side)
	if not _write_text_file(KIT_USER_DIR + "/QUICKSTART_AGENT_PROMPT.txt", prompt_text):
		return _err("Failed to write QUICKSTART_AGENT_PROMPT.txt.")

	return {
		"ok": true,
		"kit_dir": abs_kit_dir,
		"mcp_script": mcp_script,
		"mcp_json": mcp_json,
		"codex_toml": codex_toml,
		"port": port,
		"side": side,
		"files_written": written,
		"error": "",
	}


func build_mcp_config_json(abs_kit_dir: String, config: Dictionary) -> String:
	var clean_dir = abs_kit_dir.replace("\\", "/")
	if clean_dir.ends_with("/"):
		clean_dir = clean_dir.substr(0, clean_dir.length() - 1)
	var port = int(config.get("port", 18765))
	var side = _map_mode_to_side(str(config.get("ai_mode", "p2")))
	var py_cmd = "python"
	if OS.get_name() != "Windows":
		py_cmd = "python3"
	var doc = {
		"mcpServers": {
			"yomih-agent-bridge": {
				"command": py_cmd,
				"args": [
					"-X",
					"utf8",
					"-u",
					clean_dir + "/python/mcp_server.py",
					"--port",
					str(port),
					"--side",
					side,
				],
				"env": {
					"PYTHONUTF8": "1",
				},
			},
		},
	}
	return JSON.print(doc, "  ")


func build_codex_config_toml(abs_kit_dir: String, config: Dictionary) -> String:
	var clean_dir = abs_kit_dir.replace("\\", "/")
	if clean_dir.ends_with("/"):
		clean_dir = clean_dir.substr(0, clean_dir.length() - 1)
	var port = int(config.get("port", 18765))
	var side = _map_mode_to_side(str(config.get("ai_mode", "p2")))
	var py_cmd = "python"
	if OS.get_name() != "Windows":
		py_cmd = "python3"
	var lines = []
	lines.append("# Paste this block into ~/.codex/config.toml (Windows: %USERPROFILE%\\.codex\\config.toml)")
	lines.append("# On Windows, if \"python\" hits the Microsoft Store / WindowsApps alias and fails to start,")
	lines.append("# replace command with the full path to python.exe (use forward slashes).")
	lines.append("[mcp_servers.yomih-agent-bridge]")
	lines.append("command = \"%s\"" % py_cmd)
	lines.append("args = [\"-X\", \"utf8\", \"-u\", \"%s/python/mcp_server.py\", \"--port\", \"%s\", \"--side\", \"%s\"]" % [clean_dir, str(port), side])
	lines.append("env = { PYTHONUTF8 = \"1\" }")
	return PoolStringArray(lines).join("\n") + "\n"


func get_shell_open_path(abs_kit_dir: String) -> String:
	if OS.get_name() == "Windows":
		return abs_kit_dir.replace("/", "\\")
	return abs_kit_dir


func _map_mode_to_side(ai_mode: String) -> String:
	var m = ai_mode.strip_edges().to_lower()
	if m == "p1":
		return "p1"
	if m == "ai_vs_ai":
		return "both"
	return "p2"


func _build_quickstart_prompt(abs_kit_dir: String, mcp_script: String, port: int, side: String) -> String:
	var lines = []
	lines.append("YomiGeminekoAgentBridge Quickstart")
	lines.append("==================================")
	lines.append("Kit directory : %s" % abs_kit_dir)
	lines.append("MCP server    : %s" % mcp_script)
	lines.append("WebSocket     : ws://127.0.0.1:%s" % str(port))
	lines.append("Agent side    : %s" % side)
	lines.append("")
	lines.append("Generated MCP configuration files:")
	lines.append("  - mcp_config.json   : JSON format for Antigravity, Claude Desktop, and Cursor")
	lines.append("                        (also copied by [F9] -> Copy MCP).")
	lines.append("  - codex_config.toml : TOML format for OpenAI Codex (~/.codex/config.toml).")
	lines.append("                        On Windows, replace command = \"python\" with the real")
	lines.append("                        python.exe path if WindowsApps alias fails to launch.")
	lines.append("")
	lines.append("Prompt for MCP Assistants (copy and send after enabling the MCP server):")
	lines.append("-------------------------------------------------------------------------")
	lines.append("You are connected to Your Only Move Is HUSTLE via the yomih-agent-bridge MCP server.")
	lines.append("Call get_status first to verify the connection and controlled side (%s)." % side)
	lines.append("Then call wait_for_turn to receive the first turn request.")
	lines.append("On each turn, choose a legal action (matching payload_spec and optional di)")
	lines.append("and call submit_and_wait to submit your move and wait for the next turn.")
	lines.append("If a tool returns validation_error, fix the parameters and retry.")
	lines.append("Stop and report the result when match_ended is returned.")
	lines.append("-------------------------------------------------------------------------")
	lines.append("")
	lines.append("Available MCP tools:")
	lines.append("  - get_status      : Check bridge connection, controlled side, and pending turns.")
	lines.append("  - wait_for_turn   : Wait for the next actionable turn request.")
	lines.append("  - submit_action   : Validate and submit a single action decision.")
	lines.append("  - submit_and_wait : Submit a decision and immediately wait for the next turn.")
	lines.append("")
	lines.append("Notes:")
	lines.append("  - See README.md in this folder for full documentation and Python SDK examples.")
	lines.append("  - Double-click launchers/start_heuristic_bot.bat for a 10-second smoke test (no API key).")
	lines.append("  - Double-click launchers/start_openai_llm_bot.bat to run an OpenAI-compatible LLM bot.")
	lines.append("  - Only one MCP client or launcher can listen on port %s at a time." % str(port))
	lines.append("  - Browser-only chat apps cannot connect directly to localhost 127.0.0.1.")
	return PoolStringArray(lines).join("\n") + "\n"


func _read_json_dict(path: String) -> Dictionary:
	var f = File.new()
	if not f.file_exists(path):
		return {}
	if f.open(path, File.READ) != OK:
		return {}
	var text = f.get_as_text()
	f.close()
	var parsed = JSON.parse(text)
	if parsed.error != OK or not (parsed.result is Dictionary):
		return {}
	return parsed.result


func _write_text_file(path: String, content: String) -> bool:
	var f = File.new()
	if f.open(path, File.WRITE) != OK:
		return false
	f.store_string(content)
	f.close()
	return true


func _err(message: String) -> Dictionary:
	return {
		"ok": false,
		"kit_dir": "",
		"mcp_script": "",
		"mcp_json": "",
		"port": 0,
		"side": "",
		"files_written": 0,
		"error": message,
	}

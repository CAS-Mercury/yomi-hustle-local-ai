extends Reference

const CURRENT_PROTOCOL_VERSION := "v2"


func build_envelope(message_type: String, payload: Dictionary, version: String = CURRENT_PROTOCOL_VERSION) -> Dictionary:
	return {
		"type": message_type,
		"version": str(version),
		"ts": utc_timestamp(),
		"payload": payload.duplicate(true),
	}


func utc_timestamp() -> String:
	var now = OS.get_datetime(true)
	return "%04d-%02d-%02dT%02d:%02d:%02dZ" % [
		int(now["year"]),
		int(now["month"]),
		int(now["day"]),
		int(now["hour"]),
		int(now["minute"]),
		int(now["second"]),
	]

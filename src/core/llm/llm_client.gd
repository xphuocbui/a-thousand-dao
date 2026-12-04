class_name LlmClient
extends RefCounted
## Synchronous client for OpenAI-compatible chat-completion endpoints (DeepSeek,
## Ollama, LM Studio, llama.cpp server). Blocks the calling thread while polling
## [HTTPClient]; single-thread-only. Needs no SceneTree, so it works from the
## debug terminal's blocking REPL.
##
## Usage:
## [codeblock]
## var client := LlmClient.new()
## client.base_url = "https://api.deepseek.com"
## client.api_key = OS.get_environment("DEEPSEEK_API_KEY")
## var r: Dictionary = client.chat([{"role": "user", "content": "hi"}], false)
## if r.ok: print(r.content) else: print(r.error)
## [/codeblock]

## Hard cap on response body size (4 MiB) to bound memory on unbounded streams.
const MAX_RESPONSE_BYTES: int = 4 * 1024 * 1024

## Scheme + host (+ optional port), e.g. "https://api.deepseek.com".
var base_url: String = "https://api.deepseek.com"
## Request path appended to [member base_url].
var path: String = "/chat/completions"
## Model name sent in the request body.
var model: String = "deepseek-chat"
## Bearer token; empty means no Authorization header (local servers).
var api_key: String = ""
## Seconds before a call is abandoned.
var timeout_sec: float = 60.0
## Sampling temperature.
var temperature: float = 1.0
## Upper bound on generated tokens.
var max_tokens: int = 1200
## Per-instance cap on response body bytes (defaults to [constant MAX_RESPONSE_BYTES]).
var max_response_bytes: int = MAX_RESPONSE_BYTES
## Optional factory returning an HTTPClient-compatible transport (for deterministic tests).
var http_factory: Callable = Callable()
## Optional monotonic millisecond clock callable `() -> int` (defaults to [method Time.get_ticks_msec]).
var clock_fn: Callable = Callable()
## Optional sleep callable `(msec: int) -> void` (defaults to [method OS.delay_msec]).
var sleep_fn: Callable = Callable()

## Running statistics, for the terminal's `llm status`.
var calls: int = 0
var failures: int = 0
var total_ms: int = 0


func _now_ms() -> int:
	if clock_fn.is_valid():
		return int(clock_fn.call())
	return Time.get_ticks_msec()


func _sleep_ms(msec: int) -> void:
	if sleep_fn.is_valid():
		sleep_fn.call(msec)
		return
	OS.delay_msec(msec)


func _make_http() -> Variant:
	if http_factory.is_valid():
		return http_factory.call()
	return HTTPClient.new()


## Sends a chat request. [param messages] is an Array of {role, content}.
## With [param json_mode] the request asks for a JSON object response.
## Returns {ok: bool, content: String, error: String, ms: int}.
func chat(messages: Array, json_mode: bool) -> Dictionary:
	calls += 1
	var started: int = _now_ms()
	var result: Dictionary = _do_chat(messages, json_mode)
	result["ms"] = _now_ms() - started
	total_ms += result.ms
	if not result.ok:
		failures += 1
	return result


## Average latency of all calls so far, in milliseconds.
func average_ms() -> int:
	return 0 if calls == 0 else total_ms / calls


func _do_chat(messages: Array, json_mode: bool) -> Dictionary:
	var url: Dictionary = parse_url(base_url)
	if not url.ok:
		return _fail("bad base_url '%s'" % base_url)
	var body := {
		"model": model,
		"messages": messages,
		"temperature": temperature,
		"max_tokens": max_tokens,
		"stream": false,
	}
	if json_mode:
		body["response_format"] = {"type": "json_object"}
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if api_key != "":
		headers.append("Authorization: Bearer " + api_key)

	var http: Variant = _make_http()
	if http == null:
		return _fail("http transport unavailable")
	var tls: TLSOptions = TLSOptions.client() if url.tls else null
	var err: int = http.connect_to_host(url.host, url.port, tls)
	if err != OK:
		return _fail("connect_to_host error %d" % err)
	var deadline: int = _now_ms() + int(timeout_sec * 1000.0)

	while http.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		var perr: int = http.poll()
		if perr != OK:
			http.close()
			return _fail("poll error while connecting (%d)" % perr)
		if _now_ms() > deadline:
			http.close()
			return _fail("timeout while connecting")
		_sleep_ms(10)
	if http.get_status() != HTTPClient.STATUS_CONNECTED:
		var status: int = http.get_status()
		http.close()
		return _fail("could not connect (status %d)" % status)

	var full_path: String = url.path.trim_suffix("/") + path if url.path != "" else path
	err = http.request(HTTPClient.METHOD_POST, full_path, headers, JSON.stringify(body))
	if err != OK:
		http.close()
		return _fail("request error %d" % err)

	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		var perr: int = http.poll()
		if perr != OK:
			http.close()
			return _fail("poll error while requesting (%d)" % perr)
		if _now_ms() > deadline:
			http.close()
			return _fail("timeout while requesting")
		_sleep_ms(10)

	if not http.has_response():
		var st: int = http.get_status()
		http.close()
		return _fail("no response (status %d)" % st)

	var code: int = http.get_response_code()
	var byte_cap: int = maxi(1, max_response_bytes)
	var bytes := PackedByteArray()
	while http.get_status() == HTTPClient.STATUS_BODY:
		if _now_ms() > deadline:
			http.close()
			return _fail("timeout while reading body")
		var perr: int = http.poll()
		if perr != OK:
			http.close()
			return _fail("poll error while reading body (%d)" % perr)
		var chunk: PackedByteArray = http.read_response_body_chunk()
		if chunk.is_empty():
			if _now_ms() > deadline:
				http.close()
				return _fail("timeout while reading body")
			_sleep_ms(5)
		else:
			if bytes.size() + chunk.size() > byte_cap:
				http.close()
				return _fail("response exceeded maximum size (%d bytes)" % byte_cap)
			bytes.append_array(chunk)
	var end_status: int = http.get_status()
	if end_status in [
		HTTPClient.STATUS_CONNECTION_ERROR,
		HTTPClient.STATUS_CANT_CONNECT,
		HTTPClient.STATUS_CANT_RESOLVE,
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR,
	]:
		http.close()
		return _fail("connection error while reading body (status %d)" % end_status)
	if end_status == HTTPClient.STATUS_DISCONNECTED:
		var expected_len: int = http.get_response_body_length()
		if http.is_response_chunked():
			http.close()
			return _fail("disconnected before chunked body completed")
		if (expected_len > 0 and bytes.size() < expected_len) or (expected_len < 0 and bytes.is_empty()):
			http.close()
			return _fail("disconnected before body completed (%d/%d bytes)" % [bytes.size(), expected_len])
	http.close()

	var text: String = bytes.get_string_from_utf8()
	return parse_chat_response(code, text)


## Parses an HTTP status code and UTF-8 JSON body from an OpenAI-compatible chat-completion
## endpoint into `{ok: bool, content: String, error: String}`.
static func parse_chat_response(code: int, text: String) -> Dictionary:
	if code != 200:
		return {"ok": false, "content": "", "error": "HTTP %d: %s" % [code, text.substr(0, 300)]}
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {"ok": false, "content": "", "error": "response is not JSON: %s" % text.substr(0, 200)}
	var data: Dictionary = json.data
	var choices: Variant = data.get("choices")
	if typeof(choices) != TYPE_ARRAY or (choices as Array).is_empty():
		return {"ok": false, "content": "", "error": "response has no choices"}
	var first_choice: Variant = (choices as Array)[0]
	if typeof(first_choice) != TYPE_DICTIONARY:
		return {"ok": false, "content": "", "error": "malformed choice"}
	var message: Variant = (first_choice as Dictionary).get("message", {})
	var content: String = str(message.get("content", "")) if typeof(message) == TYPE_DICTIONARY else ""
	return {"ok": true, "content": content, "error": ""}


func _fail(message: String) -> Dictionary:
	return {"ok": false, "content": "", "error": message}


static func _parse_port(port_str: String) -> int:
	if port_str.is_empty() or port_str.length() > 10:
		return -1
	for i in range(port_str.length()):
		var ch: int = port_str.unicode_at(i)
		if ch < 48 or ch > 57:
			return -1
	var port: int = port_str.to_int()
	if port <= 0 or port > 65535:
		return -1
	return port


## Splits "https://host:port/base" (including bracketed IPv6 literals like
## "http://[::1]:11434/v1") into {ok, tls, host, port, path}.
static func parse_url(url: String) -> Dictionary:
	var lower_head: String = url.left(8).to_lower()
	var tls: bool = lower_head == "https://"
	if not tls and url.left(7).to_lower() != "http://":
		return {"ok": false}
	var rest: String = url.substr(8 if tls else 7)
	var slash: int = rest.find("/")
	var hostport: String = rest if slash == -1 else rest.substr(0, slash)
	var base_path: String = "" if slash == -1 else rest.substr(slash)
	var host: String = hostport
	var has_port: bool = false
	var port_str: String = ""
	if hostport.begins_with("["):
		var close_bracket: int = hostport.find("]")
		if close_bracket == -1:
			return {"ok": false}
		host = hostport.substr(1, close_bracket - 1)
		var after: String = hostport.substr(close_bracket + 1)
		if after != "":
			if not after.begins_with(":"):
				return {"ok": false}
			has_port = true
			port_str = after.substr(1)
	else:
		if hostport.find("[") != -1 or hostport.find("]") != -1:
			return {"ok": false}
		var colon: int = hostport.find(":")
		if colon != -1:
			if hostport.find(":", colon + 1) != -1:
				return {"ok": false}
			host = hostport.substr(0, colon)
			has_port = true
			port_str = hostport.substr(colon + 1)
	var port: int = _parse_port(port_str) if has_port else (443 if tls else 80)
	if host == "" or port == -1:
		return {"ok": false}
	return {"ok": true, "tls": tls, "host": host, "port": port, "path": base_path}

#!/usr/bin/env python3
"""A compact, multi-row Codex status line rendered from the active thread."""

import datetime as dt
import atexit
import json
import os
import queue
import shutil
import subprocess
import sys
import threading
import time
from decimal import Decimal, InvalidOperation, ROUND_DOWN
from functools import lru_cache


URI = "ui://visual-statusline/footer"
COLORS = {
    "white": "#dedede",
    "warm": "#d5c6a4",
    "muted": "#929292",
    "blue": "#4e9fff",
    "cyan": "#65c2cc",
    "green": "#4caf67",
    "green-dim": "#416f4c",
    "yellow": "#efbd3d",
    "amber": "#ffa657",
    "purple": "#b58cff",
    "red": "#ed5b5b",
}
TOOL = {
    "name": "statusline",
    "title": "Visual status line",
    "description": "Show model, workspace, usage windows, and thread state.",
    "inputSchema": {"type": "object", "properties": {}},
    "_meta": {
        "openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}
    },
}
_app_server = None
_app_server_initialized = False
_app_server_lines = queue.Queue()
_app_server_lock = threading.Lock()
_app_server_request_id = 0
_credits_cache = (0.0, None)


def text(value, color=None, weight=None, preserve_whitespace=False):
    if value is None or value == "":
        return None
    props = {}
    if color:
        props["color"] = color
    if weight:
        props["weight"] = weight
    if preserve_whitespace:
        props["preserveWhitespace"] = True
    return {"type": "text", "props": props, "children": [str(value)]}


def inline(*parts):
    return {"type": "text", "props": {"preserveWhitespace": True}, "children": list(parts)}


def row(children, gap=1):
    children = [child for child in children if child is not None]
    if not children:
        return None
    return {
        "type": "row",
        "props": {"gap": gap, "wrap": "nowrap"},
        "children": children,
    }


def icon_text(name, color):
    return {
        "type": "text",
        "props": {"color": color},
        "children": [{"type": "icon", "props": {"name": name, "inline": True}}],
    }


@lru_cache(maxsize=1)
def model_defaults(path, mtime_ns):
    with open(path, encoding="utf-8") as source:
        models = json.load(source)["models"]
    defaults = {}
    for model in models:
        if not isinstance(model, dict) or not isinstance(model.get("default_reasoning_level"), str):
            continue
        for name in (model.get("slug"), model.get("display_name")):
            if isinstance(name, str):
                defaults[name.casefold()] = model["default_reasoning_level"]
    return defaults


def default_effort(model):
    names = (model.get("slug"), model.get("display_name"))
    if not any(names):
        return None
    home = os.getenv("CODEX_HOME") or os.path.expanduser("~/.codex")
    path = os.path.join(home, "models_cache.json")
    try:
        defaults = model_defaults(path, os.stat(path).st_mtime_ns)
    except (OSError, ValueError, KeyError, TypeError):
        return None
    for name in names:
        if isinstance(name, str) and name.casefold() in defaults:
            return defaults[name.casefold()]


def effort_color(level):
    return {
        "low": COLORS["cyan"],
        "medium": COLORS["yellow"],
        "high": COLORS["purple"],
        "xhigh": COLORS["purple"],
        "max": COLORS["purple"],
        "ultra": COLORS["purple"],
    }.get(str(level).lower(), COLORS["muted"])


def effort_indicator(level, color):
    normalized = str(level).lower()
    if normalized == "low":
        return text("◔", color)
    if normalized == "medium":
        return text("◑", color)
    if normalized in ("high", "xhigh", "max", "ultra"):
        return icon_text("circle", color)
    return icon_text("circle-dashed", color)


def column(rows):
    return {
        "type": "col",
        "props": {"gap": 0},
        "children": [
            {"type": "text", "props": {"maxLines": 1}, "children": [content]}
            for items in rows
            if (content := row(items))
        ],
    }


def git_branch(cwd):
    if not cwd:
        return None
    # shortcut: omit branch when git status exceeds 0.5s; raise the timeout for slow repositories.
    try:
        result = subprocess.run(
            ["git", "-C", cwd, "status", "--short", "--branch"],
            capture_output=True,
            check=False,
            text=True,
            timeout=0.5,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    lines = result.stdout.splitlines()
    if result.returncode or not lines or not lines[0].startswith("## "):
        return None
    branch = lines[0][3:].split("...", 1)[0].strip()
    dirty = any(line and not line.startswith("## ") for line in lines[1:])
    return f"{branch}{'*' if dirty else ''}"


def usage_bar(percent):
    value = max(0, min(100, float(percent)))
    filled = int(value // 10)
    color = COLORS["green"] if value < 70 else COLORS["yellow"] if value < 90 else COLORS["red"]
    return row(
        [icon_text("circle", color) for _ in range(filled)]
        + [icon_text("empty-circle", COLORS["green-dim"]) for _ in range(10 - filled)],
        gap=0,
    )


def reset_time(timestamp, weekly=False):
    if timestamp is None:
        return None
    moment = dt.datetime.fromtimestamp(float(timestamp)).astimezone()
    clock = moment.strftime("%I:%M%p").lstrip("0").lower()
    return f"{moment.strftime('%b').lower()} {moment.day}, {clock}" if weekly else clock


def account_windows(account):
    windows = {}
    priorities = {}
    for snapshot in account.get("rate_limits", []) or []:
        preferred = snapshot.get("limit_id") == "codex"
        is_extra = "extra" in f"{snapshot.get('limit_id', '')} {snapshot.get('limit_name') or ''}".lower()
        for slot, fallback in (("primary_limit", "current"), ("secondary_limit", "weekly")):
            window = snapshot.get(slot)
            if not window:
                continue
            minutes = window.get("window_minutes")
            if is_extra:
                key = "extra"
            elif minutes is None:
                key = fallback
            elif 240 <= minutes <= 360:
                key = "current"
            elif 10_000 <= minutes <= 11_000:
                key = "weekly"
            else:
                continue
            priority = 0 if preferred else 1
            if key not in windows or priority < priorities[key]:
                windows[key] = window
                priorities[key] = priority
    return windows


def quota_parts(label, window, weekly=False, credit=None):
    if not window:
        return [credit] if credit else []
    percent = max(0.0, float(window.get("used_percent", 0)))
    percentage = f"{round(percent)}%"
    color = COLORS["green"] if percent < 70 else COLORS["yellow"] if percent < 90 else COLORS["red"]
    children = [text(label.ljust(7), COLORS["white"], preserve_whitespace=True), usage_bar(percent)]
    children.append(text(percentage.rjust(4, "\u00a0"), color))
    reset = reset_time(window.get("resets_at"), weekly)
    if credit:
        tail = [text("⟳", COLORS["muted"]), text(reset, COLORS["white"])] if reset else []
        tail.extend([text("│", COLORS["muted"]), credit])
        children.append(row(tail))
    elif reset:
        children.append(inline(text("⟳ ", COLORS["muted"]), text(reset, COLORS["white"])))
    return children


def extra_parts(headline, window):
    detail = headline or ""
    if detail.lower().startswith("extra "):
        detail = detail[6:]
    children = [text("extra  ", COLORS["white"], preserve_whitespace=True)]
    if window:
        children.append(usage_bar(window.get("used_percent", 0)))
    children.append(text(detail, COLORS["white"]))
    if window and (reset := reset_time(window.get("resets_at"), weekly=True)):
        children.append(inline(text("⟳ ", COLORS["muted"]), text(reset, COLORS["white"])))
    return children


def spend_text(limit):
    try:
        used = Decimal(limit["used"])
        maximum = Decimal(limit["limit"])
    except (KeyError, TypeError, ValueError, InvalidOperation):
        return None
    if limit.get("unit") == "usd":
        return f"${used:,.2f}/${maximum:,.2f}"
    return f"{used}/{maximum} {limit.get('unit', '')}".rstrip()


def _app_server_readline(process, lines):
    for line in process.stdout:
        try:
            lines.put(json.loads(line))
        except json.JSONDecodeError:
            continue
    lines.put(None)


def _stop_app_server():
    global _app_server, _app_server_initialized
    process, _app_server = _app_server, None
    _app_server_initialized = False
    if process and process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=0.2)
        except subprocess.TimeoutExpired:
            process.kill()


def _app_server_rpc(method, params, timeout):
    global _app_server, _app_server_lines, _app_server_request_id
    executable = shutil.which("codex")
    if not executable:
        return None
    if _app_server is None or _app_server.poll() is not None:
        _stop_app_server()
        command = [executable]
        for server in ("playwright", "visual_statusline"):
            command.extend(["--config", f"mcp_servers.{server}.enabled=false"])
        # Codex ignores this override if the plugin key is quoted.
        command.extend(["--config", "plugins.context7@context7-marketplace.enabled=false"])
        command.extend(["app-server", "--listen", "stdio://"])
        try:
            _app_server = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
        except OSError:
            return None
        _app_server_lines = queue.Queue()
        threading.Thread(target=_app_server_readline, args=(_app_server, _app_server_lines), daemon=True).start()

    _app_server_request_id += 1
    request_id = _app_server_request_id
    try:
        _app_server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": request_id, "method": method, "params": params}) + "\n")
        _app_server.stdin.flush()
        deadline = time.monotonic() + timeout
        while True:
            message = _app_server_lines.get(timeout=max(0.01, deadline - time.monotonic()))
            if message is None:
                return None
            if message.get("id") == request_id:
                return message.get("result")
    except (BrokenPipeError, OSError, queue.Empty):
        return None


def codex_credit_state():
    global _credits_cache, _app_server_initialized
    now = time.monotonic()
    if now < _credits_cache[0]:
        return _credits_cache[1]
    result = None
    with _app_server_lock:
        now = time.monotonic()
        if now < _credits_cache[0]:
            return _credits_cache[1]
        deadline = time.monotonic() + 2.5
        try:
            if not _app_server_initialized:
                if _app_server_rpc("initialize", {"clientInfo": {"name": "visual-statusline", "title": "Visual Statusline", "version": "1.0"}, "capabilities": {"experimentalApi": True}}, max(0.01, deadline - time.monotonic())) is None:
                    raise RuntimeError("App Server initialize failed")
                _app_server.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "initialized", "params": {}}) + "\n")
                _app_server.stdin.flush()
                _app_server_initialized = True
            response = _app_server_rpc("account/rateLimits/read", None, max(0.01, deadline - time.monotonic()))
            rate_limits = response.get("rateLimits") if response else None
            result = {key: rate_limits.get(key) for key in ("credits", "individualLimit")} if rate_limits else None
        except (AttributeError, BrokenPipeError, OSError, RuntimeError):
            result = None
        if result is None:
            _stop_app_server()
        _credits_cache = (time.monotonic() + 60, result)
    return _credits_cache[1]


def credits_text(snapshot, windows):
    if not snapshot:
        return None
    credits = snapshot.get("credits") or {}
    color = "muted"
    if credits.get("unlimited"):
        value = "Unlimited"
    elif credits.get("hasCredits") and credits.get("balance") is not None:
        try:
            balance = Decimal(str(credits["balance"])).quantize(Decimal("1"), rounding=ROUND_DOWN)
            if not balance.is_finite():
                return None
            value = f"{balance:,}"
        except (InvalidOperation, TypeError, ValueError):
            return None
        # A full quota signals possible credit use, not a confirmed charge.
        if any(float(windows[key].get("used_percent", 0)) >= 100
               for key in ("current", "weekly") if key in windows):
            color = "blue" if balance >= 500 * 0.20 else "red"
    else:
        return None
    return text(f"extra\u00a0{value}\u00a0pt", COLORS[color])


def render(state):
    thread = state.get("thread") or {}
    model = thread.get("model") or {}
    usage = thread.get("usage") or {}
    workspace = thread.get("workspace") or {}
    config = state.get("config") or {}
    account = state.get("account") or {}

    cwd = workspace.get("cwd", "")
    project = os.path.basename(cwd.rstrip("/")) or cwd
    branch = git_branch(cwd)

    context = usage.get("context") or {}
    used_tokens = context.get("used_tokens")
    context_window_size = context.get("context_window_size")
    context_percent = context.get("used_percentage")
    compact_percent = None
    if used_tokens is not None and context_window_size:
        used_tokens = int(used_tokens)
        context_window_size = int(context_window_size)
        if context_window_size > 0:
            context_percent = used_tokens * 100 // context_window_size
            compact_threshold = 250_000 if context_window_size >= 1_000_000 else 160_000
            compact_percent = used_tokens * 100 // compact_threshold

    compact_color = COLORS["red"]
    if compact_percent is not None:
        compact_color = (
            COLORS["green"] if compact_percent < 50
            else COLORS["warm"] if compact_percent < 70
            else COLORS["yellow"] if compact_percent < 90
            else COLORS["red"]
        )

    model_name = model.get("display_name") or "Codex"
    # Reserve the full model name inside the status line's flex row.
    model_name = model_name.replace("-", "\u2011").replace(" ", "\u00a0")
    identity = [text(model_name, COLORS["blue"])]
    separator = text("│", COLORS["muted"])
    if context_percent is not None:
        # Text presentation avoids Ghostty's two-cell emoji redraw artifacts.
        context_parts = [text(f"{round(context_percent)}%", COLORS["muted"])]
        if compact_percent is not None:
            context_parts.extend([text("→", COLORS["muted"]), text(f"{compact_percent}%", compact_color)])
        identity.extend([separator, text("✍︎", COLORS["amber"]), inline(*context_parts)])
    if project:
        identity.extend([separator, text(project, COLORS["cyan"])])
    if branch:
        if branch.endswith("*"):
            identity.append(inline(text(f"({branch[:-1]}", COLORS["green"]),
                                   text("*", COLORS["red"]), text(")", COLORS["green"])))
        else:
            identity.append(text(f"({branch})", COLORS["green"]))
    if effort := model.get("reasoning_level") or default_effort(model):
        color = effort_color(effort)
        identity.extend([separator, effort_indicator(effort, color), text(effort, color)])
    cost = (usage.get("cost") or {}).get("total_cost_usd")
    if cost is not None:
        identity.extend([{"type": "spacer"}, text(f"${cost:.2f}", COLORS["warm"])])

    credit_state = codex_credit_state()
    if spend := spend_text((credit_state or {}).get("individualLimit") or {}):
        identity.extend([text("│", COLORS["muted"]), text("spend", COLORS["muted"]), text(spend, COLORS["warm"])])

    windows = account_windows(account)
    permission = (thread.get("permissions") or {}).get("display_name")
    profile = config.get("profile")
    approval = thread.get("approval") or {}
    policy = approval.get("policy")
    reviewer = approval.get("reviewer")
    agent_state = (thread.get("agent") or {}).get("state")
    if agent_state:
        glyph, color = {
            "starting": ("◌", "muted"),
            "ready": ("●", "muted"),
            "thinking": ("◐", "white"),
            "working": ("▶", "white"),
            "waiting": ("Ⅱ", "muted"),
        }.get(agent_state, ("?", "muted"))
        identity.insert(0, text(glyph, COLORS[color]))

    credit_label = credits_text(credit_state, windows)
    current = quota_parts("current", windows.get("current"), credit=credit_label)
    weekly = quota_parts("weekly", windows.get("weekly"), weekly=True)
    headline = (account.get("workspace") or {}).get("headline")
    if headline or "extra" in windows:
        if current:
            current.append(separator)
        current.extend(extra_parts(headline, windows.get("extra")))

    footer = []
    if permission:
        permission_label = f"▸▸ {permission}".replace(" ", "\u00a0").replace("-", "\u2011")
        footer.append(row([
            text(permission_label, COLORS["yellow"]),
            text("(/\u2060permissions)", COLORS["muted"]),
        ]))
    if profile:
        if footer:
            footer.append(text("·", COLORS["muted"]))
        footer.append(text(f"profile {profile}", COLORS["muted"]))
    if footer:
        identity.extend([separator, *footer])
    review = [
        text("approval on request" if policy == "on-request" else f"approval {policy}", COLORS["muted"]) if policy else None,
        text("·", COLORS["muted"]) if policy and reviewer else None,
        text("auto review" if reviewer in ("auto_review", "auto-review") else f"reviewer {reviewer}", COLORS["muted"]) if reviewer else None,
    ]
    if policy or reviewer:
        identity.extend([separator, *review])
    return column([identity, current, weekly])


def respond(method, params):
    if method == "initialize":
        return {
            "protocolVersion": "2025-06-18",
            "capabilities": {"tools": {}, "resources": {}},
            "serverInfo": {"name": "visual-statusline", "version": "1.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [TOOL]}
    if method == "tools/call":
        if params.get("name") != TOOL["name"]:
            raise ValueError("Unknown tool name")
        return {"content": [{"type": "text", "text": f"The statusline resource is {URI}."}]}
    if method == "resources/list":
        return {"resources": [{"name": "footer", "uri": URI, "mimeType": "application/json"}]}
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read":
        if params.get("uri") != URI:
            raise ValueError("Unknown resource URI")
        state = params.get("_meta", {}).get("com.openai/codex-statusline-state", {})
        return {
            "contents": [
                {
                    "uri": URI,
                    "mimeType": "application/json",
                    "text": json.dumps(render(state), ensure_ascii=False),
                }
            ]
        }
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(request.get("method"), str):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params", {}))
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (TypeError, ValueError, AttributeError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    atexit.register(_stop_app_server)
    main()

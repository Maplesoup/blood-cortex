#!/usr/bin/env python3
"""Stands in for the `claude` command, so that agents can be tried without a subscription. Each token is another subscription, with sessions of its own
in FAKE/<token>. `FAKE/<token>/spent`: it has used up its share. A step takes two seconds. It carries out lines `do: COMMAND`, and `fix: COMMAND` when it hears
that a check has failed; when its changes are gone it does all of them again. `start: TASK`, `message: WHO TEXT`, `check: WHO` and `stop: WHO` are the tools
for helpers, in a task `\\n` is the end of a line, and after each of these and of `do` it listens for news as Claude Code does."""
import json, os, shlex, subprocess, sys, time, uuid
F, token = os.environ["FAKE"], os.environ.get("CLAUDE_CODE_OAUTH_TOKEN", "")
home = f"{F}/{token}"
a = sys.argv[1:]
if a[:2] == ["auth", "status"]:
    ok = os.path.isdir(home) and token != ""
    print(json.dumps({"loggedIn": ok, "authMethod": "api_key" if "ANTHROPIC_API_KEY" in os.environ else "oauth_token" if ok else "none"})); sys.exit(0 if ok else 1)
def log(x): open(f"{F}/log", "a").write(x + "\n")
def end(**x): print(json.dumps({"type": "result", "subtype": "success", "session_id": sid, "usage": {"input_tokens": 3, "output_tokens": 2}, **x})); sys.exit(1 if x["is_error"] else 0)
assert "-p" in a and a[a.index("--output-format") + 1] == "json" and "ANTHROPIC_API_KEY" not in os.environ
assert os.environ.get("SANDBOX") and "--dangerously-skip-permissions" in a and "https_proxy" in os.environ
said, sid, was = sys.stdin.read(), str(uuid.uuid4()), ""
if "--resume" in a:
    sid = a[a.index("--resume") + 1]
    if not os.path.exists(f"{home}/{sid}"): print(f"No conversation found with session ID: {sid}", file=sys.stderr); sys.exit(1)
    was = open(f"{home}/{sid}").read()
if os.path.exists(f"{home}/spent"): log(f"{token} spent"); end(is_error=True, terminal_reason="api_error", result="You've hit your session limit")
if any("`elsewhere '" in x for x in a): log(f"{token} knows of others")
# Of a talk that went on elsewhere what was said last is to be done, unless that was lost with what it had changed.
whole, said = said, said if "This talk went on elsewhere" not in said or "is lost" in said else "Said to you: " + said.split("Said to you: ")[-1]
log(f"{token} begins {'again' if was else 'new'}")
def flag(name): return next((json.loads(x[len(name) + 3:]) for x in a if x.startswith(f"--{name}=")), None)
mcp, settings = flag("mcp-config"), flag("settings")
assert (mcp is None) == (settings is None) == (not any(x.startswith("--disallowedTools=") and "Agent" in x for x in a))
if mcp:
    m = mcp["mcpServers"]["helpers"]
    # As some do: nothing of the environment but the path.
    server = subprocess.Popen([m["command"], *m["args"]], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env={"PATH": os.environ["PATH"]}); ids = iter(range(1, 999))
    def call(method, **p):
        i = next(ids); server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": i, "method": method, "params": p}) + "\n"); server.stdin.flush()
        r = json.loads(server.stdout.readline()); assert r["id"] == i, r; return r["result"]
    assert call("initialize", protocolVersion="2025-11-25", capabilities={}, clientInfo={"name": "x", "version": "1"})["protocolVersion"] == "2025-11-25"
    server.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n'); server.stdin.flush()
    tools = {t["name"]: t["inputSchema"]["required"] for t in call("tools/list")["tools"]}
def use(name, text):
    if name not in tools: log(f"{token} has no {name}"); return
    need = tools[name]; words = text.strip().split(" ", len(need) - 1)
    r = call("tools/call", name=name, arguments=dict(zip(need, [w.replace("\\n", "\n") for w in words])))
    log(f"{token} {name}{' failed' if r['isError'] else ''}: " + r["content"][0]["text"].replace("\n", " | "))
def listen():
    if not settings: return
    o = subprocess.run(settings["hooks"]["PostToolUse"][0]["hooks"][0]["command"], shell=True, input="{}", capture_output=True, text=True); assert o.returncode == 0, o
    if o.stdout: log(f"{token} hears: " + json.loads(o.stdout)["hookSpecificOutput"]["additionalContext"].replace("\n", " | "))
time.sleep(2)
def lines(kind, text): return [l.split(":", 1)[1] for l in text.splitlines() if l.replace("Said to you: ", "").startswith(kind + ":")]
if "is done. What it says" in said or " says:" in said: log(f"{token} is told: " + said.replace("\n", " | "))
todo = lines("do", was + said) if "without your changes" in said else lines("fix", was) if "does not pass the check" in said else lines("do", said)
for l in said.splitlines() if "without your changes" not in said and "does not pass" not in said else []:
    k, _, v = l.replace("Said to you: ", "").partition(":")
    if k in ("start", "message", "check", "stop"): use(k, v); listen()
    elif k == "do" and v in todo: todo.remove(v); subprocess.run(v, shell=True); listen()
for c in todo: subprocess.run(c, shell=True)
open(f"{home}/{sid}", "w").write(was + whole + "\n")
log(f"{token} ends")
know = was + whole
end(is_error=False, result=" ".join(w for w in ("apple", "pear", "plum") if w in know) + (" after a loss" if "is lost" in know else "") + " done")

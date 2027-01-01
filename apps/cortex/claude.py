#!/usr/bin/env python3
"""Stands in for the `claude` command, so that agents can be tried without a subscription. Each token is another subscription, with sessions of its own
in FAKE/<token>. `FAKE/<token>/spent`: it has used up its share. A step takes two seconds. It carries out lines `do: COMMAND`, and `fix: COMMAND` when it hears
that a check has failed; when its changes are gone it does all of them again."""
import json, os, subprocess, sys, time, uuid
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
log(f"{token} begins {'again' if was else 'new'}")
time.sleep(2)
def lines(kind, text): return [l.split(":", 1)[1] for l in text.splitlines() if l.replace("Said to you: ", "").startswith(kind + ":")]
todo = lines("do", was + said) if "without your changes" in said else lines("fix", was) if "does not pass the check" in said else lines("do", said)
for c in todo: subprocess.run(c, shell=True)
open(f"{home}/{sid}", "w").write(was + said + "\n")
log(f"{token} ends")
know = was + said
end(is_error=False, result=" ".join(w for w in ("apple", "pear", "plum") if w in know) + (" after a loss" if "is lost" in know else "") + " done")

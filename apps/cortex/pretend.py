#!/usr/bin/env python3
"""Stands in for Anthropic's Messages API, so that agents can be tried without a key: `pretend.py PORT LOG`. Agent work follows a plan, by how
often the model has spoken. It is strict where the real one is, and every fifth answer is that it is overloaded."""
import json, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT, LOG = int(sys.argv[1]), sys.argv[2]
lock, count = threading.Lock(), [0]

def wrong(body):
    m = body["messages"]
    if not m or m[0]["role"] != "user": return "the first message must be the user's"
    for i, x in enumerate(m):
        if x["role"] != ("user" if i % 2 == 0 else "assistant"): return "roles must take turns"
        used = {b["id"] for b in m[i - 1]["content"] if b["type"] == "tool_use"} if i else set()
        given = [b["tool_use_id"] for b in x["content"] if b["type"] == "tool_result"]
        if x["role"] == "user" and (set(given) != used or len(given) != len(used)): return "every tool_use needs its tool_result in the next message"
        if any(b["type"] == "text" and not b["text"].strip() for b in x["content"]): return "text must not be empty"
    return None

def plan(body):
    said = sum(1 for m in body["messages"] if m["role"] == "assistant")
    first = body["messages"][0]["content"][0]["text"]
    if first.startswith("helper:"):
        return [("text", "the helper is done")] if said else [("shell", {"command": "echo helped >> helped.txt"})]
    steps = [
        [("text", "First the tests."), ("spread", {"command": "sleep 1; echo {item} >> ran.txt; [ {item} != t7 ]", "items": [f"t{i}" for i in range(36)], "repeat": True}), ("write", {"path": "notes/a.txt", "content": "one\ntwo\n"})],
        [("spread", {"command": "echo {item} >> published.txt; sleep 1", "items": [f"p{i}" for i in range(24)], "repeat": False}), ("edit", {"path": "notes/a.txt", "oldString": "two", "newString": "2"})],
        [("helper", {"task": "helper: one"}), ("helper", {"task": "helper: two"}), ("read", {"path": "notes/a.txt"})],
    ]
    return steps[said] if said < len(steps) else [("text", "all is done")]

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def answer(self, status, out, headers=()):
        b = json.dumps(out).encode()
        self.send_response(status)
        for k, v in headers: self.send_header(k, v)
        self.send_header("content-type", "application/json"); self.send_header("content-length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["content-length"])))
        with lock:
            count[0] += 1; n = count[0]
            with open(LOG, "a") as f: f.write(json.dumps({"n": n, "path": self.path, "body": body}) + "\n")
        if self.path != "/v1/messages" or self.headers.get("x-api-key") != "a-key" or not self.headers.get("anthropic-version"):
            return self.answer(401, {"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}})
        if n % 5 == 2: return self.answer(529, {"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}}, [("retry-after", "1")])
        why = wrong(body)
        if why: return self.answer(400, {"type": "error", "error": {"type": "invalid_request_error", "message": why}})
        time.sleep(1)
        out = [{"type": "text", "text": x[1]} if x[0] == "text" else {"type": "tool_use", "id": f"toolu_{n}_{i}", "name": x[0], "input": x[1]} for i, x in enumerate(plan(body))]
        self.answer(200, {"content": out, "stop_reason": "tool_use" if any(b["type"] == "tool_use" for b in out) else "end_turn", "usage": {"input_tokens": 10, "output_tokens": 5}})

ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()

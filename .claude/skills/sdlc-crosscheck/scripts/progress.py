"""Read the agent CLI's stream-json on stdin for one review pass.
Saves the raw stream (<pass>.jsonl) and the final answer (<pass>.md), and appends a short
progress line to progress.log every 2 minutes and at the end.
Usage: agent ... --output-format stream-json | python3 -I progress.py <pass> <out dir> [repo root]"""
import json, os, sys, time

name, out = sys.argv[1], sys.argv[2]
root = os.path.realpath(sys.argv[3] if len(sys.argv) > 3 else os.getcwd())
start = last_report = time.time()
counts, last_path, answer, result = {}, "", "", None


def log(msg):
    with open(os.path.join(out, "progress.log"), "a") as f:
        f.write(f"{time.strftime('%H:%M')} {name}: {msg}\n")


def summary():
    calls = ", ".join(f"{n} {k}" for k, n in sorted(counts.items(), key=lambda x: -x[1])) or "no tool calls yet"
    mins = int((time.time() - start) // 60)
    return f"{mins} min, {calls}" + (f", last: {last_path}" if last_path else "")


log("started")
with open(os.path.join(out, f"{name}.jsonl"), "w") as raw:
    for line in sys.stdin:
        raw.write(line)
        try:
            e = json.loads(line)
        except ValueError:
            continue
        try:  # the stream's shape may change between CLI versions: never let one event stop the run
            t = e.get("type")
            if t == "tool_call" and e.get("subtype") == "started":
                for key, call in (e.get("tool_call") or {}).items():
                    if not key.endswith("ToolCall") or not isinstance(call, dict):
                        continue
                    kind = key[: -len("ToolCall")]
                    counts[kind] = counts.get(kind, 0) + 1
                    args = call.get("args") or {}
                    p = next((str(args[k]) for k in ("path", "pattern", "globPattern", "command") if args.get(k)), "")
                    if p:
                        last_path = os.path.relpath(os.path.realpath(p), root) if os.path.isabs(p) else p[:80]
            elif t == "assistant":
                text = "".join(c.get("text", "") for c in e.get("message", {}).get("content", []) if c.get("type") == "text")
                if text.strip():
                    answer = text  # the last message is the answer; earlier ones are "I'll read..." notes
            elif t == "result":
                result = e
        except Exception:
            pass
        if time.time() - last_report >= int(os.environ.get("PROGRESS_EVERY", "120")):
            last_report = time.time()
            log(summary())

with open(os.path.join(out, f"{name}.md"), "w") as f:
    f.write(answer)
if result and not result.get("is_error"):
    log(f"done, {summary()}")
else:
    log(f"ended without an answer ({(result or {}).get('subtype', 'no result')}), see {name}.err")

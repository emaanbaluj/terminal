#!/usr/bin/env python3
"""Usage for the AI CLIs on this Mac: Claude Code, Antigravity and OpenCode.

  ai_usage.py          fetch fresh numbers and show everything
  ai_usage.py brief    show the saved numbers (used by the greeting)
  ai_usage.py pick     click an AI or press its number; prints the one chosen
  ai_usage.py refresh  update the saved numbers quietly, if they are old

It only runs each CLI's own usage command. It never reads login tokens, and
does not save account names or emails.
"""
import json, os, re, select, shutil, subprocess, sys, termios, threading, time, tty
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta

CACHE_DIR = os.path.expanduser("~/.cache/lakeside")
CACHE = os.path.join(CACHE_DIR, "ai.json")
LOCK = os.path.join(CACHE_DIR, "ai.lock")
MAX_AGE = 300


def run(*cmd):
    r = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=45, cwd=CACHE_DIR)
    if r.returncode:
        raise RuntimeError("exit %d" % r.returncode)
    return r.stdout


def version(cli):
    m = re.search(r"\d+\.\d+[\w.]*", run(cli, "--version"))
    return m.group(0) if m else ""


def claude_reset(text):
    """'Dec 14 at 4:40am (Europe/London)' -> timestamp, or None if the format changes."""
    text = re.sub(r"\s*\(.*\)", "", text).strip()
    now = datetime.now()
    for fmt in ("%b %d at %I:%M%p", "%b %d at %I%p"):
        try:
            d = datetime.strptime("%d %s" % (now.year, text), "%Y " + fmt)
        except ValueError:
            continue
        if d < now - timedelta(days=60):
            d = d.replace(year=now.year + 1)
        return d.timestamp()
    return None


def claude():
    text = json.loads(run("claude", "-p", "/usage", "--output-format", "json",
                          "--no-session-persistence", "--strict-mcp-config"))["result"]
    limits = []
    for name, used, rest in re.findall(r"^Current ([^:\n]+): (\d+)% used(.*)$", text, re.M):
        m = re.search(r"resets (.+)$", rest)
        name = name.replace(" (all models)", "")
        limits.append({"name": name, "left": 100 - int(used), "reset": claude_reset(m.group(1)) if m else None})
    if not limits:
        raise RuntimeError("no limits reported")
    plan = json.loads(run("claude", "auth", "status")).get("subscriptionType") or ""
    m = re.search(r"^Last 7d · (.+)$", text, re.M)
    return {"plan": plan, "limits": limits, "note": "last 7 days: " + m.group(1).replace(" · ", ", ") if m else ""}


def antigravity():
    data = json.loads(run("agy", "usage", "--json"))["command"]["data"]
    limits = []
    for g in data["groups"]:
        for b in g["buckets"]:
            reset = b.get("reset_time")
            limits.append({
                "name": "%s %s" % (g["name"].replace(" Models", "").lower(), {"weekly": "week"}.get(b.get("window"), b.get("window") or "")),
                "left": round(100 * b.get("remaining_fraction", 0)),
                "reset": datetime.fromisoformat(reset.replace("Z", "+00:00")).timestamp() if reset else None})
    if not limits:
        raise RuntimeError("no limits reported")
    return {"limits": limits}


def opencode():
    d = json.loads(run("opencode", "stats", "--days", "7", "--json"))
    t = d["tokens"]
    n = t["input"] + t["output"] + t["reasoning"] + sum(t["cache"].values())
    size = "%.1fM" % (n / 1e6) if n >= 1e6 else "%dk" % (n / 1e3)
    return {"limits": [], "note": "last 7 days: %d sessions, %d prompts, %s tokens" % (d["sessions"], d["prompts"], size)}


# Closest of Terminal's 256 colours to each brand: Claude #D97757, Google #4285F4
BRAND = {"claude": 173, "agy": 33}
LOW = 196                                     # nearly out of quota


TOOLS = [("claude", "Claude Code", claude), ("agy", "Antigravity", antigravity), ("opencode", "OpenCode", opencode)]


def load():
    try:
        with open(CACHE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def fetch():
    os.makedirs(CACHE_DIR, mode=0o700, exist_ok=True)
    old = load()

    def one(tool):
        cli, title, get = tool
        if not shutil.which(cli):
            return None
        try:
            return cli, dict(get(), title=title, version=version(cli), at=time.time())
        except Exception as e:  # keep the last good numbers, and say they are old
            return cli, dict(old.get(cli, {"title": title, "limits": []}), error=str(e)[:80] or type(e).__name__)

    with ThreadPoolExecutor() as pool:
        new = dict(r for r in pool.map(one, TOOLS) if r)
    tmp = "%s.%d" % (CACHE, os.getpid())
    with open(tmp, "w") as f:
        json.dump(new, f)
    os.replace(tmp, CACHE)
    return new


def refresh():
    os.makedirs(CACHE_DIR, mode=0o700, exist_ok=True)
    for path, age in ((CACHE, MAX_AGE), (LOCK, 120)):
        if os.path.exists(path) and time.time() - os.path.getmtime(path) < age:
            return
    open(LOCK, "w").close()
    try:
        fetch()
    finally:
        os.remove(LOCK)


def c(n, s):
    if n in (4, 7, 8, 15):                        # plain text: the profile's own blue
        return "\033[%sm%s\033[0m" % ("1;39" if n == 15 else "39", s)
    return "\033[38;5;%sm%s\033[0m" % (n, s)


def bar(n, s):
    return "\033[48;5;%sm%s\033[0m" % (n, s)


def when(ts):
    if not ts:
        return ""
    if ts < time.time():
        return "has reset since"
    d = datetime.fromtimestamp(ts)
    day = "" if d.date() == datetime.now().date() else d.strftime("%a %d %b ")
    return "resets " + day + d.strftime("%H:%M")


def show(data, full):
    if not data:
        print("  " + c(8, "AI usage is loading. Type ai to see it now."))
        return
    for cli, _, _ in TOOLS:
        t = data.get(cli)
        if not t:
            continue
        title = t["title"]
        if full:
            print("\n  " + c(BRAND.get(cli, 4), title) + c(8, "  ".join([""] + [x for x in (t.get("plan", "").title(), "v" + t["version"] if t.get("version") else "", "run: " + cli) if x])))
        label = title
        for l in t["limits"]:
            left = l["left"]
            n = max(0, min(10, round(left / 10)))
            print("  " + c(BRAND.get(cli, 4), "%-13s" % ("" if full else label)) + c(8, "%-13s" % l["name"])
                  + bar(LOW if left <= 15 else BRAND.get(cli, 4), " " * n) + bar(0, " " * (10 - n)) + c(7, " %3d%% left  " % left) + c(8, when(l["reset"])))
            label = ""
        if t.get("note") and (full or not t["limits"]):
            print("  " + c(4, "%-13s" % ("" if full else label)) + c(8, t["note"]))
        if t.get("error"):
            print("  " + " " * 13 + c(9, "couldn't update (%s)%s" % (t["error"], ", showing older numbers" if t.get("at") else "")))
    ages = [time.time() - t["at"] for t in data.values() if t.get("at")]
    if not full and ages and max(ages) > 3600:
        print("  " + " " * 13 + c(8, "from %d h ago, updating now" % (max(ages) // 3600)))
    if full:
        print()
    else:
        print("  " + " " * 13 + c(8, "type ") + c(4, "ai") + c(8, " to open one with a click"))


# Icons that ship with the Nerd Font
ICON = {"claude": "\uec82", "agy": "\U000f02ad", "opencode": "\U000f0169"}


def pick():
    """Draw on the terminal itself; print only the chosen command, for the shell to run."""
    fd = os.open("/dev/tty", os.O_RDWR)
    old = termios.tcgetattr(fd)
    state = {"data": load(), "busy": True}
    icons = os.environ.get("TERM_PROGRAM") == "Apple_Terminal"
    tools = [t for t in TOOLS if shutil.which(t[0])]

    def put(s):
        os.write(fd, s.encode())

    def update():
        try:
            state["data"] = fetch()
        except Exception:
            pass
        state["busy"] = False

    def draw():
        rows, out = {}, ["", "  " + c(15, "Click an AI to open it here") + c(8, "   or press its number, q to close"), ""]
        for i, (cli, title, _) in enumerate(tools, 1):
            t = state["data"].get(cli, {"limits": []})
            extra = "  ".join(x for x in (t.get("plan", "").title(), "v" + t["version"] if t.get("version") else "") if x)
            lines = [bar("%d;38;5;16" % BRAND[cli] if cli in BRAND else "4;38;5;15", " %d  %s%s " % (i, ICON[cli] + "  " if icons else "", title)) + "  " + c(8, extra)]
            for l in t["limits"]:
                n = max(0, min(10, round(l["left"] / 10)))
                lines.append(c(BRAND.get(cli, 4), "%-13s" % l["name"]) + bar(LOW if l["left"] <= 15 else BRAND.get(cli, 4), " " * n) + bar(0, " " * (10 - n))
                             + c(7, " %3d%% left  " % l["left"]) + c(8, when(l["reset"])))
            if t.get("note"):
                lines.append(c(8, t["note"]))
            if t.get("error"):
                lines.append(c(9, "couldn't update (%s)" % t["error"]))
            for line in lines:
                out.append("  " + line)
                rows[len(out)] = cli
            out.append("")
        out.append("  " + c(8, "updating..." if state["busy"] else "up to date"))
        put("\033[H" + "".join(l + "\033[K\r\n" for l in out) + "\033[J")
        return rows

    choice = None
    threading.Thread(target=update, daemon=True).start()
    try:
        tty.setraw(fd)
        put("\033[?1049h\033[?25l\033[?1000h\033[?1006h")
        rows, busy, size = draw(), True, os.get_terminal_size(fd)
        while choice is None:
            if state["busy"] != busy or os.get_terminal_size(fd) != size:
                busy, size = state["busy"], os.get_terminal_size(fd)
                rows = draw()
            if not select.select([fd], [], [], 0.2)[0]:
                continue
            key = os.read(fd, 64)
            m = re.match(rb"\x1b\[<0;\d+;(\d+)M", key)        # left click, newer style
            if m:
                choice = rows.get(int(m.group(1)))
            elif key.startswith(b"\x1b[M") and len(key) >= 6:   # left click, older style
                choice = rows.get(key[5] - 32) if key[3] == 32 else None
            elif key in (b"q", b"\x1b", b"\x03", b"\x04", b""):
                break
            elif key.isdigit() and 1 <= int(key) <= len(tools):
                choice = tools[int(key) - 1][0]
    finally:
        put("\033[?1006l\033[?1000l\033[?25h\033[?1049l")
        termios.tcsetattr(fd, termios.TCSAFLUSH, old)
    if choice:
        print(choice, flush=True)
    os._exit(0)                                              # don't wait for an update in progress


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode == "refresh":
        refresh()
    elif mode == "pick":
        pick()
    elif mode == "brief":
        show(load(), False)
    else:
        show(fetch(), True)

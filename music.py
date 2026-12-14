#!/usr/bin/env python3
"""What you're listening to on Spotify, with the cover drawn as coloured blocks.

  music.py          current (or last) song, its cover, and recently played songs
  music.py brief    smaller version for the greeting, using the saved list
  music.py refresh  update the saved list quietly
  music.py setup    connect your Spotify account (needed for recently played)
  music.py logout   forget the Spotify sign-in on this Mac

The current song comes from the Spotify app on this Mac. Recently played comes
from the Spotify Web API with read-only access. No client secret is needed.
"""
import base64, hashlib, http.server, json, os, re, secrets, subprocess, sys, time, unicodedata, webbrowser
import urllib.error, urllib.parse, urllib.request

CACHE = os.path.expanduser("~/.cache/lakeside")
AUTH = os.path.expanduser("~/.local/state/lakeside/spotify.json")
RECENT = os.path.join(CACHE, "recent.json")
REDIRECT = "http://127.0.0.1:8888/callback"
SCOPES = "user-read-recently-played user-read-currently-playing"


def clean(s):
    return "".join(ch for ch in str(s) if unicodedata.category(ch)[0] != "C")


def fit(s, width):
    out, n = "", 0
    for ch in clean(s):
        w = 2 if unicodedata.east_asian_width(ch) in "WF" else 0 if unicodedata.combining(ch) else 1
        if n + w > width - 1:
            return out + "…"
        out, n = out + ch, n + w
    return out


def c(n, s):
    if n in (4, 7, 8, 15):                        # plain text: the profile's own blue
        return "\033[%sm%s\033[0m" % ("1;39" if n == 15 else "39", s)
    return "\033[38;5;%sm%s\033[0m" % (n, s)


def read(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def write(path, data):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = "%s.%d" % (path, os.getpid())
    with os.fdopen(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(data, f)
    os.replace(tmp, path)


# --- The Spotify app on this Mac ---
def from_app():
    if subprocess.run(["pgrep", "-x", "Spotify"], capture_output=True).returncode:
        return None                                   # never launch it just to ask
    script = '''tell application "Spotify"
set t to current track
set s to ASCII character 31
return (player state as text) & s & (name of t) & s & (artist of t) & s & (album of t) & s & (artwork url of t)
end tell'''
    try:
        r = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=4)
    except subprocess.TimeoutExpired:
        return None
    p = r.stdout.rstrip("\n").split("\x1f")
    if r.returncode or len(p) != 5 or not p[1]:
        return None
    return {"state": p[0], "name": p[1], "artist": p[2], "album": p[3], "art": p[4]}


# --- The Spotify Web API ---
def post_token(fields):
    req = urllib.request.Request("https://accounts.spotify.com/api/token", urllib.parse.urlencode(fields).encode())
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def save_token(client, tok, old=None):
    auth = {"client_id": client, "access": tok["access_token"], "expires": time.time() + tok["expires_in"] - 60,
            "refresh": tok.get("refresh_token") or (old or {}).get("refresh")}
    write(AUTH, auth)
    return auth


def api(path):
    auth = read(AUTH)
    if not auth:
        return None
    if time.time() > auth["expires"]:
        auth = save_token(auth["client_id"], post_token({"grant_type": "refresh_token", "refresh_token": auth["refresh"],
                                                         "client_id": auth["client_id"]}), auth)
    req = urllib.request.Request("https://api.spotify.com/v1/" + path, headers={"Authorization": "Bearer " + auth["access"]})
    with urllib.request.urlopen(req, timeout=10) as r:
        body = r.read()
    return json.loads(body) if body else None


def track(t, state):
    images = t["album"].get("images") or [{}]
    return {"state": state, "name": t["name"], "artist": ", ".join(a["name"] for a in t["artists"]),
            "album": t["album"]["name"], "art": images[-1].get("url", "")}


def refresh():
    data = api("me/player/recently-played?limit=10")
    if data is None:
        return None
    songs = [dict(track(i["track"], "last played"), at=i["played_at"]) for i in data["items"]]
    write(RECENT, songs)
    return songs


def problem(e):
    if isinstance(e, urllib.error.HTTPError):
        return {400: "sign-in expired, run: music setup", 401: "sign-in expired, run: music setup",
                403: "Spotify refused access: check your app's settings and that your account is allowed",
                429: "Spotify is rate limiting, try again soon"}.get(e.code, "Spotify error %d" % e.code)
    return "couldn't reach Spotify"


def setup():
    print("\n  Connect Spotify (one time)\n\n  1. Open https://developer.spotify.com/dashboard and choose Create app.\n"
          "  2. Any name is fine. Set the Redirect URI to exactly:\n       %s\n"
          "  3. Tick Web API, save, then copy the Client ID (not the secret).\n" % REDIRECT)
    client = input("  Paste the Client ID: ").strip()
    if not re.fullmatch(r"[0-9a-fA-F]{32}", client):
        sys.exit("  That doesn't look like a Client ID (32 letters and numbers).")
    verifier, state = secrets.token_urlsafe(64), secrets.token_urlsafe(16)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    got = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            u = urllib.parse.urlparse(self.path)
            q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
            ok = u.path == "/callback" and secrets.compare_digest(q.get("state", ""), state)
            if ok:
                got.update(q)
            self.send_response(200 if ok else 404)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"Done. You can close this tab and go back to Terminal." if ok else b"Not found")

        def log_message(self, *a):
            pass

    try:
        server = http.server.HTTPServer(("127.0.0.1", 8888), Handler)
    except OSError:
        sys.exit("  Port 8888 is in use (Jupyter often uses it). Close that and try again.")
    url = "https://accounts.spotify.com/authorize?" + urllib.parse.urlencode({
        "client_id": client, "response_type": "code", "redirect_uri": REDIRECT, "scope": SCOPES,
        "state": state, "code_challenge_method": "S256", "code_challenge": challenge})
    print("  Opening your browser. Approve access there...")
    webbrowser.open(url)
    server.timeout, end = 1, time.time() + 180
    while not got and time.time() < end:
        server.handle_request()
    server.server_close()
    if "code" not in got:
        sys.exit("  Not connected: " + clean(got.get("error", "timed out")))
    try:
        save_token(client, post_token({"grant_type": "authorization_code", "code": got["code"], "redirect_uri": REDIRECT,
                                       "client_id": client, "code_verifier": verifier}))
        refresh()
    except (urllib.error.URLError, OSError) as e:
        sys.exit("  " + problem(e))
    print("  Connected. Type: music\n")


# --- Cover art as blocks ---
LEVELS = (0, 95, 135, 175, 215, 255)


def nearest(r, g, b):
    """Closest of Terminal's 256 colours."""
    q = [min(range(6), key=lambda i: abs(LEVELS[i] - v)) for v in (r, g, b)]
    cube = tuple(LEVELS[i] for i in q)
    k = max(0, min(23, round(((r + g + b) / 3 - 8) / 10)))
    dist = lambda p: sum((a - v) ** 2 for a, v in zip(p, (r, g, b)))
    return 232 + k if dist((8 + 10 * k,) * 3) < dist(cube) else 16 + 36 * q[0] + 6 * q[1] + q[2]


def blocks(image, size):
    """Shrink with macOS's own sips, then read the bitmap."""
    out = "%s.%d.%d.bmp" % (image, size, os.getpid())
    try:
        subprocess.run(["sips", "-z", str(size), str(size), "-s", "format", "bmp", image, "--out", out],
                       capture_output=True, timeout=10, check=True)
        with open(out, "rb") as f:
            d = f.read()
    finally:
        if os.path.exists(out):
            os.remove(out)
    num = lambda at, n: int.from_bytes(d[at:at + n], "little", signed=True)
    start, w, h, step = num(10, 4), num(18, 4), num(22, 4), num(28, 2) // 8
    stride = (w * step + 3) // 4 * 4
    rows = []
    for y in range(abs(h)):
        base = start + (y if h < 0 else h - 1 - y) * stride
        rows.append("".join("\033[48;5;%dm  " % nearest(*d[base + x * step:base + x * step + 3][::-1]) for x in range(w)) + "\033[0m")
    return rows


def cover(url, size, wait):
    blank = ["\033[48;5;0m" + "  " * size + "\033[0m"] * size
    host = urllib.parse.urlparse(url)
    if host.scheme != "https" or not (host.hostname or "").endswith((".scdn.co", ".spotifycdn.com")):
        return blank
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    path = os.path.join(CACHE, "cover-" + hashlib.sha256(url.encode()).hexdigest()[:16])
    try:
        if not os.path.exists(path):
            with urllib.request.urlopen(url, timeout=wait) as r:
                data = r.read(5_000_000)
            for old in os.listdir(CACHE):             # keep only the current cover
                if old.startswith("cover-"):
                    os.remove(os.path.join(CACHE, old))
            with open(path, "wb") as f:
                f.write(data)
        return blocks(path, size)
    except (OSError, subprocess.SubprocessError, IndexError, TypeError):
        return blank


def show(brief):
    size, count, error = (16, 9, "") if brief else (24, 10, "")
    songs, now = read(RECENT) or [], from_app()
    if not brief and read(AUTH):
        try:
            songs = refresh() or songs
            if not now:
                p = api("me/player/currently-playing")
                if p and p.get("item") and p["item"].get("album"):
                    now = track(p["item"], "playing" if p.get("is_playing") else "paused")
        except (urllib.error.URLError, OSError) as e:
            error = problem(e)
    now = now or (songs[0] if songs else None)
    if not now:
        if not brief:
            print("\n  Nothing playing. Open Spotify, or run: music setup\n")
        return
    width = max(24, min(60, os.get_terminal_size().columns - size * 2 - 8 if sys.stdout.isatty() else 60))
    label = {"playing": "Now playing", "paused": "Paused"}.get(now["state"], "Last played")
    text = ["\033[48;5;4;38;5;15m %s \033[0m" % label, c(15, fit(now["name"], width)), c(4, fit(now["artist"], width))]
    if not brief:
        text.append(c(8, fit(now["album"], width)))
    text.append("")
    if songs:
        text.append(c(8, "Recently played"))
        rest = size - len(text) - (1 if error else 0)
        for s in songs[:min(count, rest)]:
            name = fit(s["name"], width * 3 // 5)
            text.append(c(4, name) + c(8, "  " + fit(s["artist"], max(8, width - len(name) - 2))))
    elif not read(AUTH):
        text.append(c(8, "For recently played songs, run: ") + c(4, "music setup"))
    if error:
        text.append(c(9, error))
    print()
    for i, row in enumerate(cover(now["art"], size, 2 if brief else 10)):
        print("  " + row + "   " + (text[i] if i < len(text) else ""))
    if not brief:
        print()


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if mode == "setup":
            setup()
        elif mode == "logout":
            for p in (AUTH, RECENT):
                if os.path.exists(p):
                    os.remove(p)
            print("  Signed out on this Mac. To remove access fully: https://www.spotify.com/account/apps")
        elif mode == "refresh":
            try:
                refresh()
            except (urllib.error.URLError, OSError):
                pass
        else:
            show(mode == "brief")
    except (KeyboardInterrupt, EOFError):
        sys.exit("\n  Cancelled.")

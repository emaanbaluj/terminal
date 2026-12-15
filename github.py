#!/usr/bin/env python3
"""Your GitHub in the terminal: notifications, assigned issues, pull requests and recent repos.

  github.py          fetch everything and show it
  github.py brief    smaller version for the greeting, using the saved copy
  github.py refresh  update the saved copy quietly, if it is old

Signs in with GITHUB_TOKEN if it is set, otherwise with the GitHub CLI's login
(gh auth login). It only reads from GitHub, and never saves or prints the token.
"""
import colorsys, os, shutil, subprocess, sys, tempfile, time, urllib.parse, urllib.request
from datetime import datetime
from itertools import islice

from music import c, clean, fit, nearest, read, write

CACHE = os.path.expanduser("~/.cache/lakeside/github.json")
MAX_AGE = 60
REPOS, ITEMS, PICTURE, SMALL = 5, 5, 24, 12   # repos shown, items per list, picture widths
PURPLE, LILAC = 98, 141                       # closest of Terminal's 256 colours to GitHub's #8957e5, and a lighter one
GREETING = 37                                 # lines the rest of the greeting and the prompt need
LOGO = """\
  ▄▄████▄▄
 ██ ▀▀▀▀ ██
██▀      ▀██
██▄      ▄██
 █ ▀    ███
  ▀▀    ▀▀""".split("\n")


def token():
    if os.environ.get("GITHUB_TOKEN"):
        return os.environ["GITHUB_TOKEN"]
    if shutil.which("gh"):
        r = subprocess.run(["gh", "auth", "token", "--hostname", "github.com"], capture_output=True, text=True, timeout=10)
        if r.returncode == 0 and r.stdout.strip():
            return r.stdout.strip()
    raise RuntimeError("Not signed in to GitHub. Run: gh auth login")


def vivid(r, g, b):
    """Brighter and more colourful: Terminal's palette turns dark colours grey."""
    h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    return [round(255 * x) for x in colorsys.hsv_to_rgb(h, min(1, s * 1.7), v ** 0.65)]


def picture(url, size):
    """The profile picture as size x size/2 characters. Each ▀ is two pixels: its colour and its background."""
    blank = [" " * size] * (size // 2)
    host = urllib.parse.urlparse(url)
    if host.scheme != "https" or not (host.hostname or "").endswith(".githubusercontent.com"):
        return blank
    try:
        with tempfile.TemporaryDirectory() as tmp:
            image, bmp = os.path.join(tmp, "avatar"), os.path.join(tmp, "avatar.bmp")
            with urllib.request.urlopen(url, timeout=10) as r, open(image, "wb") as f:
                f.write(r.read(5_000_000))
            subprocess.run(["sips", "-z", str(size), str(size), "-s", "format", "bmp", image, "--out", bmp],
                           capture_output=True, timeout=10, check=True)
            with open(bmp, "rb") as f:
                d = f.read()
        num = lambda at, n: int.from_bytes(d[at:at + n], "little", signed=True)
        start, w, h, step = num(10, 4), num(18, 4), num(22, 4), num(28, 2) // 8
        stride = (w * step + 3) // 4 * 4

        def pixel(x, y):
            at = start + (y if h < 0 else h - 1 - y) * stride + x * step
            return nearest(*vivid(*d[at:at + 3][::-1]))

        return ["".join("\033[38;5;%d;48;5;%dm▀" % (pixel(x, y), pixel(x, y + 1)) for x in range(w)) + "\033[0m"
                for y in range(0, abs(h) - 1, 2)]
    except (OSError, subprocess.SubprocessError, IndexError, TypeError):
        return blank                                  # the rest is still worth showing


def tag(s):
    return "\033[48;5;%d;38;5;15m %s \033[0m" % (PURPLE, s)


def day(ts):
    return datetime.fromtimestamp(ts).strftime("%d %b %Y") if ts else "never"


def place(r, width):
    return fit(r["repo"], width) + (" #%d" % r["number"] if r["number"] else "")


def title(r):
    return ("(%s) " % r["reason"] if r.get("reason") else "") + r["title"]


def count(n, word):
    return "%d %s%s" % (n, word, "" if n == 1 else "s")


def beside(art, text, gap=0):
    """Print text to the right of a picture, centred on its height."""
    top = max(0, (len(art) - len(text)) // 2)
    for i in range(max(len(art), len(text))):
        print("  " + (art[i] if i < len(art) else " " * gap) + "   " + (text[i - top] if 0 <= i - top < len(text) else ""))


def logo():
    return [c(PURPLE, row.ljust(SMALL)) for row in LOGO]


def fetch(gh):
    def search(query):
        found = gh.search_issues(query + " is:open archived:false", sort="updated", order="desc")
        # islice, because PyGithub's own slicing fails on an empty list
        rows = [{"repo": i.html_url.split("/")[4], "number": i.number, "title": i.title} for i in islice(found, ITEMS)]
        return found.totalCount, rows

    def notifications():
        # Unread only. Counted here (up to 99), because PyGithub's totalCount is wrong for notifications
        found, rows = list(islice(me.get_notifications(), 99)), []
        for n in found[:ITEMS]:
            last = (n.subject.url or "").rsplit("/", 1)[-1]
            rows.append({"repo": n.repository.name, "number": int(last) if last.isdigit() else None,
                         "title": n.subject.title, "reason": n.reason.replace("_", " ")})
        return len(found), rows

    me = gh.get_user()
    return {
        "notifications": notifications(),
        "picture": picture(me.avatar_url, PICTURE), "small": picture(me.avatar_url, SMALL),
        "name": me.name or me.login, "login": me.login,
        "followers": me.followers, "following": me.following,
        "public": me.get_repos(affiliation="owner", visibility="public").totalCount,
        "private": me.get_repos(affiliation="owner", visibility="private").totalCount,
        "repos": [{"name": r.name, "pushed": r.pushed_at.timestamp() if r.pushed_at else None, "language": r.language or "", "private": r.private}
                  for r in islice(me.get_repos(affiliation="owner", sort="pushed", direction="desc"), REPOS)],
        "issues": search("is:issue assignee:@me"),
        "reviews": search("is:pr review-requested:@me"),
        "mine": search("is:pr author:@me"),
    }


def show(d):
    width = shutil.get_terminal_size((90, 24)).columns
    side = max(20, width - PICTURE - 7)

    def items(found):
        total, rows = found
        for r in rows:
            where = place(r, 40)
            print("  " + c(LILAC, where) + "  " + c(4, fit(title(r), max(20, width - len(where) - 6))))
        if total > len(rows):
            print("  " + c(8, "and %d more" % (total - len(rows))))
        if not total:
            print("  " + c(8, "none"))

    print()
    beside(logo(), [tag("GitHub"), c(8, datetime.now().strftime("%A %d %B %Y"))])
    print()
    beside(d["picture"], [
        c(15, fit(d["name"], side)),
        c(LILAC, "@" + d["login"]),
        "",
        c(4, "%s (%d public, %d private)" % (count(d["public"] + d["private"], "repo"), d["public"], d["private"])),
        c(4, "%s, %d following" % (count(d["followers"], "follower"), d["following"])),
        "",
        c(4, count(d["issues"][0], "assigned issue")),
        c(4, "%s waiting for your review" % count(d["reviews"][0], "pull request")),
    ])

    print("\n  " + tag("Recent repos"))
    for r in d["repos"]:
        pushed = day(r["pushed"])
        print("  " + c(8, "%-13s" % pushed) + c(LILAC, "%-30s" % fit(r["name"], 29))
              + c(8, "%-18s%s" % (fit(r["language"], 17), "private" if r["private"] else "public")))
    if not d["repos"]:
        print("  " + c(8, "none"))
    for heading, key in (("Notifications", "notifications"), ("Assigned issues", "issues"), ("Waiting for your review", "reviews"), ("Your open pull requests", "mine")):
        print("\n  " + tag(heading))
        items(d[key])
    print()


def brief(d):
    if not d or "notifications" not in d:
        print("\n  " + c(8, "GitHub is loading. Type github to see it now."))
        return
    size = shutil.get_terminal_size((90, 44))
    width = max(40, size.columns - 2 * SMALL - 8)
    reviews, mine = d["reviews"], d["mine"]
    lists = [("unread", d["notifications"][0], d["notifications"][1], "all caught up"),
             ("issues", d["issues"][0], d["issues"][1], "none assigned"),
             ("PRs", reviews[0] + mine[0], [dict(r, reason="review") for r in reviews[1]] + mine[1], "none open")]
    # Share the lines that fit between the three lists; each gets at least one
    shown, spare = [1, 1, 1], max(3, size.lines - GREETING) - 3
    while spare > 0 and any(n < len(l[2]) for n, l in zip(shown, lists)):
        for i, l in enumerate(lists):
            if spare > 0 and shown[i] < len(l[2]):
                shown[i], spare = shown[i] + 1, spare - 1

    at = datetime.fromtimestamp(d["at"])
    at = at.strftime("%H:%M" if at.date() == datetime.now().date() else "%d %b %H:%M")
    text = [tag("GitHub") + c(LILAC, " @" + d["login"]) + c(8, "  as of %s, type " % at) + c(LILAC, "github") + c(8, " for more")]
    for (label, total, rows, none), n in zip(lists, shown):
        head = "%-7s%3d  " % (label, total)
        for r in rows[:n]:
            where = place(r, 16)
            text.append(c(PURPLE, head) + c(LILAC, where) + "  " + c(4, fit(title(r), max(12, width - len(where) - 14))))
            head = " " * len(head)
        if not rows:
            text.append(c(PURPLE, head) + c(8, none))
    print()
    beside([a + "  " + b for a, b in zip(logo(), d["small"])], text, 2 * SMALL + 2)


def update():
    """Fetch and save. Any failure becomes a RuntimeError with a message worth showing."""
    # This file is called github.py, which would hide the PyGithub library (also "github").
    # Stop looking in this folder before importing it.
    here = os.path.dirname(os.path.abspath(__file__))
    sys.path = [p for p in sys.path if os.path.abspath(p or ".") != here]
    try:
        import requests
        from github import Auth, BadCredentialsException, Github, GithubException
    except ImportError:
        raise RuntimeError("PyGithub isn't installed for this Python (%s)" % sys.executable)
    try:
        # Small pages, and no pause between requests: this only makes a handful
        d = fetch(Github(auth=Auth.Token(token()), per_page=10, seconds_between_requests=0, timeout=15))
    except BadCredentialsException:
        raise RuntimeError("GitHub refused the sign-in. Unset GITHUB_TOKEN if it is old, or run: gh auth login")
    except GithubException as e:
        raise RuntimeError("GitHub error %s: %s" % (e.status, clean(e.message or "")))
    except requests.exceptions.RequestException:
        raise RuntimeError("Couldn't reach GitHub.")
    d["at"] = time.time()
    write(CACHE, d)
    return d


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if mode == "brief":
            brief(read(CACHE))
        elif mode == "refresh":
            if not os.path.exists(CACHE) or time.time() - os.path.getmtime(CACHE) > MAX_AGE:
                update()
        else:
            show(update())
    except RuntimeError as e:
        sys.exit("  %s" % e)
    except KeyboardInterrupt:
        sys.exit("\n  Cancelled.")

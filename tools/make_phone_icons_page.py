"""Drafts of the collapsed phone as app icons with badges (owner, 2027-01-01) -> export/phone_icons.html. Pictures only: nothing here is in the game."""
import os, re
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
from make_radio_cuts import PAGE
C = dict(farewell="#ffd24a", messages="#bdadff", bank="#4dd9bf", navi="#4fc2d9", radio="#ff73ad")
I = dict(
    farewell='<path d="M9.5 5.5h5v2.3h-5z"/><path d="M3 14.5c0-1.4 1-2.2 2.3-2.4L7.5 8.6c.3-.5.8-.8 1.4-.8h6.2c.6 0 1.1.3 1.4.8l2.2 3.5c1.3.2 2.3 1 2.3 2.4v2.3H3z"/><path d="M5 18.3h4.5M14.5 18.3H19" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
    messages='<path d="M3 7.2 12 13l9-5.8V6.5C21 5.7 20.3 5 19.5 5h-15C3.700 5 3 5.700 3 6.500z"/><path d="M3 9.400V17.500C3 18.300 3.700 19 4.500 19h15c.8 0 1.500-.700 1.500-1.500V9.400l-9 5.800z"/>',
    bank='<path d="M12 3 3 8v1.800h18V8z"/><path d="M5 11h2.600v6H5zM10.700 11h2.600v6h-2.600zM16.400 11H19v6h-2.600zM3 18.300h18V20.500H3z"/>',
    navi='<path d="M12 2.800 19.500 20.500 12 16.800 4.500 20.500z"/>',
    radio='<path d="M4.500 9h15c.8 0 1.500.700 1.500 1.500v8c0 .8-.7 1.500-1.500 1.500h-15C3.700 20 3 19.300 3 18.500v-8C3 9.700 3.700 9 4.500 9zm3.300 2.700a2.800 2.800 0 1 0 0 5.600 2.800 2.800 0 0 0 0-5.600zM13 12v1.700h5.500V12zm0 3.300V17h5.500v-1.700z" fill-rule="evenodd"/><path d="M7 8.500 17 4" stroke="currentColor" stroke-width="1.700" stroke-linecap="round"/>')
ORDER = ["farewell", "messages", "bank", "navi", "radio"]


def icon(app, lit, badge=""):
    """badge: a number, "." = a red dot, "" = nothing."""
    b = '<i class="dot"></i>' if badge == "." else '<i class="num">%s</i>' % badge if badge else ""
    return '<span class="ic" style="color:%s"><svg viewBox="0 0 24 24" fill="currentColor">%s</svg>%s</span>' % (C[app] if lit else "#77808f", I[app], b)


# What is going on: app -> (lit, badge), and the line of words for version B
STATES = [
    ("Nothing new", {}, "Looking for rides", "farewell"),
    ("3 new offers, 2 unread messages", {"farewell": (1, "3"), "messages": (1, "2")}, "3 offers", "farewell"),
    ("Radio on, route to fuel, a fine was charged", {"navi": (1, ""), "radio": (1, ""), "bank": (1, ".")}, "Fuel · 380 m", "navi"),
    ("On a ride, 1 message, MP3 playing", {"farewell": (1, ""), "messages": (1, "1"), "radio": (1, "")}, "On a ride", "farewell"),
]
TAB = '<span class="key">Tab</span>'


def bar(v, st):
    _, on, words, app = st
    if v == "c":
        apps = [a for a in ORDER if a in on] or ["farewell"]
    else:
        apps = ORDER
    row = "".join(icon(a, *on.get(a, (0, ""))) for a in apps)
    if v == "b":
        row += '<span class="sep"></span><span class="w" style="color:%s">%s</span>' % (C[app], words)
    return '<div class="bar">%s%s</div>' % (row, TAB)


NAMES = [("a", "A: five icons", "Always all five, in the same places as the phone's tabs. Grey = nothing going on, in colour = something is. No words."),
         ("b", "B: five icons and a short line", "The same, plus a few words on what matters now: offers, the ride, or how far the route still is."),
         ("c", "C: only what's new", "Smallest: an icon shows up only when its app has something. Otherwise just the taxi.")]
CSS = """.shot{position:relative;width:720px;height:170px;background:url(phone_icons/b.png);border-radius:8px;overflow:hidden;zoom:var(--z,1)}
.bar{position:absolute;left:20px;bottom:20px;display:flex;align-items:center;gap:15px;height:44px;padding:0 15px;background:rgba(10,13,20,.88);border:2px solid rgba(255,210,74,.55);border-radius:14px;font:500 17px Roboto,system-ui}
.ic{position:relative;width:28px;height:28px}.ic svg{width:28px;height:28px;display:block}.ic i{position:absolute;background:#f0343c;box-shadow:0 0 0 2px #0a0d14;font:700 12px/17px Roboto,system-ui;color:#fff;text-align:center}
.num{right:-8px;top:-7px;min-width:17px;height:17px;border-radius:9px;box-sizing:border-box;padding:0 4px}.dot{right:-3px;top:-3px;width:10px;height:10px;border-radius:5px}
.sep{width:1px;height:22px;background:#3a4252}.key{background:#e9edf3;color:#111;border-radius:5px;padding:1px 7px;font-size:13px;box-shadow:0 2px 0 #9aa3b2}
.cap{color:#8f98aa;font-size:15px;margin:14px 0 5px}@media(max-width:760px){.shot{--z:.5}}
"""


def main():
    body = '<section><h2>Now</h2><div class="shot" style="background-image:url(phone_icons/n.png)"></div></section>'
    for v, title, note in NAMES:
        body += '<section data-n="collapsed_phone_%s"><h2>%s</h2><p>%s</p>' % (v, title, note)
        for st in STATES:
            body += '<div class="cap">%s</div><div class="shot">%s</div>' % (st[0], bar(v, st))
        body += '<button data-v="yes">Take this one</button><button data-v="no">No</button><input placeholder="Comment"></section>'
    page = PAGE.replace("BODY", body).replace("radio_cuts:", "phone_icons:").replace("<title>Radio cuts</title>", "<title>Collapsed phone</title>").replace("</style>", CSS + "</style>")
    page = re.sub(r"<h1>.*?</p>", "<h1>The collapsed phone as icons: drafts</h1><p>Drawn over a real picture from the game, at full size (1920x1080). Order: Farewell, Messages, SmogBank, Navi, Radio.</p>", page, count=1)
    open(os.path.join(ROOT, "export", "phone_icons.html"), "w", encoding="utf-8", newline="\n").write(page)


if __name__ == "__main__":
    main()

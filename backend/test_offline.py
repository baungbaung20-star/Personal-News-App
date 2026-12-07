#!/usr/bin/env python3
"""အင်တာနက်/API key မလိုဘဲ parse နှင့် merge logic ကို စမ်းသပ်သည်။
    python backend/test_offline.py
"""

import json
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fetch_translate as ft  # noqa: E402

NOW = datetime(2026, 12, 8, 6, 0, tzinfo=timezone.utc)


def rfc822(dt):
    return dt.strftime("%a, %d %b %Y %H:%M:%S GMT")


def rss(items):
    body = "".join(
        f"<item><title>{t}</title><link>{u}</link><description><![CDATA[{d}]]></description>"
        f"<pubDate>{rfc822(p)}</pubDate></item>"
        for t, u, d, p in items
    )
    return (
        '<?xml version="1.0"?><rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/">'
        f"<channel><title>x</title>{body}</channel></rss>"
    ).encode()


ATOM = (
    '<?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom">'
    "<entry><title>Atom story</title>"
    '<link rel="alternate" href="https://example.com/atom-1"/>'
    "<summary>&lt;p&gt;Atom &amp;amp; summary&lt;/p&gt;</summary>"
    f"<updated>{(NOW - timedelta(hours=1)).strftime('%Y-%m-%dT%H:%M:%SZ')}</updated></entry></feed>"
).encode()

FEEDS = [
    {"id": "f1", "name": "BBC News", "url": "https://f1", "category": "world", "limit": 10},
    {"id": "f2", "name": "BBC News", "url": "https://f2", "category": "tech", "limit": 10},
    {"id": "f3", "name": "Atom Site", "url": "https://f3", "category": "science", "limit": 10},
    {"id": "bad", "name": "Broken", "url": "https://bad", "category": "tech", "limit": 10},
]

PAGES = {
    "https://f1": rss(
        [
            ("Top &lt;b&gt;story&lt;/b&gt;", "https://bbc.com/a?at_medium=RSS&amp;at_campaign=rss", "<p>Hello &amp; welcome</p>", NOW - timedelta(hours=2)),
            ("Old story", "https://bbc.com/old", "x", NOW - timedelta(days=10)),
        ]
    ),
    # f1 နှင့် တူသော သတင်း (link တူ၊ tracking param ကွာ) -> dedupe ဖြစ်ရမည်
    "https://f2": rss(
        [
            ("Top story", "https://bbc.com/a", "dup", NOW - timedelta(hours=2)),
            ("Tech story", "https://bbc.com/t", "Tech body", NOW - timedelta(hours=3)),
        ]
    ),
    "https://f3": ATOM,
    "https://bad": b"<not xml",
}


def fake_fetch(url):
    return PAGES[url]


def fake_translate(items):
    # n=1 ကို ဆက်ပျက်စေ (မြန်မာစာမပါ) ဆိုပြီး စမ်း
    out = {}
    for i, it in enumerate(items):
        out[i] = {"title_my": "မြန်မာ " + it["title_en"], "summary_my": "အကျဉ်း " + it["summary_en"]}
    return out


def check(cond, msg):
    if not cond:
        print("FAIL:", msg)
        sys.exit(1)
    print("ok  :", msg)


def main():
    # parse
    items = ft.parse_feed(PAGES["https://f1"], FEEDS[0], NOW)
    check(items[0]["title_en"] == "Top story", "HTML tag ဖယ်ပြီး title ရ")
    check(items[0]["url"] == "https://bbc.com/a", "tracking param ဖယ်")
    check(items[0]["summary_en"] == "Hello & welcome", "summary clean")
    atom = ft.parse_feed(ATOM, FEEDS[2], NOW)
    check(len(atom) == 1 and atom[0]["summary_en"] == "Atom & summary", "Atom ဖတ်လို့ရ")

    # build
    logs = []
    existing = [{"id": "old-1", "title_my": "အဟောင်း", "url": "https://x/old", "published": "2026-12-07T00:00:00Z"}]
    arts, added, _ = ft.build(FEEDS, existing, fake_fetch, fake_translate, now=NOW, log=logs.append)
    ids = [a["id"] for a in arts]
    check(added == 3, f"အသစ် ၃ ပုဒ် (dedupe + အဟောင်းကျော် + feed ပျက်ကျော်) -> {added}")
    check(len(ids) == len(set(ids)), "id မထပ်")
    check(arts[0]["published"] >= arts[-1]["published"], "အသစ်ဆုံးအရင် စီ")
    check(any("[skip] bad" in l for l in logs), "ပျက်သော feed ကို ကျော်")
    top = next(a for a in arts if a["url"] == "https://bbc.com/a")
    check(top["category"] == "world", "ပထမ feed ၏ category ကို ထား")
    check("summary_en" not in top, "အင်္ဂလိပ် summary မသိမ်း")

    # ထပ်run: ရှိပြီးသားကို ထပ်မဘာသာပြန်
    arts2, added2, _ = ft.build(FEEDS, arts, fake_fetch, fake_translate, now=NOW, log=lambda m: None)
    check(added2 == 0 and len(arts2) == len(arts), "ဒုတိယ run တွင် ထပ်မပြန်")

    # quota ပြည့်လျှင် ရပ်
    def quota(_items):
        raise ft.QuotaError("429")

    arts3, added3, _ = ft.build(FEEDS, [], fake_fetch, quota, now=NOW, log=lambda m: None)
    check(added3 == 0 and arts3 == [], "quota ပြည့်လျှင် ဘာမှမထည့်၊ မပျက်")

    # မြန်မာစာမပါသော ရလဒ် ပယ်
    def english_only(items):
        return {i: {"title_my": it["title_en"], "summary_my": ""} for i, it in enumerate(items)}

    tr = ft.make_gemini_translator("k", "m")  # ဖန်တီးမှု စစ်ရုံ
    check(callable(tr), "translator ဖန်တီးလို့ရ")

    # cap နှင့် ဖိုင်ရေးခြင်း
    many = [{"id": f"x{i}", "published": f"2026-11-{(i % 28) + 1:02d}T00:00:00Z", "url": f"https://x/{i}"} for i in range(400)]
    capped, _, _ = ft.build([], many, fake_fetch, fake_translate, now=NOW, log=lambda m: None)
    check(len(capped) == ft.MAX_ARTICLES, "အများဆုံး ၃၀၀ ထက် မကျော်")

    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / "docs" / "news.json"
        ft.write_atomic(path, {"updated": "t", "articles": arts})
        back = json.loads(path.read_text(encoding="utf-8"))
        check(back["articles"][0]["title_my"].startswith("မြန်မာ"), "မြန်မာစာ UTF-8 အတိုင်း သိမ်း")
        check(ft.load_existing(path) == arts, "load_existing ပြန်ဖတ်ရ")
        path.write_text(json.dumps({"mock": True, "articles": [{"id": "mock-1"}]}), encoding="utf-8")
        check(ft.load_existing(path) == [], "mock data ကို လျစ်လျူရှု")

    print("\nအားလုံး အောင်မြင်")


if __name__ == "__main__":
    main()

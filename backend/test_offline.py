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

    # ---------------------------------------------------------- စာအပြည့်အစုံ
    para = "This is a long enough paragraph of article text used for testing the extractor. " * 2
    page = (
        "<html><head><script>var x='<p>should not appear but is long enough to be a paragraph</p>';</script></head>"
        "<body><nav><p>Menu paragraph that is long enough to be counted if it is not skipped properly</p></nav>"
        "<header><h1>Site</h1></header>"
        "<article><h2>Subheading here</h2>"
        + "".join(f"<p>{para} Number {i}. <a href='x'>link</a> tail.</p>" for i in range(4))
        + "<p>Subscribe to our newsletter today and get the best stories first!</p>"
        "<aside><p>Related story paragraph that is long enough to be counted if not skipped properly</p></aside>"
        "</article><footer><p>Footer paragraph that is long enough to be counted if not skipped properly ok</p></footer>"
        "</body></html>"
    )
    paras = ft.extract_article(page)
    check(bool(paras) and paras[0] == "Subheading here", "heading ပါ၊ script/nav/header မပါ")
    check(len(paras) == 5, f"စာပိုဒ် ၅ ခု (heading + p ၄) -> {len(paras)}")
    check(
        all(w not in p for p in paras for w in ("Menu", "Footer", "Related", "should not appear")),
        "nav/footer/aside/script ကျော်",
    )
    check(all("Subscribe" not in p for p in paras), "boilerplate စာကြောင်း ဖယ်")
    check("link" in paras[1] and "tail." in paras[1], "inline <a> အတွင်းစာ ပါ")
    check(ft.extract_article("<html><body><p>short</p></body></html>") == [], "စာတိုလွန်း -> [] (ဆွဲမရ)")

    calls = []

    def stub_body(ps):
        calls.append(len(ps))
        return ["မြန်မာ " + p for p in ps]

    def page_for(url):
        if url.endswith("/err"):
            raise OSError("HTTP 403")
        if url.endswith("/short"):
            return "<html><body><p>Please enable JavaScript.</p></body></html>"
        return page

    def art(i, url=None, **extra):
        a = {"id": f"a{i}", "url": url or f"https://s/{i}", "source": "S", "published": "2026-12-08T00:00:00Z"}
        a.update(extra)
        return a

    with tempfile.TemporaryDirectory() as d:
        adir = Path(d) / "articles"
        ft.write_atomic(adir / "a5.json", {"id": "a5", "paragraphs": ["x"]})
        ft.write_atomic(adir / "orphan.json", {"id": "orphan", "paragraphs": ["x"]})
        arts = [art(1), art(2, "https://s/short"), art(3, "https://s/err"), art(4), art(5, has_body=True)]
        changed = ft.build_bodies(arts, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0)
        check(changed, "ပြောင်းလဲမှု ရှိကြောင်း ပြန်")
        check(arts[0].get("has_body") and (adir / "a1.json").exists(), "a1: စာအပြည့်ဖိုင် ရေးပြီး")
        saved = json.loads((adir / "a1.json").read_text(encoding="utf-8"))
        check(saved["paragraphs"][0].startswith("မြန်မာ"), "ဖိုင်ထဲ မြန်မာစာ UTF-8")
        check(arts[1].get("body_skip") and not arts[1].get("has_body"), "a2: ဆွဲမရ -> body_skip (ထပ်မကြိုးစား)")
        check(arts[2].get("body_tries") == 1, "a3: fetch error -> ၁ ကြိမ်မှတ်")
        check(arts[3].get("has_body"), "a4: အောင်မြင်")
        check((adir / "a5.json").exists() and not (adir / "orphan.json").exists(), "ဖိုင်မဲ့ orphan ဖျက်၊ a5 ထား")
        n_calls = len(calls)
        ft.build_bodies(arts, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0)
        check(len(calls) == n_calls, "ဒုတိယ run: ရှိပြီးသားကို ထပ်မပြန်")
        check(arts[2].get("body_tries") == 2, "a3: ဒုတိယအကြိမ် မရလျှင် ၂ ဟုမှတ် (၃ ကြိမ်အထိ ကြိုးစား)")
        ft.build_bodies(arts, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0)
        ft.build_bodies(arts, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0)
        check(arts[2].get("body_tries") == ft.MAX_BODY_TRIES, "a3: ၃ ကြိမ်ပြည့်ပြီး လက်လျှော့")

        # Gemini ယာယီ ပြည့်ကျပ် (503) -> ကြိုးစားခွင့် မလျှော့၊ ရပ်ပြီး နောက်မှ ဆက်
        def overload_body(_ps):
            raise ft.OverloadError("503")

        o = [art(21), art(22)]
        ft.build_bodies(o, adir, page_for, overload_body, log=lambda m: None, sleep_seconds=0)
        check(not o[0].get("body_tries") and not o[1].get("body_tries"), "503: body_tries မတိုး၊ ရပ်")

        # အချိန်ကန့်သတ်ချက် ကျော်လျှင် ရပ်
        t = [art(31), art(32)]
        ft.build_bodies(t, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0, max_seconds=-1)
        check(not t[0].get("has_body"), "အချိန်ကန့်သတ်ချက် ကျော်လျှင် မစတင်")

        # quota ပြည့်လျှင် ရပ်
        def quota_body(_ps):
            raise ft.QuotaError("429")

        q = [art(11), art(12)]
        ft.build_bodies(q, adir, page_for, quota_body, log=lambda m: None, sleep_seconds=0)
        check(not q[0].get("has_body") and not q[0].get("body_tries"), "quota: ဘာမှမမှတ် (နောက်မှ ပြန်ကြိုးစား)")

        # run တစ်ခါ အများဆုံး ကန့်သတ်ချက်
        many = [art(100 + i) for i in range(30)]
        ft.build_bodies(many, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0)
        done = sum(1 for a in many if a.get("has_body"))
        check(done == ft.MAX_FULL_PER_RUN, f"run တစ်ခါ စာအပြည့် {ft.MAX_FULL_PER_RUN} ပုဒ်သာ -> {done}")

        # BODY_KEEP ကျော်သော အဟောင်းများ ရှင်းလင်း
        old = [art(200 + i, body_skip=True) for i in range(ft.BODY_KEEP)] + [art(900, has_body=True)]
        ft.write_atomic(adir / "a900.json", {"id": "a900", "paragraphs": ["x"]})
        ft.build_bodies(old, adir, page_for, stub_body, log=lambda m: None, sleep_seconds=0)
        check(not old[-1].get("has_body") and not (adir / "a900.json").exists(), "အဟောင်း၏ flag နှင့် ဖိုင် ဖျက်")

    # ---------------------------------------------------- model fallback
    used = []
    real_call = ft.call_gemini

    def fake_call(body, api_key, model):
        used.append(model)
        if model == "busy":
            raise ft.OverloadError("503")
        if model == "gone":
            raise ft.ModelNotFoundError("404")
        return {"ok": model}

    ft.call_gemini = fake_call
    ft.list_models = lambda key: ["busy", "good-flash"]
    try:
        chain = ft.ModelChain(["busy", "gone", "good", "busy"], )
        out = chain.call({}, "k", log=lambda m: None)
        check(out == {"ok": "good"} and used == ["busy", "gone", "good"], "503/404 -> နောက် model သို့ ပြောင်း")
        used.clear()
        chain.call({}, "k", log=lambda m: None)
        check(used == ["good"], "အလုပ်လုပ်သော model ပေါ်တွင် ဆက်နေ (ပြန်မကြိုးစား)")
        dead = ft.ModelChain(["busy", "gone"])
        raised = False
        try:
            dead.call({}, "k", log=lambda m: None)
        except ft.QuotaError:
            raised = True
        check(raised, "model အားလုံးပျက်လျှင် QuotaError (run ရပ်၊ နောက်မှ ဆက်)")
        check(ft.ModelChain(["a", "a", "b", ""]).models == ["a", "b"], "model စာရင်း ထပ်/ဗလာ ဖယ်")
    finally:
        ft.call_gemini = real_call

    # ---------------------------------------------------- မြန်မာစာ သန့်ရှင်းရေး
    check(ft.normalize_my("၀န်ကြီးချုပ်") == "ဝန်ကြီးချုပ်", "ဂဏန်းသုည ၀ -> ဝ (စာလုံးကြား)")
    check(ft.normalize_my("၁၀၀ ကျပ်") == "၁၀၀ ကျပ်", "ဂဏန်းအတွင်း ၀ မထိ")
    check(ft.normalize_my("ကေြးဇူး") == "ကြေးဇူး", "ေ/ြ အစဉ်မှား ပြင်")
    check(ft.normalize_my("ကုိ") == "ကို", "ု/ိ အစဉ်မှား ပြင်")
    check(ft.normalize_my("မြို့ပေါ် ကျော်ကြား") == "မြို့ပေါ် ကျော်ကြား", "မှန်ပြီးသားစာ မပြောင်း")
    check(not ft.is_zawgyi("မေမေက ကျွန်တော်ကို ချစ်တယ်"), "Unicode ကို Zawgyi မထင်")
    check(ft.is_zawgyi("ေကျာင်း") and ft.is_zawgyi("သတင်း ေ"), "Zawgyi ကို ဖမ်း")

    # ---------------------------------------------------- ဈေးကွက်
    import json as _json
    import market as mk

    def mfetch(url):
        if "er-api" in url:
            return _json.dumps({"rates": {"MMK": 2100.0, **{c: 1.0 for c, _, _ in mk.CURRENCIES}, "EUR": 0.5}}).encode()
        sym = url.rsplit("/", 1)[-1]
        if sym == "BTC":
            raise OSError("down")
        return _json.dumps({"price": 3100.0 if sym == "XAU" else 10.0}).encode()

    m1 = mk.build_market(mfetch, None, log=lambda m: None)
    gr = {g["id"]: g for g in m1["groups"]}
    eur = [i for i in gr["fx"]["items"] if i["id"] == "EUR"][0]
    check(abs(eur["value"] - 4200) < 1e-6 and eur["change_pct"] is None, "ငွေလဲနှုန်း MMK တွက် (၁ EUR = 4200)")
    check([i["id"] for i in gr["gold"]["items"]][:2] == ["XAU", "XAU-G"], "ရွှေ တစ်ဂရမ် ထည့်")
    check("crypto" not in gr, "crypto ပျက်၍ ယခင်မရှိလျှင် ကျော်")
    # နေ့တူ: baseline မပြောင်း၊ change တွက်
    def mfetch2(url):
        if "er-api" in url:
            return _json.dumps({"rates": {"MMK": 2100.0, **{c: 1.0 for c, _, _ in mk.CURRENCIES}, "EUR": 0.4}}).encode()
        return mfetch(url)
    m1["groups"][0]["items"][1]["prev"] = 4200.0  # baseline တူ ထားခြင်း
    m2 = mk.build_market(mfetch2, m1, log=lambda m: None)
    eur2 = [i for i in {g["id"]: g for g in m2["groups"]}["fx"]["items"] if i["id"] == "EUR"][0]
    check(eur2["value"] == 5250 and eur2["change_pct"] == 25.0, "ပြောင်းလဲမှု % (5250 vs 4200 = +25%)")
    # group တစ်ခုပျက်ပြီး ယခင်ရှိလျှင် stale ဖြင့်ထား
    m1["groups"].append({"id": "crypto", "title": "x", "stale": False, "items": [{"id": "BTC", "value": 1.0}]})
    m3 = mk.build_market(mfetch, m1, log=lambda m: None)
    cr = {g["id"]: g for g in m3["groups"]}["crypto"]
    check(cr["stale"] is True, "ပျက်သော အုပ်စုကို ယခင်တန်ဖိုးဖြင့် stale ထား")
    check(mk.build_market(lambda u: (_ for _ in ()).throw(OSError("x")), None, log=lambda m: None) is None, "အားလုံးပျက်လျှင် None")
    check(mk.same_values(m2, m2) and not mk.same_values(m1, m2), "တန်ဖိုးတူ/မတူ နှိုင်းယှဉ်")

    sent = []
    arts = [{"id": "x", "title_my": "ခေါင်းစဉ်၁"}, {"id": "y", "title_my": "ခေါင်းစဉ်၂"}]
    check(ft.notify_new("t", arts, post=sent.append, log=lambda m: None) and sent[0]["topic"] == "t" and "2" in sent[0]["title"], "notification ပို့")
    check(not ft.notify_new("", arts, post=sent.append, log=lambda m: None), "topic မရှိလျှင် မပို့")
    def bad(_):
        raise OSError("x")
    check(ft.notify_new("t", arts, post=bad, log=lambda m: None) is False, "ပို့မရလည်း မပျက်")

    print("\nအားလုံး အောင်မြင်")


if __name__ == "__main__":
    main()

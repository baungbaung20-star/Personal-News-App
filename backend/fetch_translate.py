#!/usr/bin/env python3
"""RSS မှ သတင်းယူ → Gemini ဖြင့် မြန်မာလို ဘာသာပြန် → docs/news.json ထုတ်ပေးသည်။

- Python standard library သာ သုံးသည် (pip install မလို)။
- မဘာသာပြန်ရသေးသော သတင်းအသစ်များကိုသာ ဘာသာပြန်သည် (quota ချွေတာရန်)။
- headline + အကျဉ်းချုပ် + မူရင်း link သာ သိမ်းသည်။ သတင်းအပြည့်အစုံ မသိမ်းပါ။

သုံးပုံ:
    python backend/fetch_translate.py            # ပုံမှန် run (GEMINI_API_KEY လို)
    python backend/fetch_translate.py --check    # feed တစ်ခုချင်း အလုပ်လုပ်/မလုပ် စစ်ရုံ
    python backend/fetch_translate.py --dry-run  # ဘာသာမပြန်ဘဲ ဘာတွေ ထပ်ထည့်မလဲ ကြည့်ရုံ
"""

import argparse
import hashlib
import html
import json
import os
import re
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent
FEEDS_FILE = ROOT / "feeds.json"
OUT_FILE = ROOT.parent / "docs" / "news.json"

MAX_ARTICLES = 300  # news.json ထဲ ထားမည့် အများဆုံး အရေအတွက်
MAX_NEW_PER_RUN = 40  # run တစ်ခါလျှင် ဘာသာပြန်မည့် အများဆုံး အရေအတွက်
BATCH_SIZE = 8  # Gemini request တစ်ခုတွင် ပါမည့် သတင်းအရေအတွက်
MAX_AGE_DAYS = 3  # ဒီထက်ဟောင်းသော သတင်းကို မယူပါ
SUMMARY_CHARS = 500  # ဘာသာမပြန်ခင် အကျဉ်းချုပ်ကို ဒီအရှည်အထိ ဖြတ်သည်
USER_AGENT = "MyanmarNewsReader/1.0 (personal RSS reader project)"

MYANMAR_RE = re.compile(r"[က-႟]")
TAG_RE = re.compile(r"<[^>]+>")
SPACE_RE = re.compile(r"\s+")


class QuotaError(Exception):
    """Gemini free quota ပြည့်သွားသောအခါ"""


# ---------------------------------------------------------------- feed parsing


def _local(tag):
    return tag.rsplit("}", 1)[-1]


def _text(el, name):
    for child in el:
        if _local(child.tag) == name:
            return "".join(child.itertext()).strip()
    return ""


def _link(el):
    for child in el:
        if _local(child.tag) == "link":
            href = child.get("href") or (child.text or "")
            if href.strip():
                if child.get("rel") in (None, "alternate") or child.text:
                    return href.strip()
    return ""


def clean_text(value):
    value = TAG_RE.sub(" ", value or "")
    value = html.unescape(value)
    return SPACE_RE.sub(" ", value).strip()


def canonical_url(url):
    """tracking parameter (utm_*, at_*) နှင့် fragment ကို ဖယ်ပေးသည်။"""
    parts = urllib.parse.urlsplit(url.strip())
    query = [
        (k, v)
        for k, v in urllib.parse.parse_qsl(parts.query, keep_blank_values=True)
        if not (k.startswith("utm_") or k.startswith("at_"))
    ]
    return urllib.parse.urlunsplit(
        (parts.scheme, parts.netloc, parts.path, urllib.parse.urlencode(query), "")
    )


def parse_date(value):
    if not value:
        return None
    value = value.strip()
    try:
        dt = parsedate_to_datetime(value)
    except (TypeError, ValueError):
        try:
            dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
        except ValueError:
            return None
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def article_id(url):
    return "a-" + hashlib.sha1(url.encode("utf-8")).hexdigest()[:14]


def parse_feed(raw, feed, now=None):
    """RSS 2.0 နှင့် Atom နှစ်မျိုးလုံးကို ဖတ်သည်။ အသစ်ဆုံးအရင် စီပေးသည်။"""
    now = now or datetime.now(timezone.utc)
    root = ET.fromstring(raw)
    items = []
    for el in root.iter():
        if _local(el.tag) not in ("item", "entry"):
            continue
        title = clean_text(_text(el, "title"))
        link = _link(el)
        if not title or not link.startswith(("http://", "https://")):
            continue
        url = canonical_url(link)
        desc = (
            _text(el, "description")
            or _text(el, "summary")
            or _text(el, "encoded")
            or _text(el, "content")
        )
        summary = clean_text(desc)[:SUMMARY_CHARS].rstrip()
        if summary.lower() == title.lower():
            summary = ""
        date_text = (
            _text(el, "pubDate")
            or _text(el, "published")
            or _text(el, "updated")
            or _text(el, "date")
        )
        items.append(
            {
                "id": article_id(url),
                "source": feed["name"],
                "category": feed.get("category", "world"),
                "title_en": title,
                "summary_en": summary,
                "url": url,
                "published": parse_date(date_text) or now,
            }
        )
    items.sort(key=lambda i: i["published"], reverse=True)
    return items


# ----------------------------------------------------------------- translation

PROMPT = (
    "You are a professional news translator. Translate each English news headline and "
    "summary below into natural Burmese (Myanmar language).\n"
    "Rules:\n"
    "- Use standard Myanmar Unicode. NEVER use Zawgyi encoding.\n"
    "- Translate faithfully. Do not add facts, opinions or explanations.\n"
    "- Keep numbers accurate. Write names of people, organizations and places in a form "
    "Burmese readers recognize (transliterate when a common Burmese form exists, "
    "otherwise keep the Latin spelling). Keep well-known tech terms such as AI, iPhone, "
    "Windows in Latin letters.\n"
    "- Headline: one concise line. Summary: at most 2 sentences. If the summary is empty, "
    "return an empty string for summary_my.\n"
    "- Return a JSON array. Each element: n (the same number given), title_my, summary_my.\n\n"
    "Articles:\n"
)

RESPONSE_SCHEMA = {
    "type": "ARRAY",
    "items": {
        "type": "OBJECT",
        "properties": {
            "n": {"type": "INTEGER"},
            "title_my": {"type": "STRING"},
            "summary_my": {"type": "STRING"},
        },
        "required": ["n", "title_my", "summary_my"],
    },
}


def call_gemini(body, api_key, model):
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    data = json.dumps(body).encode("utf-8")
    for attempt in (1, 2, 3):
        req = urllib.request.Request(
            url,
            data=data,
            headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
        )
        try:
            with urllib.request.urlopen(req, timeout=90) as resp:
                return json.loads(resp.read())
        except urllib.error.HTTPError as err:
            detail = err.read().decode("utf-8", "replace")[:1500]
            if err.code in (429, 500, 503) and attempt < 3:
                time.sleep(15 * attempt)
                continue
            if err.code == 429:
                raise QuotaError(detail)
            raise RuntimeError(f"Gemini HTTP {err.code}: {detail}")
    raise RuntimeError("Gemini request failed")


def make_gemini_translator(api_key, model):
    def translate(items):
        payload = [
            {"n": i, "title": it["title_en"], "summary": it["summary_en"]}
            for i, it in enumerate(items)
        ]
        body = {
            "contents": [
                {"parts": [{"text": PROMPT + json.dumps(payload, ensure_ascii=False)}]}
            ],
            "generationConfig": {
                "temperature": 0.2,
                "responseMimeType": "application/json",
                "responseSchema": RESPONSE_SCHEMA,
            },
        }
        resp = call_gemini(body, api_key, model)
        text = resp["candidates"][0]["content"]["parts"][0]["text"]
        result = {}
        for row in json.loads(text):
            n = row.get("n")
            title = (row.get("title_my") or "").strip()
            summary = (row.get("summary_my") or "").strip()
            # မြန်မာစာ မပါသော ရလဒ်ကို လက်မခံ (မှားဘာသာပြန်/ငြင်းဆိုမှု ကာကွယ်ရန်)
            if isinstance(n, int) and 0 <= n < len(items) and MYANMAR_RE.search(title):
                result[n] = {"title_my": title, "summary_my": summary}
        return result

    return translate


# ----------------------------------------------------------------------- merge


def fetch_url(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=25) as resp:
        return resp.read(5_000_000)


def load_existing(path):
    if not path.exists():
        return []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return []
    if not isinstance(data, dict) or data.get("mock"):
        return []
    return [a for a in data.get("articles", []) if isinstance(a, dict) and a.get("id")]


def build(feeds, existing, fetch, translate, now=None, log=print, translate_enabled=True):
    """(အားလုံးသော သတင်းစာရင်း, အသစ်ထည့်သော အရေအတွက်, ဘာသာပြန်ရန် ကြိုးစားသော အရေအတွက်) ကို ပြန်ပေးသည်။"""
    now = now or datetime.now(timezone.utc)
    oldest = now - timedelta(days=MAX_AGE_DAYS)
    known_ids = {a["id"] for a in existing}
    candidates = {}  # id -> item (feed အစဉ်အတိုင်း ပထမဆုံးတွေ့တာ အနိုင်ရ)

    for feed in feeds:
        try:
            items = parse_feed(fetch(feed["url"]), feed, now)
        except Exception as err:  # feed တစ်ခုပျက်လည်း ကျန်တာ ဆက်သွားရန်
            log(f"[skip] {feed['id']}: {type(err).__name__}: {err}")
            continue
        fresh = 0
        for item in items[: int(feed.get("limit", 10))]:
            if item["published"] < oldest or item["id"] in known_ids:
                continue
            if item["id"] not in candidates:
                candidates[item["id"]] = item
                fresh += 1
        log(f"[ok]   {feed['id']}: {len(items)} items, {fresh} new")

    queue = sorted(candidates.values(), key=lambda i: i["published"], reverse=True)
    queue = queue[:MAX_NEW_PER_RUN]
    log(f"to translate: {len(queue)}")

    added = []
    if translate_enabled:
        for start in range(0, len(queue), BATCH_SIZE):
            batch = queue[start : start + BATCH_SIZE]
            try:
                result = translate(batch)
            except QuotaError as err:
                log(f"[quota] Gemini quota ပြည့်နေသည်၊ ရပ်ပြီး နောက်တစ်ကြိမ်တွင် ဆက်မည်: {err}")
                break
            except Exception as err:
                log(f"[batch-fail] {type(err).__name__}: {err}")
                continue
            for i, item in enumerate(batch):
                tr = result.get(i)
                if not tr:
                    continue
                added.append(
                    {
                        "id": item["id"],
                        "source": item["source"],
                        "category": item["category"],
                        "title_en": item["title_en"],
                        "title_my": tr["title_my"],
                        "summary_my": tr["summary_my"],
                        "url": item["url"],
                        "published": item["published"].strftime("%Y-%m-%dT%H:%M:%SZ"),
                    }
                )
            log(f"translated batch {start // BATCH_SIZE + 1}: total added {len(added)}")

    merged = existing + added
    merged.sort(key=lambda a: str(a.get("published", "")), reverse=True)
    return merged[:MAX_ARTICLES], len(added), len(queue)


def write_atomic(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False, indent=1)
            f.write("\n")
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


# ------------------------------------------------------------------------ main


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true", help="feed တစ်ခုချင်း စစ်ရုံ")
    parser.add_argument("--dry-run", action="store_true", help="ဘာသာမပြန်၊ ဖိုင်မရေး")
    args = parser.parse_args(argv)

    feeds = json.loads(FEEDS_FILE.read_text(encoding="utf-8"))

    if args.check:
        bad = 0
        for feed in feeds:
            try:
                items = parse_feed(fetch_url(feed["url"]), feed)
                newest = items[0]["title_en"][:60] if items else "-"
                print(f"OK    {feed['id']:<11} {len(items):>3} items  newest: {newest}")
            except Exception as err:
                bad += 1
                print(f"FAIL  {feed['id']:<11} {type(err).__name__}: {err}")
        return 1 if bad == len(feeds) else 0

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    model = os.environ.get("GEMINI_MODEL", "").strip() or "gemini-3.5-flash-lite"
    if not api_key and not args.dry_run:
        print("GEMINI_API_KEY မရှိပါ။ GitHub Secrets ထဲ ထည့်ပါ။", file=sys.stderr)
        return 1

    existing = load_existing(OUT_FILE)
    translate = make_gemini_translator(api_key, model) if api_key else None
    articles, added, attempted = build(
        feeds,
        existing,
        fetch_url,
        translate,
        translate_enabled=not args.dry_run,
    )

    if args.dry_run:
        print("dry-run: ဖိုင် မရေးပါ")
        return 0
    if added == 0:
        if attempted > 0:
            # ဘာသာပြန်စရာ ရှိပါလျက် တစ်ပုဒ်မှ မရခဲ့ -> run ကို ✗ (fail) ပြပြီး log ကို ကြည့်ရန်
            print(
                f"အမှား: သတင်း {attempted} ပုဒ် ဘာသာပြန်ရန် ကြိုးစားသော်လည်း တစ်ပုဒ်မှ မရပါ။ အပေါ်က Gemini error ကို ကြည့်ပါ။",
                file=sys.stderr,
            )
            return 1
        print("သတင်းအသစ် မရှိ၊ news.json မပြောင်းပါ")
        return 0

    updated = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    write_atomic(OUT_FILE, {"updated": updated, "articles": articles})
    print(f"news.json ရေးပြီး: {len(articles)} articles ({added} new)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

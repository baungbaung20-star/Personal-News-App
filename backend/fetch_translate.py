#!/usr/bin/env python3
"""RSS မှ သတင်းယူ → Gemini ဖြင့် မြန်မာလို ဘာသာပြန် → docs/news.json ထုတ်ပေးသည် (ဈေးကွက်ဒေတာ docs/market.json ကိုလည်း backend/market.py မှ ပြင်သည်)။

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
from html.parser import HTMLParser
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import market  # noqa: E402

ROOT = Path(__file__).resolve().parent
FEEDS_FILE = ROOT / "feeds.json"
OUT_FILE = ROOT.parent / "docs" / "news.json"
MARKET_FILE = ROOT.parent / "docs" / "market.json"
ARTICLES_DIR = ROOT.parent / "docs" / "articles"  # သတင်းတစ်ပုဒ်ကို ဖိုင်တစ်ခု (စာအပြည့်အစုံ)

MAX_ARTICLES = 300  # news.json ထဲ ထားမည့် အများဆုံး အရေအတွက်
MAX_NEW_PER_RUN = 40  # run တစ်ခါလျှင် ဘာသာပြန်မည့် အများဆုံး အရေအတွက်
BATCH_SIZE = 8  # Gemini request တစ်ခုတွင် ပါမည့် သတင်းအရေအတွက်
MAX_AGE_DAYS = 3  # ဒီထက်ဟောင်းသော သတင်းကို မယူပါ
SUMMARY_CHARS = 500  # ဘာသာမပြန်ခင် အကျဉ်းချုပ်ကို ဒီအရှည်အထိ ဖြတ်သည်
USER_AGENT = "MyanmarNewsReader/1.0 (personal RSS reader project)"

# --- စာအပြည့်အစုံ (full text) ဆိုင်ရာ ကန့်သတ်ချက်များ ---
MAX_FULL_PER_RUN = 12  # run တစ်ခါလျှင် စာအပြည့်ဘာသာပြန်မည့် အများဆုံး (Gemini quota ချွေတာရန်)
MAX_PAGE_FETCH_PER_RUN = 30  # run တစ်ခါလျှင် သတင်းစာမျက်နှာ ဆွဲမည့် အများဆုံး
BODY_KEEP = 120  # နောက်ဆုံး ၁၂၀ ပုဒ်အတွက်သာ စာအပြည့်အစုံ သိမ်းသည် (အဟောင်းကို ဖျက်)
MAX_BODY_CHARS = 4000  # ဘာသာမပြန်ခင် မူရင်းစာကို ဒီအရှည်အထိ ဖြတ်သည်
MIN_BODY_CHARS = 400  # ဒီထက်တိုလျှင် "ဆွဲမရ" ဟု သတ်မှတ် (paywall, bot ပိတ်ထား စသည်)
BODY_SLEEP_SECONDS = 4  # Gemini request များကြား နားချိန် (rate limit ကာကွယ်ရန်)
MAX_BODY_SECONDS = 420  # စာအပြည့်အစုံ အပိုင်းကို ဒီစက္ကန့်ထက် မကြာစေရန် (workflow timeout မတိုင်ခင်)
MAX_BODY_TRIES = 3  # ယာယီအမှား (network, Gemini ရလဒ်ညံ့) အတွက် ကြိုးစားခွင့် အကြိမ်ရေ
GEMINI_ATTEMPTS = 2  # model တစ်ခုချင်းကို ကြိုးစားမည့် အကြိမ်ရေ (ပြီးလျှင် နောက် model သို့ပြောင်း)
DEFAULT_FALLBACK_MODELS = "gemini-3.5-flash"
BROWSER_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0 Safari/537.36"
)
BOILER_RE = re.compile(
    r"(?i)\b(subscribe|sign up|newsletter|cookies?|all rights reserved|follow us|advertisement)\b"
)

MYANMAR_RE = re.compile(r"[က-႟]")
TAG_RE = re.compile(r"<[^>]+>")
SPACE_RE = re.compile(r"\s+")


class QuotaError(Exception):
    """Gemini free quota ပြည့်သွားသောအခါ"""


class OverloadError(QuotaError):
    """Gemini ယာယီ ပြည့်ကျပ်နေသောအခါ (503/500)။ နောက် run တွင် ပြန်ကြိုးစားရန်။"""


class ModelNotFoundError(Exception):
    """model နာမည် မရှိ/မသုံးခွင့်ရှိ (404)"""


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



# ------------------------------------------------------ မြန်မာစာ သန့်ရှင်းရေး

ZAWGYI_RE = re.compile("[\u1060-\u1097]|(?:^|[^\u1000-\u1021\u103b-\u103e\u1039])\u1031")  # Zawgyi: ေ သည် ဗျည်းရှေ့တွင်ရှိ
_ZERO_RE = re.compile("(?<=[\u1000-\u1021\u102b-\u103e])\u1040|\u1040(?=[\u1000-\u1021\u102b-\u103e])")
_MARKS_RE = re.compile("[\u102b-\u102f\u1030\u1031\u103b-\u103e]{2,}")
# Unicode အစဉ်: ျ ြ ွ ှ -> ေ -> ာ ါ -> ိ ီ -> ု ူ -> ံ (ကျန်သည်များ မထိ)
_MARK_RANK = {
    "\u103b": 1, "\u103c": 2, "\u103d": 3, "\u103e": 4,
    "\u1031": 5, "\u102c": 6, "\u102b": 6,
    "\u102d": 7, "\u102e": 7, "\u102f": 8, "\u1030": 8,
}


def _reorder(match):
    run = match.group(0)
    return "".join(sorted(run, key=_MARK_RANK.__getitem__))


def is_zawgyi(text):
    return bool(ZAWGYI_RE.search(text or ""))


def normalize_my(text):
    """AI ထုတ်သော မြန်မာစာမှ အဖြစ်များသော အမှားများကို ပြင်သည်။
    - ၀ (ဂဏန်းသုည) ကို စာလုံးကြားတွင် ဝ (အက္ခရာ) သို့ပြောင်း
    - mark အစဉ်မှား (ေ နှင့် ျ ြ ွ ှ, ု နှင့် ိ) ကို ပြင် (dotted-circle ပေါ်ခြင်း ကာကွယ်)
    - မမြင်ရသော zero-width/BOM များ ဖယ်"""
    text = (text or "").replace("\u200b", "").replace("\ufeff", "").replace("\u200c", "")
    text = _ZERO_RE.sub("\u101d", text)
    return _MARKS_RE.sub(_reorder, text).strip()


# ----------------------------------------------------------------- translation

PROMPT = (
    "You are a professional news translator. Translate each English news headline and "
    "summary below into natural Burmese (Myanmar language).\n"
    "Rules:\n"
    "- Use standard Myanmar Unicode. NEVER use Zawgyi encoding. Type diacritics in the correct "
    "Unicode order so every syllable renders without dotted circles.\n"
    "- Write ALL numbers (dates, scores, prices, percentages) with Western digits 0-9, never "
    "Myanmar digits. Never use the Myanmar digit zero as the letter wa.\n"
    "- Use plain, common Burmese vocabulary as in Burmese news media; avoid rare literary "
    "or Pali words, and avoid inventing words.\n"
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
    for attempt in range(1, GEMINI_ATTEMPTS + 1):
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
            if err.code in (429, 500, 503) and attempt < GEMINI_ATTEMPTS:
                time.sleep(8 * attempt)
                continue
            if err.code == 404:
                raise ModelNotFoundError(detail)
            if err.code == 429:
                raise QuotaError(detail)
            if err.code in (500, 503):
                raise OverloadError(detail)
            raise RuntimeError(f"Gemini HTTP {err.code}: {detail}")
    raise RuntimeError("Gemini request failed")


def list_models(api_key):
    """သုံးလို့ရသော Gemini model နာမည်များ (log ထဲပြရန်)။"""
    req = urllib.request.Request(
        "https://generativelanguage.googleapis.com/v1beta/models?pageSize=200",
        headers={"x-goog-api-key": api_key},
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read())
    return [m["name"].split("/", 1)[-1] for m in data.get("models", []) if "name" in m]


class ModelChain:
    """model စာရင်း။ ပထမ model ပြည့်ကျပ်/မရှိလျှင် နောက် model သို့ ပြောင်းပြီး ဆက်သုံးသည်။"""

    def __init__(self, models):
        self.models = list(dict.fromkeys(m for m in models if m))
        self.index = 0
        self._listed = False

    def call(self, body, api_key, log=print):
        last = None
        while self.index < len(self.models):
            model = self.models[self.index]
            try:
                return call_gemini(body, api_key, model)
            except (QuotaError, ModelNotFoundError) as err:
                last = err
                log(f"[model] {model} မသုံးနိုင် ({type(err).__name__})၊ နောက် model သို့ ပြောင်းသည်")
                self.index += 1
                self._log_available(api_key, log)
        # model အားလုံး မသုံးနိုင်တော့ -> QuotaError ဖြင့် ရပ် (ကြိုးစားခွင့်မလျှော့၊ နောက် run တွင် ပြန်ကြိုးစား)
        raise QuotaError(f"model အားလုံး မသုံးနိုင်ပါ: {str(last)[:200]}")

    def _log_available(self, api_key, log):
        if self._listed:
            return
        self._listed = True
        try:
            names = [n for n in list_models(api_key) if "flash" in n or "pro" in n]
            log("[model] သုံးလို့ရသော model များ: " + ", ".join(sorted(names)[:25]))
        except Exception as err:  # စာရင်းမရလည်း ဆက်သွားရန်
            log(f"[model] model စာရင်း မရပါ: {type(err).__name__}")


def _as_chain(model):
    return model if isinstance(model, ModelChain) else ModelChain([model])


def make_gemini_translator(api_key, model):
    chain = _as_chain(model)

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
        resp = chain.call(body, api_key)
        text = resp["candidates"][0]["content"]["parts"][0]["text"]
        result = {}
        for row in json.loads(text):
            n = row.get("n")
            title = normalize_my(row.get("title_my"))
            summary = normalize_my(row.get("summary_my"))
            # မြန်မာစာ မပါ/Zawgyi ဖြစ်သော ရလဒ်ကို လက်မခံ (နောက် run တွင် ပြန်ကြိုးစား)
            if (
                isinstance(n, int)
                and 0 <= n < len(items)
                and MYANMAR_RE.search(title)
                and not is_zawgyi(title + summary)
            ):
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


def load_updated(path):
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return str(data.get("updated", ""))
    except (OSError, ValueError, AttributeError):
        return ""


# ------------------------------------------------------- full text (စာအပြည့်အစုံ)


class _TextExtractor(HTMLParser):
    """HTML မှ အဓိကစာပိုဒ် (<p>, <h2>, <h3>) များကို ထုတ်ယူသည်။ menu, ကြော်ငြာ စသည် ကျော်သည်။"""

    SKIP = {
        "script", "style", "nav", "footer", "aside", "header",
        "form", "noscript", "svg", "figure", "iframe", "button",
    }
    BLOCK = {"p", "h2", "h3"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.skip = 0
        self.article = 0
        self.buf = None
        self.heading = False
        self.all_paras = []
        self.article_paras = []

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP:
            self.skip += 1
            return
        if self.skip:
            return
        if tag in ("article", "main"):
            self.article += 1
        elif tag in self.BLOCK:
            self.flush()
            self.buf = []
            self.heading = tag != "p"
        elif tag == "br" and self.buf is not None:
            self.buf.append(" ")

    def handle_endtag(self, tag):
        if tag in self.SKIP:
            if self.skip:
                self.skip -= 1
            return
        if self.skip:
            return
        if tag in ("article", "main"):
            if self.article:
                self.article -= 1
        elif tag in self.BLOCK:
            self.flush()

    def handle_data(self, data):
        if self.buf is not None and not self.skip:
            self.buf.append(data)

    def flush(self):
        if self.buf is None:
            return
        text = SPACE_RE.sub(" ", "".join(self.buf)).strip()
        self.buf = None
        if len(text) >= (3 if self.heading else 40):
            self.all_paras.append(text)
            if self.article:
                self.article_paras.append(text)


def extract_article(html_text):
    """စာပိုဒ်စာရင်း ပြန်ပေးသည်။ စာမလုံလောက်ရင် [] (= ဆွဲမရ) ပြန်သည်။"""
    parser = _TextExtractor()
    try:
        parser.feed(html_text)
        parser.close()
    except Exception:
        pass
    parser.flush()

    paras = parser.article_paras
    if sum(len(p) for p in paras) < MIN_BODY_CHARS:
        paras = parser.all_paras

    out, seen, total = [], set(), 0
    for p in paras:
        if p in seen or (len(p) < 200 and BOILER_RE.search(p)):
            continue
        seen.add(p)
        if out and total + len(p) > MAX_BODY_CHARS:
            break
        out.append(p[:MAX_BODY_CHARS])
        total += len(out[-1])
    return out if total >= MIN_BODY_CHARS else []


def fetch_page(url):
    req = urllib.request.Request(
        url, headers={"User-Agent": BROWSER_UA, "Accept": "text/html,application/xhtml+xml"}
    )
    with urllib.request.urlopen(req, timeout=25) as resp:
        raw = resp.read(3_000_000)
        charset = resp.headers.get_content_charset() or "utf-8"
    try:
        return raw.decode(charset, "replace")
    except LookupError:
        return raw.decode("utf-8", "replace")


BODY_PROMPT = (
    "You are a professional news translator. Below is a JSON array containing the "
    "paragraphs of one English news article. Translate every paragraph into natural "
    "Burmese (Myanmar language).\n"
    "Rules:\n"
    "- Use standard Myanmar Unicode. NEVER use Zawgyi encoding. Type diacritics in the correct "
    "Unicode order so every syllable renders without dotted circles.\n"
    "- Write ALL numbers (dates, scores, prices, percentages) with Western digits 0-9, never "
    "Myanmar digits. Never use the Myanmar digit zero as the letter wa.\n"
    "- Use plain, common Burmese vocabulary as in Burmese news media; avoid rare literary "
    "or Pali words, and avoid inventing words.\n"
    "- Translate faithfully. Do not add facts, opinions, or explanations. Do not summarize.\n"
    "- Keep numbers accurate. Write names of people, organizations and places in a form "
    "Burmese readers recognize (transliterate when a common Burmese form exists, otherwise "
    "keep the Latin spelling). Keep well-known tech terms such as AI, iPhone, Windows in "
    "Latin letters.\n"
    "- Return a JSON array of strings: the translation of each paragraph, in the same "
    "order and with the same number of items as the input.\n\n"
    "Paragraphs:\n"
)

BODY_SCHEMA = {"type": "ARRAY", "items": {"type": "STRING"}}


def make_gemini_body_translator(api_key, model):
    chain = _as_chain(model)

    def translate(paragraphs):
        body = {
            "contents": [
                {"parts": [{"text": BODY_PROMPT + json.dumps(paragraphs, ensure_ascii=False)}]}
            ],
            "generationConfig": {
                "temperature": 0.2,
                "responseMimeType": "application/json",
                "responseSchema": BODY_SCHEMA,
            },
        }
        resp = chain.call(body, api_key)
        text = resp["candidates"][0]["content"]["parts"][0]["text"]
        out = [normalize_my(s) for s in json.loads(text) if isinstance(s, str) and s.strip()]
        if any(is_zawgyi(s) for s in out):
            raise RuntimeError("Zawgyi ကုဒ်ပါနေသည်")
        burmese = sum(1 for s in out if MYANMAR_RE.search(s))
        if not out or burmese * 2 < len(out):
            raise RuntimeError("ဘာသာပြန်ရလဒ်တွင် မြန်မာစာ မလုံလောက်ပါ")
        return out

    return translate


def build_bodies(
    articles,
    articles_dir,
    fetch_page_fn,
    translate_body,
    log=print,
    sleep_seconds=BODY_SLEEP_SECONDS,
    max_seconds=MAX_BODY_SECONDS,
):
    """စာအပြည့်အစုံ မရှိသေးသော သတင်းများ (အသစ်ဆုံးအရင်) ကို ဆွဲ၊ ဘာသာပြန်၊ ဖိုင်သိမ်းသည်။
    articles စာရင်းကို တိုက်ရိုက်ပြင်သည် (has_body, body_skip, body_tries)။ ပြောင်းလဲမှု ရှိလျှင် True။
    - body_skip: စာထုတ်မရသော စာမျက်နှာ (paywall, video စသည်) -> ထပ်မကြိုးစားတော့
    - body_tries: ယာယီအမှား အကြိမ်ရေ။ MAX_BODY_TRIES ရောက်လျှင် လက်လျှော့
    - Gemini quota/ပြည့်ကျပ်မှု ဖြစ်လျှင် ဘာမှမမှတ်ဘဲ ရပ်ပြီး နောက် run တွင် ဆက်"""
    changed = False
    keep = articles[:BODY_KEEP]
    translated_count = 0
    fetched = 0
    started = time.monotonic()

    for art in keep:
        if translated_count >= MAX_FULL_PER_RUN or fetched >= MAX_PAGE_FETCH_PER_RUN:
            break
        if time.monotonic() - started > max_seconds:
            log("[body-time] အချိန်ကန့်သတ်ချက် ပြည့်သွားသဖြင့် ရပ်သည်၊ နောက် run တွင် ဆက်မည်")
            break
        if art.get("has_body") or art.get("body_skip") or art.get("body_tries", 0) >= MAX_BODY_TRIES:
            continue

        fetched += 1
        try:
            paragraphs = extract_article(fetch_page_fn(art["url"]))
        except Exception as err:
            log(f"[body-fetch-fail] {art['id']}: {type(err).__name__}: {err}")
            art["body_tries"] = art.get("body_tries", 0) + 1
            changed = True
            continue
        if not paragraphs:
            log(f"[body-unreadable] {art['id']}: စာမလုံလောက် (paywall/bot ပိတ်ထား?) {art['url']}")
            art["body_skip"] = True  # ထပ်မကြိုးစားတော့ပါ
            art.pop("body_tries", None)
            changed = True
            continue

        try:
            translated = translate_body(paragraphs)
        except QuotaError as err:
            log(f"[quota] Gemini quota/ပြည့်ကျပ်မှုကြောင့် စာအပြည့်ဘာသာပြန်ခြင်း ရပ်သည်၊ နောက် run တွင် ဆက်မည်: {str(err)[:120]}")
            break
        except Exception as err:
            log(f"[body-translate-fail] {art['id']}: {type(err).__name__}: {err}")
            art["body_tries"] = art.get("body_tries", 0) + 1
            translated_count += 1
            changed = True
            continue

        write_atomic(articles_dir / f"{art['id']}.json", {"id": art["id"], "paragraphs": translated})
        art["has_body"] = True
        art.pop("body_tries", None)
        translated_count += 1
        changed = True
        log(f"[body-ok] {art['id']}: {len(paragraphs)} paragraphs ({art['source']})")
        if sleep_seconds:
            time.sleep(sleep_seconds)

    # အဟောင်းများ ရှင်းလင်းခြင်း: နောက်ဆုံး BODY_KEEP ပုဒ်ထဲမှ has_body ရှိသည့် ဖိုင်သာ ထား
    for art in articles[BODY_KEEP:]:
        if art.pop("has_body", None):
            changed = True
    wanted = {a["id"] for a in keep if a.get("has_body")}
    if articles_dir.exists():
        for f in articles_dir.glob("*.json"):
            if f.stem not in wanted:
                f.unlink()
                changed = True
    return changed


def notify_new(topic, new_articles, post=None, log=print):
    """ntfy.sh သို့ တွန်းအားပေးချက် (push) ပို့သည်။ ဖုန်းရှိ ntfy app က topic ကို subscribe လုပ်ထားလျှင် ပေါ်လာမည်။
    ပို့မရလည်း သတင်းအပိုင်း မရပ်ပါ။"""
    if not topic or not new_articles:
        return False
    top = [a["title_my"] for a in new_articles[:3]]
    body = {
        "topic": topic,
        "title": f"သတင်းအသစ် {len(new_articles)} ပုဒ်",
        "message": "\n".join("• " + t for t in top),
        "tags": ["newspaper"],
        "priority": 3,
    }
    try:
        if post is None:
            req = urllib.request.Request(
                "https://ntfy.sh",
                data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
                headers={"Content-Type": "application/json; charset=utf-8"},
            )
            urllib.request.urlopen(req, timeout=20).read()
        else:
            post(body)
        log(f"[notify] ntfy သို့ ပို့ပြီး ({len(new_articles)} ပုဒ်)")
        return True
    except Exception as err:
        log(f"[notify-fail] {type(err).__name__}: {err}")
        return False


def update_market(path=MARKET_FILE, fetch=None, log=print):
    """market.json ကို ပြင်သည်။ တန်ဖိုးမပြောင်းလျှင် ဖိုင်မရေး။ ပြောင်း=True။ ဘာသာပြန်နှင့် သီးခြား (မအောင်မြင်လည်း သတင်းကို မထိခိုက်)။"""
    try:
        old = None
        if path.exists():
            try:
                old = json.loads(path.read_text(encoding="utf-8"))
            except ValueError:
                old = None
        new = market.build_market(fetch or fetch_url, old, log=log)
        if new is None:
            log("[market] ဒေတာ တစ်ခုမှ မရ၊ ယခင်ဖိုင်ကို မထိပါ")
            return False
        if old and market.same_values(old, new):
            return False
        write_atomic(path, new)
        log("[market] market.json ရေးပြီး")
        return True
    except Exception as err:  # ဈေးကွက်ပျက်လည်း သတင်းအပိုင်း မရပ်ရ
        log(f"[market-error] {type(err).__name__}: {err}")
        return False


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
    fallback_text = os.environ.get("GEMINI_FALLBACK_MODELS", "").strip() or DEFAULT_FALLBACK_MODELS
    # ပထမ model ပြည့်ကျပ်လျှင် ဒီစာရင်းအတိုင်း ဆက်သုံး
    model = ModelChain([model] + [m.strip() for m in fallback_text.split(",")])
    if not api_key and not args.dry_run:
        print("GEMINI_API_KEY မရှိပါ။ GitHub Secrets ထဲ ထည့်ပါ။", file=sys.stderr)
        return 1

    if not args.dry_run:
        update_market()

    existing = load_existing(OUT_FILE)
    old_ids = {a["id"] for a in existing}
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
        # ဘာသာပြန်စရာ သတင်းအသစ် မရှိသည့်အခါ၊ စာအပြည့်အစုံ အပိုင်းကို ဆက်လုပ်မည်။

    body_changed = False
    if api_key:
        body_changed = build_bodies(
            articles,
            ARTICLES_DIR,
            fetch_page,
            make_gemini_body_translator(api_key, model),
        )

    if added == 0 and not body_changed:
        print("အပြောင်းအလဲ မရှိ၊ ဖိုင်မရေးပါ")
        return 0

    if added > 0:
        updated = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    else:
        updated = load_updated(OUT_FILE)  # စာအပြည့်ထည့်ရုံဆိုလျှင် "နောက်ဆုံးအပ်ဒိတ်" မပြောင်း
    write_atomic(OUT_FILE, {"updated": updated, "articles": articles})
    if added > 0 and old_ids:  # ပထမဆုံး run (ဗလာမှစ) တွင် မပို့
        notify_new(os.environ.get("NTFY_TOPIC", "").strip(), [a for a in articles if a["id"] not in old_ids])
    with_body = sum(1 for a in articles if a.get("has_body"))
    print(f"news.json ရေးပြီး: {len(articles)} articles ({added} new, {with_body} with full text)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

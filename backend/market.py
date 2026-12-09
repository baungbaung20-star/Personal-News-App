"""ဈေးကွက်ဒေတာ (ငွေလဲနှုန်း၊ ရွှေ/ငွေ၊ crypto) → docs/market.json

- အခမဲ့ API နှစ်ခုသာ သုံးသည်: open.er-api.com (ငွေလဲနှုန်း), api.gold-api.com (သတ္ထု/crypto)
- AI မလို၊ key မလို။ Python standard library သာ။
- "ပြောင်းလဲမှု %" ကို ယခင်နေ့ (UTC) နောက်ဆုံးတန်ဖိုးနှင့် နှိုင်းယှဉ်သည်။
- အုပ်စုတစ်ခု ပျက်လျှင် ယခင်တန်ဖိုးကို ဆက်ထားပြီး (stale=true) ကျန်အုပ်စုများ ဆက်သွားသည်။
"""

import json
from datetime import datetime, timezone

FX_URL = "https://open.er-api.com/v6/latest/USD"
GOLD_URL = "https://api.gold-api.com/price/{}"

# (code, မြန်မာအမည်, decimals)
CURRENCIES = [
    ("USD", "အမေရိကန် ဒေါ်လာ", 0),
    ("EUR", "ယူရို", 0),
    ("GBP", "ဗြိတိသျှ ပေါင်", 0),
    ("SGD", "စင်္ကာပူ ဒေါ်လာ", 0),
    ("THB", "ထိုင်း ဘတ်", 1),
    ("CNY", "တရုတ် ယွမ်", 1),
    ("JPY", "ဂျပန် ယန်း", 1),
    ("INR", "အိန္ဒိယ ရူပီး", 1),
    ("KRW", "ကိုရီးယား ဝမ်", 2),
    ("MYR", "မလေးရှား ရင်းဂစ်", 1),
]
# (symbol, မြန်မာအမည်, decimals)
METALS = [("XAU", "ရွှေ (တစ်အောင်စ)", 2), ("XAG", "ငွေ (တစ်အောင်စ)", 2), ("HG", "ကြေးနီ (တစ်ပေါင်)", 3)]
CRYPTO = [("BTC", "Bitcoin", 0), ("ETH", "Ethereum", 0)]

GRAM_PER_OZ = 31.1034768
NOTE = (
    "ငွေလဲနှုန်းများသည် နိုင်ငံတကာ ရည်ညွှန်းနှုန်း (MMK အတွက် တရားဝင်နှုန်း) ဖြစ်ပြီး "
    "ပြည်တွင်း ဈေးကွက်ဈေးနှင့် ကွာနိုင်သည်။ ရွှေဈေးမှာ ကမ္ဘာ့ဈေး (USD) ဖြစ်ပြီး ပြည်တွင်းရွှေဈေး မဟုတ်ပါ။"
)


def _num(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"number မဟုတ်: {value!r}")
    if not value > 0:
        raise ValueError(f"တန်ဖိုးမမှန်: {value!r}")
    return float(value)


def _fetch_json(fetch, url):
    return json.loads(fetch(url))


def fx_items(fetch):
    data = _fetch_json(fetch, FX_URL)
    rates = data["rates"]
    mmk = _num(rates["MMK"])
    items = []
    for code, name, dec in CURRENCIES:
        value = mmk / _num(rates[code])  # ၁ ယူနစ် = MMK ဘယ်လောက်
        items.append({"id": code, "label": name, "symbol": code, "unit": "MMK", "value": value, "decimals": dec})
    return items


def metal_items(fetch, specs, unit="USD"):
    items = []
    for symbol, name, dec in specs:
        data = _fetch_json(fetch, GOLD_URL.format(symbol))
        items.append({"id": symbol, "label": name, "symbol": symbol, "unit": unit, "value": _num(data["price"]), "decimals": dec})
    return items


def gold_gram_item(gold_items):
    for it in gold_items:
        if it["id"] == "XAU":
            return {
                "id": "XAU-G", "label": "ရွှေ (တစ်ဂရမ်)", "symbol": "XAU", "unit": "USD",
                "value": it["value"] / GRAM_PER_OZ, "decimals": 2,
            }
    return None


def apply_baseline(items, old_items, today):
    """ယခင်နေ့ တန်ဖိုး (prev) ကို ထိန်းပြီး change_pct တွက်သည်။"""
    old = {i["id"]: i for i in old_items or [] if isinstance(i, dict) and "id" in i}
    for it in items:
        o = old.get(it["id"])
        if o and o.get("day") == today and o.get("prev"):
            prev, day = o["prev"], today
        elif o and o.get("value"):
            prev, day = o["value"], today  # နေ့သစ် စသည်: မနေ့ နောက်ဆုံးတန်ဖိုးကို baseline လုပ်
        else:
            prev, day = None, today
        it["day"] = day
        it["prev"] = prev
        it["change_pct"] = round((it["value"] - prev) / prev * 100, 2) if prev else None
    return items


GROUPS = [
    # id, ခေါင်းစဉ်, builder
    ("fx", "ငွေလဲလှယ်နှုန်း (၁ ယူနစ် = MMK)"),
    ("gold", "ရွှေ၊ ငွေ၊ သတ္ထု (USD)"),
    ("crypto", "Crypto (USD)"),
]


def build_market(fetch, existing=None, now=None, log=print):
    """market.json အတွက် dict ပြန်ပေးသည်။ အားလုံးပျက်လျှင် None။"""
    now = now or datetime.now(timezone.utc)
    today = now.strftime("%Y-%m-%d")
    old_groups = {g.get("id"): g for g in (existing or {}).get("groups", []) if isinstance(g, dict)}
    groups, ok = [], 0

    def make(gid):
        if gid == "fx":
            return fx_items(fetch)
        if gid == "gold":
            items = metal_items(fetch, METALS)
            gram = gold_gram_item(items)
            if gram:
                items.insert(1, gram)
            return items
        return metal_items(fetch, CRYPTO)

    for gid, title in GROUPS:
        old = old_groups.get(gid)
        try:
            items = apply_baseline(make(gid), old.get("items") if old else None, today)
            groups.append({"id": gid, "title": title, "stale": False, "items": items})
            ok += 1
            log(f"[market-ok]   {gid}: {len(items)} items")
        except Exception as err:
            log(f"[market-fail] {gid}: {type(err).__name__}: {err}")
            if old:
                groups.append({**old, "stale": True})
    if not ok:
        return None
    return {"updated": now.strftime("%Y-%m-%dT%H:%M:%SZ"), "note": NOTE, "groups": groups}


def same_values(a, b):
    """updated မပါဘဲ တန်ဖိုးတူ/မတူ နှိုင်းယှဉ် (မလိုအပ်သော commit ရှောင်ရန်)။"""
    strip = lambda d: json.dumps((d or {}).get("groups"), sort_keys=True)
    return strip(a) == strip(b)

# သတင်း Backend (GitHub Actions + Gemini)

၁၅ မိနစ်တစ်ခါ RSS မှ သတင်းယူ → Gemini ဖြင့် မြန်မာလို ဘာသာပြန် → `docs/news.json` ထုတ်ပေးသည်။
Godot app က GitHub Pages ပေါ်က ဒီဖိုင်ကို ဖတ်သည်။

## တပ်ဆင်ပုံ (တစ်ကြိမ်သာ)

1. GitHub မှာ **public** repo အသစ်ဆောက်ပြီး ဒီ folder တစ်ခုလုံးကို တင်ပါ။
2. Gemini API key ယူပါ: https://aistudio.google.com/apikey (အခမဲ့ tier ရှိသည်)။
3. Repo → **Settings → Secrets and variables → Actions → New repository secret**
   - Name: `GEMINI_API_KEY`  Value: သင့် key
4. (လိုလျှင်) **Variables** tab တွင် `GEMINI_MODEL` ထည့်ပါ။ မထည့်လျှင် `gemini-3.5-flash-lite` ကို သုံးမည်။
   Model နာမည်များ ပြောင်းတတ်သဖြင့် AI Studio တွင် လက်ရှိ အခမဲ့ရသော model ကို စစ်ပါ။
5. Repo → **Settings → Pages** → Source: *Deploy from a branch* → Branch: `main`, folder: `/docs`
6. Repo → **Actions → Update news → Run workflow** ကို တစ်ခါ နှိပ်ပြီး စမ်းပါ။
7. ပြီးလျှင် `https://သင့်နာမည်.github.io/repo-နာမည်/news.json` ကို browser မှာ ဖွင့်ကြည့်ပါ။
8. ထို URL ကို Godot project ၏ `scripts/news_client.gd` ထဲ `REMOTE_URL` တွင် ထည့်ပါ။

## Feed စစ်ချင်လျှင်

Actions မှာ Run workflow မလုပ်ခင် ကိုယ့်ကွန်ပျူတာမှာ စစ်လို့ရသည်:

    python backend/fetch_translate.py --check

Feed တစ်ခုချင်း OK/FAIL ပြမည်။ FAIL ဖြစ်သော feed ကို `backend/feeds.json` မှ ပြင်/ဖယ်ပါ။
(feed တစ်ခုပျက်လည်း ကျန်တာ ဆက်အလုပ်လုပ်မည်။)

## Feed ထည့်/ဖယ်ရန်

`backend/feeds.json` ကို ပြင်ပါ။ `category` က `world`, `tech`, `science` တစ်ခု ဖြစ်ရမည်
(app ထဲမှာ နောက်မှ tab ခွဲပြရန် သုံးနိုင်သည်)။

## ကန့်သတ်ချက်များ

- run တစ်ခါလျှင် သတင်းအသစ် အများဆုံး ၄၀ ပုဒ်ကို ဘာသာပြန်သည်။ Quota ပြည့်လျှင် ရပ်ပြီး နောက် run တွင် ဆက်သည်။
- ရက် ၃ ရက်ထက် ဟောင်းသော သတင်းကို မယူပါ။ `news.json` တွင် နောက်ဆုံး ၃၀၀ ပုဒ်ပဲ ထားသည်။
- သတင်းအသစ် မရှိလျှင် ဖိုင်ကို မပြောင်းပါ (commit မများစေရန်)။
- Repo ၌ ၆၀ ရက်ကြာ activity မရှိလျှင် GitHub က schedule ကို ရပ်တတ်သည်။ ရပ်သွားလျှင် Actions tab မှ ပြန်ဖွင့်ပါ။

## စမ်းသပ်ချက်

`python backend/test_offline.py` ဖြင့် အင်တာနက်၊ key မလိုဘဲ parse/merge logic ကို စစ်နိုင်သည်။

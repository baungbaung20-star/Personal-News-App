# News For Myanmar — N4M2 (Godot 4.7)

AI ဘာသာပြန်ထားသော သတင်းခေါင်းစဉ်နှင့် အကျဉ်းချုပ်များကို ဖတ်ရန် Godot app။

## ဖွင့်ပုံ

1. Godot 4.4 (သို့) အထက်ဖြင့် `project.godot` ကို Import လုပ်ပါ။
2. Play (F5) နှိပ်ပါ။ အစပိုင်းတွင် `data/news.json` ထဲက mock သတင်း ၆ ပုဒ်ကို ပြပါမည်။

## မြန်မာဖောင့်

1. Noto Sans Myanmar (Regular) `.ttf` ကို download လုပ်ပါ (Google Fonts, OFL လိုင်စင်)။
2. `fonts/NotoSansMyanmar-Regular.ttf` အမည်ဖြင့် ထည့်ပါ။
3. ဖောင့်မရှိလျှင် ဖုန်း၏ system font ကို သုံးပါမည်။ ဖုန်းအများစုတွင် Unicode မြန်မာဖောင့် ပါပါသည်။

## Backend နှင့် ချိတ်ရန်

`scripts/news_client.gd` ထိပ်ရှိ `REMOTE_URL` ထဲသို့ GitHub Pages ပေါ်က `news.json` URL ကို ထည့်ပါ။
- အင်တာနက်မှ ရလျှင် ယူပြီး `user://news_cache.json` တွင် သိမ်းထားပါမည်။
- မရလျှင် cache၊ cache မရှိလျှင် mock data ကို ပြပါမည်။

## `news.json` ပုံစံ

```json
{
  "updated": "2026-12-07T06:30:00Z",
  "articles": [
    {
      "id": "bbc-abc123",
      "source": "BBC News",
      "title_en": "...",
      "title_my": "...",
      "summary_my": "...",
      "url": "https://...",
      "published": "2026-12-07T05:10:00Z"
    }
  ]
}
```
`title_my`, `url` မပါသော ဝင်ထည့်မှုများကို ကျော်ပါမည်။

## Android Export

- Export preset တွင် **Internet** permission ကို ဖွင့်ပါ (မဖွင့်လျှင် အင်တာနက်မှ သတင်းမယူနိုင်ပါ)။
- `package/app_category` ကို **News** (သို့) Productivity ပြောင်းပါ။ Game ထားလျှင် ဖုန်းက game ဟု သတ်မှတ်တတ်ပါသည်။
- `project.godot` တွင် `low_processor_mode` ဖွင့်ပြီးသားဖြစ်သည်။

## မှတ်ချက်

- မြန်မာစာ စာကြောင်းခွဲ (word wrap) မှန်/မမှန် ဖုန်းပေါ်တွင် စမ်းကြည့်ပါ။ မမှန်လျှင် AI prompt တွင် စကားစုကြားတွင် space ခြားခိုင်းပါ။
- စာရင်းထဲတွင် ဆွဲ scroll လုပ်လျှင် ဖွင့်မသွားစေရန် tap/scroll ကို `TAP_MAX_MOVE` ဖြင့် ခွဲထားသည်။

## Godot 4.7.2 / Menu / ဈေးကွက်

- Project ကို Godot 4.7.2 (GL Compatibility) အတွက် သတ်မှတ်ထားသည်။
- အပေါ်ဆုံး Menu: အားလုံး · ကမ္ဘာ့သတင်း · နည်းပညာ · သိပ္ပံ · အားကစား · စီးပွားရေး · ဈေးကွက် (အရောင်တစ်မျိုးစီ၊ ဘေးသို့ ဆွဲနိုင်)။
  Category အသစ်ထည့်လိုလျှင် `scripts/categories.gd` တစ်ဖိုင်တည်းတွင် ထည့်ပါ။
- "ဈေးကွက်" tab: `market.json` (ငွေလဲနှုန်း MMK၊ ရွှေ/ငွေ၊ Bitcoin/Ethereum) ကို ပြသည်။
- မြန်မာစာ ပိုမှန်စေရန် `fonts/NotoSansMyanmar-Regular.ttf` ကို ထည့်ထားလျှင် ဖုန်းမရွေး တူညီစွာ ပြသည် (ဖိုင်မရှိလျှင် system font သုံး)။


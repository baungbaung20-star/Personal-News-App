package com.mmnews.reader;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.Locale;
import java.util.TimeZone;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Alarm ထွက်တိုင်း news.json ကို ယူပြီး ယခင်က မမြင်ဖူးသေးသော သတင်း (id) ရှိမရှိ စစ်တယ်။
 * ရှိရင် Notification ပြတယ်။ ပြီးရင် နောက် alarm ကို ချိန်တယ်။
 * goAsync() က ~10 စက္ကန့်ပဲ ပေးတာမို့ network timeout ကို တိုတိုထားတယ်။
 */
public class NewsReceiver extends BroadcastReceiver {
	static final String NEWS_URL = "https://baungbaung20-star.github.io/Personal-News-App/news.json";
	static final String CHANNEL_ID = "news";
	private static final String KEY_SEEN = "seen_ids";
	static final String KEY_REBASELINE = "rebaseline";
	private static final int MAX_SEEN = 500;

	@Override
	public void onReceive(Context context, Intent intent) {
		if (intent == null || !Scheduler.ACTION_TICK.equals(intent.getAction())) {
			return;
		}
		final Context app = context.getApplicationContext();
		final PendingResult pr = goAsync();
		new Thread(new Runnable() {
			@Override
			public void run() {
				try {
					if (Scheduler.isEnabled(app)) {
						check(app);
					}
				} catch (Throwable t) {
					Scheduler.log(app, "error: " + t);
				} finally {
					Scheduler.scheduleNext(app); // အမှားဖြစ်လည်း နောက် alarm ကို အမြဲ ချိန်
					pr.finish();
				}
			}
		}).start();
	}

	private static void check(Context app) throws Exception {
		JSONArray rows = new JSONObject(download()).optJSONArray("articles");
		if (rows == null) {
			Scheduler.log(app, "no articles array");
			return;
		}
		SharedPreferences p = Scheduler.prefs(app);
		String saved = p.getString(KEY_SEEN, null);
		Set<String> seen = new HashSet<>();
		if (saved != null && !saved.isEmpty()) {
			for (String s : saved.split(",")) {
				seen.add(s);
			}
		}
		// ပထမဆုံးအကြိမ် (သို့) ပိတ်ထားပြီး ပြန်ဖွင့်ထားခြင်း: ရှိပြီးသား သတင်းများကို "မြင်ပြီး" သတ်မှတ်ပြီး မပြ
		boolean first = saved == null || p.getBoolean(KEY_REBASELINE, false);

		// အသိပေးမည့် category စာရင်း (ဗလာ = အားလုံး)
		String catCsv = p.getString(Scheduler.KEY_CATEGORIES, "");
		Set<String> wanted = new HashSet<>();
		for (String c : catCsv.split(",")) {
			if (!c.trim().isEmpty()) {
				wanted.add(c.trim());
			}
		}
		SimpleDateFormat iso = new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US);
		iso.setTimeZone(TimeZone.getTimeZone("UTC"));
		String nowIso = iso.format(new Date());

		List<String> fresh = new ArrayList<>();
		StringBuilder all = new StringBuilder();
		int kept = 0;
		for (int i = 0; i < rows.length(); i++) {
			JSONObject a = rows.optJSONObject(i);
			if (a == null) {
				continue;
			}
			String id = a.optString("id", "");
			if (id.isEmpty()) {
				continue;
			}
			if (kept < MAX_SEEN) {
				all.append(kept > 0 ? "," : "").append(id);
				kept++;
			}
			// မမြင်ဖူးသေး + ရက်စွဲအနာဂတ်မဟုတ် (Upcoming မဟုတ်) + ရွေးထားသော category ဖြစ်မှ အသိပေး
			boolean upcoming = a.optString("published", "").compareTo(nowIso) > 0;
			boolean catOk = wanted.isEmpty() || wanted.contains(a.optString("category", ""));
			if (!seen.contains(id) && !upcoming && catOk) {
				fresh.add(a.optString("title_my", "").trim());
			}
		}
		p.edit().putString(KEY_SEEN, all.toString()).putBoolean(KEY_REBASELINE, false).apply();

		if (first) {
			Scheduler.log(app, "baseline " + kept + " articles");
		} else if (!fresh.isEmpty()) {
			show(app, fresh);
			Scheduler.log(app, "notified " + fresh.size());
		} else {
			Scheduler.log(app, "no new (" + kept + ")");
		}
	}

	private static String download() throws Exception {
		HttpURLConnection conn = (HttpURLConnection) new URL(NEWS_URL).openConnection();
		conn.setConnectTimeout(5000);
		conn.setReadTimeout(6000);
		conn.setRequestProperty("Accept", "application/json");
		try {
			if (conn.getResponseCode() != 200) {
				throw new Exception("http " + conn.getResponseCode());
			}
			InputStream in = conn.getInputStream();
			ByteArrayOutputStream out = new ByteArrayOutputStream();
			byte[] buf = new byte[8192];
			int n;
			while ((n = in.read(buf)) > 0) {
				out.write(buf, 0, n);
			}
			return out.toString("UTF-8");
		} finally {
			conn.disconnect();
		}
	}

	private static void show(Context ctx, List<String> titles) {
		StringBuilder big = new StringBuilder();
		for (int i = 0; i < Math.min(3, titles.size()); i++) {
			big.append(i > 0 ? "\n" : "").append("• ").append(titles.get(i));
		}
		// id မတူအောင် (အချိန်စက္ကန့်အခြေပြု) ပေးထားသဖြင့် အရင် notification ကို အစားမထိုး၊ menu မှာ စုပုံကျန်နေမည်
		int uniqueId = 2000 + (int) ((System.currentTimeMillis() / 1000L) % 1_000_000L);
		showRaw(ctx, uniqueId, "သတင်းအသစ် " + titles.size() + " ပုဒ်", big.toString());
	}

	/** Notification တစ်ခု ပြတယ် (စမ်းသပ်တာနဲ့ သတင်းအသစ်ပြတာ နှစ်ခုလုံး သုံး) */
	static void showRaw(Context ctx, int id, String title, String body) {
		NotificationManager nm = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
		if (nm == null) {
			return;
		}
		if (Build.VERSION.SDK_INT >= 26) {
			nm.createNotificationChannel(
					new NotificationChannel(CHANNEL_ID, "News", NotificationManager.IMPORTANCE_DEFAULT));
		}
		Intent launch = ctx.getPackageManager().getLaunchIntentForPackage(ctx.getPackageName());
		Notification.Builder b = Build.VERSION.SDK_INT >= 26
				? new Notification.Builder(ctx, CHANNEL_ID)
				: new Notification.Builder(ctx);
		b.setSmallIcon(android.R.drawable.ic_dialog_info)
				.setContentTitle(title)
				.setContentText(body.split("\n")[0])
				.setStyle(new Notification.BigTextStyle().bigText(body))
				.setAutoCancel(true)
				.setWhen(System.currentTimeMillis());
		if (launch != null) {
			b.setContentIntent(PendingIntent.getActivity(
					ctx, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
		}
		try {
			nm.notify(id, b.build());
		} catch (SecurityException ignored) {
			// POST_NOTIFICATIONS ခွင့်မပြုထားရင် ဘာမှမလုပ်
		}
	}
}

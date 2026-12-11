package com.mmnews.reader;

import android.Manifest;
import android.app.Activity;
import android.app.NotificationManager;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/**
 * GDScript ကနေ ခေါ်တဲ့ တံခါး။
 *   var p = Engine.get_singleton("MMNewsNotify")
 *   p.setEnabled(true) / p.isEnabled() / p.canExactAlarm() / p.getStatus() / p.testNotify()
 */
public class NotifyPlugin extends GodotPlugin {
	private static final int REQ_NOTIFY = 7002;

	public NotifyPlugin(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "MMNewsNotify";
	}

	private void askPermission(Activity a) {
		if (Build.VERSION.SDK_INT >= 33
				&& a.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
			a.requestPermissions(new String[] { Manifest.permission.POST_NOTIFICATIONS }, REQ_NOTIFY);
		}
	}

	@UsedByGodot
	public void setEnabled(boolean on) {
		Activity a = getActivity();
		if (a == null) {
			return;
		}
		boolean was = Scheduler.isEnabled(a);
		Scheduler.setEnabled(a, on);
		if (on && !was) {
			// ပိတ်ထားစဉ်ဝင်ခဲ့သော သတင်းများကို တစ်ပြိုင်နက် မပြစေရန် နောက်စစ်ချိန်တွင် baseline ပြန်မှတ်
			Scheduler.prefs(a).edit().putBoolean(NewsReceiver.KEY_REBASELINE, true).apply();
		}
		if (on) {
			askPermission(a);
			Scheduler.scheduleNext(a);
		} else {
			Scheduler.cancel(a);
		}
	}

	/** csv: "world,sport" ... ဗလာ = အားလုံး */
	@UsedByGodot
	public void setCategories(String csv) {
		Activity a = getActivity();
		if (a != null) {
			Scheduler.prefs(a).edit().putString(Scheduler.KEY_CATEGORIES, csv == null ? "" : csv).apply();
		}
	}

	@UsedByGodot
	public boolean isEnabled() {
		Activity a = getActivity();
		return a != null && Scheduler.isEnabled(a);
	}

	@UsedByGodot
	public boolean canExactAlarm() {
		Activity a = getActivity();
		return a != null && Scheduler.canExact(a);
	}

	@UsedByGodot
	public String getStatus() {
		Activity a = getActivity();
		if (a == null) {
			return "no activity";
		}
		StringBuilder sb = new StringBuilder();
		sb.append("Enabled: ").append(Scheduler.isEnabled(a) ? "yes" : "NO").append('\n');
		boolean permOk = Build.VERSION.SDK_INT < 33
				|| a.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED;
		NotificationManager nm = (NotificationManager) a.getSystemService(Context.NOTIFICATION_SERVICE);
		boolean shown = nm == null || nm.areNotificationsEnabled();
		sb.append("Notification permission: ").append(permOk && shown ? "granted" : "DENIED").append('\n');
		sb.append("Exact alarm: ").append(Scheduler.canExact(a) ? "yes" : "NO").append('\n');
		sb.append("Check every ").append(Scheduler.INTERVAL_MINUTES).append(" min\n");
		long next = Scheduler.prefs(a).getLong("next_ms", 0);
		if (next > 0) {
			sb.append("Next check: ").append(new SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(new Date(next))).append('\n');
		}
		String log = Scheduler.getLog(a);
		sb.append("\nLog (device time):\n").append(log.isEmpty() ? "(empty)" : log);
		return sb.toString();
	}

	private volatile String lastHttpError = "";

	/**
	 * Godot ၏ HTTPRequest သည် မြန်မာ ISP အချို့တွင် (VPN မပါဘဲ) မရသော်လည်း Android ၏ ကိုယ်ပိုင် network
	 * (HttpURLConnection) ဖြင့် ရသဖြင့် ဒေါင်းလုဒ်ကို ဒီနေရာကနေ လုပ်သည်။ ပျက်လျှင် "" ပြန်ပြီး getLastHttpError() တွင် အကြောင်းရင်း။
	 * UI thread ကို မပိတ်စေရန် GDScript ၏ Thread မှ ခေါ်ရမည်။
	 */
	@UsedByGodot
	public String httpGet(String url) {
		if (url == null || !url.startsWith("https://")) {
			lastHttpError = "bad url";
			return "";
		}
		for (int attempt = 1; attempt <= 2; attempt++) {
			HttpURLConnection conn = null;
			try {
				conn = (HttpURLConnection) new URL(url).openConnection();
				conn.setConnectTimeout(15000);
				conn.setReadTimeout(30000);
				conn.setRequestProperty("Accept", "application/json");
				int code = conn.getResponseCode();
				if (code != 200) {
					lastHttpError = "http " + code;
					continue;
				}
				InputStream in = conn.getInputStream();
				ByteArrayOutputStream out = new ByteArrayOutputStream();
				byte[] buf = new byte[16384];
				int n;
				while ((n = in.read(buf)) > 0) {
					out.write(buf, 0, n);
				}
				lastHttpError = "";
				return out.toString("UTF-8");
			} catch (Exception e) {
				lastHttpError = e.getClass().getSimpleName() + ": " + e.getMessage();
			} finally {
				if (conn != null) {
					conn.disconnect();
				}
			}
		}
		return "";
	}

	// ------------------------------------------------------------------ စာမျက်နှာ / Gemini

	private static final String BROWSER_UA = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36";

	private static String readAll(InputStream in, int max) throws Exception {
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		byte[] buf = new byte[16384];
		int n;
		while ((n = in.read(buf)) > 0 && out.size() < max) {
			out.write(buf, 0, n);
		}
		return out.toString("UTF-8");
	}

	/** သတင်းဌာန၏ HTML စာမျက်နှာကို ဆွဲသည် (စာအပြည့်အစုံ ထုတ်ရန်)။ ပျက်လျှင် "" + getLastHttpError()။ GDScript Thread မှ ခေါ်ရမည်။ */
	@UsedByGodot
	public String httpGetPage(String url) {
		if (url == null || !url.startsWith("https://")) {
			lastHttpError = "bad url";
			return "";
		}
		HttpURLConnection conn = null;
		try {
			conn = (HttpURLConnection) new URL(url).openConnection();
			conn.setConnectTimeout(15000);
			conn.setReadTimeout(30000);
			conn.setRequestProperty("User-Agent", BROWSER_UA);
			conn.setRequestProperty("Accept", "text/html,application/xhtml+xml");
			conn.setRequestProperty("Accept-Language", "en");
			int code = conn.getResponseCode();
			if (code != 200) {
				lastHttpError = "page http " + code;
				return "";
			}
			String html = readAll(conn.getInputStream(), 3_000_000);
			lastHttpError = "";
			return html;
		} catch (Exception e) {
			lastHttpError = "page " + e.getClass().getSimpleName() + ": " + e.getMessage();
			return "";
		} finally {
			if (conn != null) {
				conn.disconnect();
			}
		}
	}

	/** Gemini API key ကို Keystore-encrypt လုပ်ပြီး သိမ်းသည်။ */
	@UsedByGodot
	public boolean saveApiKey(String key) {
		Activity a = getActivity();
		String k = key == null ? "" : key.trim();
		return a != null && !k.isEmpty() && SecureStore.save(a, k);
	}

	@UsedByGodot
	public boolean hasApiKey() {
		Activity a = getActivity();
		return a != null && SecureStore.has(a);
	}

	@UsedByGodot
	public void clearApiKey() {
		Activity a = getActivity();
		if (a != null) {
			SecureStore.clear(a);
		}
	}

	/**
	 * Gemini generateContent ကို ခေါ်သည် (key ကို GDScript ထံ မပေး၊ ဒီထဲမှာပဲ decrypt လုပ်သုံးသည်)။
	 * ပျက်လျှင် "" ပြန်ပြီး getLastHttpError() = "http 429: ..." သို့မဟုတ် "net ...: ..."။
	 */
	@UsedByGodot
	public String geminiGenerate(String model, String bodyJson) {
		Activity a = getActivity();
		if (a == null || model == null || !model.matches("[A-Za-z0-9._-]+")) {
			lastHttpError = "bad request";
			return "";
		}
		String key = SecureStore.load(a);
		if (key.isEmpty()) {
			lastHttpError = "nokey";
			return "";
		}
		HttpURLConnection conn = null;
		try {
			conn = (HttpURLConnection) new URL("https://generativelanguage.googleapis.com/v1beta/models/" + model + ":generateContent").openConnection();
			conn.setConnectTimeout(15000);
			conn.setReadTimeout(100000);
			conn.setRequestMethod("POST");
			conn.setDoOutput(true);
			conn.setRequestProperty("Content-Type", "application/json");
			conn.setRequestProperty("x-goog-api-key", key);
			OutputStream os = conn.getOutputStream();
			os.write(bodyJson.getBytes(StandardCharsets.UTF_8));
			os.close();
			int code = conn.getResponseCode();
			if (code != 200) {
				String detail = "";
				try {
					InputStream es = conn.getErrorStream();
					if (es != null) {
						detail = readAll(es, 4000);
					}
				} catch (Exception ignored) {
				}
				lastHttpError = "http " + code + ": " + detail.replace(key, "***");
				return "";
			}
			String out = readAll(conn.getInputStream(), 1_000_000);
			lastHttpError = "";
			return out;
		} catch (Exception e) {
			lastHttpError = "net " + e.getClass().getSimpleName() + ": " + String.valueOf(e.getMessage()).replace(key, "***");
			return "";
		} finally {
			if (conn != null) {
				conn.disconnect();
			}
		}
	}

	@UsedByGodot
	public String getLastHttpError() {
		return lastHttpError;
	}

	@UsedByGodot
	public void testNotify() {
		Activity a = getActivity();
		if (a == null) {
			return;
		}
		askPermission(a);
		NewsReceiver.showRaw(a.getApplicationContext(), 999, "စမ်းသပ် notification", "• သတင်းအသစ်ဝင်လျှင် ဤကဲ့သို့ ပေါ်လာမည်");
	}
}

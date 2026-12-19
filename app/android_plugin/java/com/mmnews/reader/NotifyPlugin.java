package com.mmnews.reader;

import android.Manifest;
import android.app.Activity;
import android.app.NotificationManager;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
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


	// ------------------------------------------------------------------ ပုံပြုလုပ်ခြင်း (Cloudflare) / ပုံသိမ်း / မျှဝေ

	private static boolean allowedSecret(String name) {
		return "cf_token".equals(name) || "pl_token".equals(name) || "together_token".equals(name) || "hf_token".equals(name);
	}

	@UsedByGodot
	public boolean saveSecret(String name, String value) {
		Activity a = getActivity();
		String v = value == null ? "" : value.trim();
		return a != null && allowedSecret(name) && !v.isEmpty() && SecureStore.save(a, name, v);
	}

	@UsedByGodot
	public boolean hasSecret(String name) {
		Activity a = getActivity();
		return a != null && allowedSecret(name) && SecureStore.has(a, name);
	}

	@UsedByGodot
	public void clearSecret(String name) {
		Activity a = getActivity();
		if (a != null && allowedSecret(name)) {
			SecureStore.clear(a, name);
		}
	}

	/**
	 * Cloudflare Workers AI (flux-1-schnell) ဖြင့် ပုံထုတ်ပြီး outPath သို့ ရေးသည်။
	 * Token ကို Keystore ထဲမှ ဒီအတွင်းမှာပဲ ဖတ်သည်။ ပျက်လျှင် false + getLastHttpError()။
	 */
	@UsedByGodot
	public boolean cloudflareImage(String accountId, String prompt, int seed, String outPath) {
		Activity a = getActivity();
		if (a == null || accountId == null || !accountId.matches("[A-Za-z0-9]{8,64}")) {
			lastHttpError = "bad account";
			return false;
		}
		String token = SecureStore.load(a, "cf_token");
		if (token.isEmpty()) {
			lastHttpError = "nokey";
			return false;
		}
		HttpURLConnection conn = null;
		try {
			org.json.JSONObject body = new org.json.JSONObject();
			body.put("prompt", prompt);
			body.put("steps", 6);
			// seed ကို Cloudflare schema က လက်မခံ (400 "/seed not allowed")၊ မပို့ပါ — ပုံအသစ်ကို prompt ၏ အသေးစား ကွဲပြားမှုဖြင့် ရသည်
			conn = (HttpURLConnection) new URL("https://api.cloudflare.com/client/v4/accounts/" + accountId
					+ "/ai/run/@cf/black-forest-labs/flux-1-schnell").openConnection();
			conn.setConnectTimeout(15000);
			conn.setReadTimeout(120000);
			conn.setRequestMethod("POST");
			conn.setDoOutput(true);
			conn.setRequestProperty("Content-Type", "application/json");
			conn.setRequestProperty("Authorization", "Bearer " + token);
			OutputStream os = conn.getOutputStream();
			os.write(body.toString().getBytes(StandardCharsets.UTF_8));
			os.close();
			int code = conn.getResponseCode();
			if (code != 200) {
				String detail = "";
				try {
					InputStream es = conn.getErrorStream();
					if (es != null) {
						detail = readAll(es, 2000);
					}
				} catch (Exception ignored) {
				}
				lastHttpError = "http " + code + ": " + detail.replace(token, "***");
				return false;
			}
			String json = readAll(conn.getInputStream(), 12_000_000);
			org.json.JSONObject root = new org.json.JSONObject(json);
			String b64 = root.getJSONObject("result").getString("image");
			byte[] bytes = android.util.Base64.decode(b64, android.util.Base64.DEFAULT);
			FileOutputStream fos = new FileOutputStream(outPath);
			fos.write(bytes);
			fos.close();
			lastHttpError = "";
			return true;
		} catch (Exception e) {
			lastHttpError = "net " + e.getClass().getSimpleName() + ": " + String.valueOf(e.getMessage()).replace(token, "***");
			return false;
		} finally {
			if (conn != null) {
				conn.disconnect();
			}
		}
	}

	/**
	 * အခမဲ့ အရန် ပုံထုတ်ဆက်သွယ်ရေးများ: provider = "pollinations" | "together" | "huggingface"။
	 * Token (ရှိလျှင်) ကို Keystore ထဲမှ ဒီအတွင်းမှာပဲ ဖတ်သည်။ ပျက်လျှင် false + getLastHttpError()
	 * ("http 429: ..." စသည်)။ ပုံကို outPath သို့ ရေးသည်။
	 */
	@UsedByGodot
	public boolean freeImage(String provider, String prompt, String outPath) {
		Activity a = getActivity();
		if (a == null || provider == null) {
			lastHttpError = "bad provider";
			return false;
		}
		String secretName = "pollinations".equals(provider) ? "pl_token" : ("together".equals(provider) ? "together_token" : "hf_token");
		String token = SecureStore.load(a, secretName);
		if (token == null) {
			token = "";
		}
		if (!"pollinations".equals(provider) && token.isEmpty()) {
			lastHttpError = "nokey";
			return false;
		}
		HttpURLConnection conn = null;
		try {
			byte[] payload = null;
			String urlStr;
			if ("pollinations".equals(provider)) {
				urlStr = "https://image.pollinations.ai/prompt/" + java.net.URLEncoder.encode(prompt, "UTF-8").replace("+", "%20")
						+ "?model=flux&width=1024&height=1024&nologo=true&seed=" + (System.currentTimeMillis() % 1000000);
			} else if ("together".equals(provider)) {
				urlStr = "https://api.together.xyz/v1/images/generations";
				org.json.JSONObject b = new org.json.JSONObject();
				b.put("model", "black-forest-labs/FLUX.1-schnell-Free");
				b.put("prompt", prompt);
				b.put("width", 1024);
				b.put("height", 1024);
				b.put("steps", 4);
				b.put("n", 1);
				b.put("response_format", "b64_json");
				payload = b.toString().getBytes(StandardCharsets.UTF_8);
			} else {
				urlStr = "https://router.huggingface.co/hf-inference/models/black-forest-labs/FLUX.1-schnell";
				org.json.JSONObject b = new org.json.JSONObject();
				b.put("inputs", prompt);
				payload = b.toString().getBytes(StandardCharsets.UTF_8);
			}
			conn = (HttpURLConnection) new URL(urlStr).openConnection();
			conn.setConnectTimeout(15000);
			conn.setReadTimeout(150000);
			conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13) N4M2");
			if (!token.isEmpty()) {
				conn.setRequestProperty("Authorization", "Bearer " + token);
			}
			if (payload != null) {
				conn.setRequestMethod("POST");
				conn.setDoOutput(true);
				conn.setRequestProperty("Content-Type", "application/json");
				OutputStream os = conn.getOutputStream();
				os.write(payload);
				os.close();
			}
			int code = conn.getResponseCode();
			if (code != 200) {
				String detail = "";
				try {
					InputStream es = conn.getErrorStream();
					if (es != null) {
						detail = readAll(es, 600);
					}
				} catch (Exception ignored) {
				}
				lastHttpError = "http " + code + ": " + (token.isEmpty() ? detail : detail.replace(token, "***"));
				return false;
			}
			byte[] bytes;
			if ("together".equals(provider)) {
				org.json.JSONObject root = new org.json.JSONObject(readAll(conn.getInputStream(), 14_000_000));
				bytes = android.util.Base64.decode(root.getJSONArray("data").getJSONObject(0).getString("b64_json"), android.util.Base64.DEFAULT);
			} else {
				String ct = String.valueOf(conn.getContentType());
				if (!ct.startsWith("image/")) {
					lastHttpError = "notimage " + ct;
					return false;
				}
				InputStream in = conn.getInputStream();
				ByteArrayOutputStream bos = new ByteArrayOutputStream();
				byte[] buf = new byte[65536];
				int n;
				while ((n = in.read(buf)) > 0) {
					bos.write(buf, 0, n);
					if (bos.size() > 12_000_000) {
						break;
					}
				}
				bytes = bos.toByteArray();
			}
			if (bytes.length < 2000) {
				lastHttpError = "tiny image";
				return false;
			}
			FileOutputStream fos = new FileOutputStream(outPath);
			fos.write(bytes);
			fos.close();
			lastHttpError = "";
			return true;
		} catch (Exception e) {
			String m = String.valueOf(e.getMessage());
			lastHttpError = "net " + e.getClass().getSimpleName() + ": " + (token.isEmpty() ? m : m.replace(token, "***"));
			return false;
		} finally {
			if (conn != null) {
				conn.disconnect();
			}
		}
	}

	/** PNG ဖိုင်ကို ဖုန်း gallery (Pictures/News4Myanmar) ထဲ သိမ်းသည်။ အောင်မြင်လျှင် content:// uri၊ မအောင်လျှင် "" */
	@UsedByGodot
	public String saveImageToGallery(String filePath, String displayName) {
		Activity a = getActivity();
		if (a == null || android.os.Build.VERSION.SDK_INT < 29) {
			lastHttpError = "gallery unsupported";
			return "";
		}
		try {
			android.content.ContentValues v = new android.content.ContentValues();
			v.put(android.provider.MediaStore.Images.Media.DISPLAY_NAME, displayName);
			v.put(android.provider.MediaStore.Images.Media.MIME_TYPE, "image/png");
			v.put(android.provider.MediaStore.Images.Media.RELATIVE_PATH, "Pictures/News4Myanmar");
			v.put(android.provider.MediaStore.Images.Media.IS_PENDING, 1);
			android.net.Uri uri = a.getContentResolver().insert(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v);
			if (uri == null) {
				lastHttpError = "insert failed";
				return "";
			}
			OutputStream os = a.getContentResolver().openOutputStream(uri);
			InputStream in = new FileInputStream(new File(filePath));
			byte[] buf = new byte[65536];
			int n;
			while ((n = in.read(buf)) > 0) {
				os.write(buf, 0, n);
			}
			in.close();
			os.close();
			v.clear();
			v.put(android.provider.MediaStore.Images.Media.IS_PENDING, 0);
			a.getContentResolver().update(uri, v, null, null);
			lastHttpError = "";
			return uri.toString();
		} catch (Exception e) {
			lastHttpError = "save " + e.getClass().getSimpleName() + ": " + e.getMessage();
			return "";
		}
	}

	/** gallery ထဲ သိမ်းပြီးသား ပုံ (content uri) ကို Facebook စသော app များသို့ မျှဝေသည် (Android share sheet)။ */
	@UsedByGodot
	public boolean shareImage(String uriString, String text) {
		final Activity a = getActivity();
		if (a == null || uriString == null || !uriString.startsWith("content://")) {
			return false;
		}
		try {
			final android.content.Intent send = new android.content.Intent(android.content.Intent.ACTION_SEND);
			send.setType("image/png");
			send.putExtra(android.content.Intent.EXTRA_STREAM, android.net.Uri.parse(uriString));
			if (text != null && !text.isEmpty()) {
				send.putExtra(android.content.Intent.EXTRA_TEXT, text);
			}
			send.addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION);
			a.runOnUiThread(new Runnable() {
				@Override
				public void run() {
					a.startActivity(android.content.Intent.createChooser(send, null));
				}
			});
			return true;
		} catch (Exception e) {
			lastHttpError = "share " + e.getClass().getSimpleName();
			return false;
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

package com.mmnews.reader;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/** alarm တစ်ခုချင်း ချိန်တယ်။ ထွက်ပြီးတိုင်း နောက်တစ်ခု ထပ်ချိန်တယ် (chain)။ */
final class Scheduler {
	static final String PREFS = "mmnews_notify";
	static final String KEY_ENABLED = "enabled";
	static final String KEY_CATEGORIES = "categories";
	static final String ACTION_TICK = "com.mmnews.reader.TICK";

	/** သတင်းအသစ် စစ်မည့် ကြားကာလ (မိနစ်) */
	static final int INTERVAL_MINUTES = 15;

	private Scheduler() {}

	static boolean isEnabled(Context c) {
		return prefs(c).getBoolean(KEY_ENABLED, true);
	}

	static void setEnabled(Context c, boolean on) {
		prefs(c).edit().putBoolean(KEY_ENABLED, on).apply();
	}

	static SharedPreferences prefs(Context c) {
		return c.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
	}

	static boolean canExact(Context c) {
		if (Build.VERSION.SDK_INT < 31) {
			return true;
		}
		AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
		return am != null && am.canScheduleExactAlarms();
	}

	/** နောက် INTERVAL_MINUTES မိနစ်အကြာ alarm ချိန်တယ် (အရင်ရှိသော alarm ကို အစားထိုး)။ */
	static void scheduleNext(Context c) {
		if (!isEnabled(c)) {
			return;
		}
		AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
		if (am == null) {
			return;
		}
		long at = System.currentTimeMillis() + INTERVAL_MINUTES * 60_000L;
		PendingIntent pi = pending(c);
		prefs(c).edit().putLong("next_ms", at).apply();
		try {
			if (canExact(c)) {
				am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
			} else {
				am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
			}
		} catch (SecurityException e) {
			am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
		}
	}

	static void cancel(Context c) {
		AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
		if (am != null) {
			am.cancel(pending(c));
		}
	}

	/** နောက်ဆုံး ၁၂ ကြောင်း log သိမ်းတယ် (status ထဲမှာ ပြမယ်) */
	static void log(Context c, String msg) {
		SharedPreferences p = prefs(c);
		String old = p.getString("log", "");
		String[] parts = old.isEmpty() ? new String[0] : old.split("\n");
		StringBuilder sb = new StringBuilder();
		for (int i = Math.max(0, parts.length - 11); i < parts.length; i++) {
			sb.append(parts[i]).append('\n');
		}
		sb.append(new SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(new Date())).append(' ').append(msg);
		p.edit().putString("log", sb.toString()).apply();
	}

	static String getLog(Context c) {
		return prefs(c).getString("log", "");
	}

	// requestCode တူရင် အရင် alarm ကို အစားထိုးတာမို့ တစ်ချိန်မှာ alarm တစ်ခုပဲ ရှိမယ်
	private static PendingIntent pending(Context c) {
		Intent i = new Intent(c, NewsReceiver.class);
		i.setAction(ACTION_TICK);
		int flags = PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
		return PendingIntent.getBroadcast(c, 4343, i, flags);
	}
}

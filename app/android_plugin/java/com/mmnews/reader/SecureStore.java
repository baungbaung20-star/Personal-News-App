package com.mmnews.reader;

import android.content.Context;
import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/**
 * Gemini API key ကို Android Keystore (hardware ပါလျှင် hardware ထဲက) AES-256-GCM key ဖြင့် encrypt လုပ်ပြီး သိမ်းသည်။
 * Encryption key သည် ဖုန်းအပြင် ထုတ်၍မရ၊ ဤ app သာ decrypt လုပ်နိုင်သည်။ Plain-text key ကို ဖိုင်ထဲ မသိမ်းပါ။
 */
final class SecureStore {
	private static final String ALIAS = "mm_gemini_key_v1";
	private static final String PREFS = "mm_secure";
	private static final String KEY_CT = "gemini_ct";  // အရင် version နှင့် တွဲသုံးနိုင်ရန် "gemini" ၏ prefs key ကို မပြောင်း

	private SecureStore() {
	}

	private static SecretKey secretKey() throws Exception {
		KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
		ks.load(null);
		if (!ks.containsAlias(ALIAS)) {
			KeyGenerator kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
			kg.init(new KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
					.setBlockModes(KeyProperties.BLOCK_MODE_GCM)
					.setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
					.setKeySize(256)
					.build());
			return kg.generateKey();
		}
		return (SecretKey) ks.getKey(ALIAS, null);
	}

	private static SharedPreferences prefs(Context c) {
		return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
	}

	/** secret တစ်ခုစီ၏ prefs key: "gemini" သည် အရင်အတိုင်း၊ ကျန်သည် "secret_<name>" */
	private static String slot(String name) {
		return "gemini".equals(name) ? KEY_CT : "secret_" + name;
	}

	static boolean save(Context c, String plain) {
		return save(c, "gemini", plain);
	}

	static String load(Context c) {
		return load(c, "gemini");
	}

	static void clear(Context c) {
		clear(c, "gemini");
	}

	static boolean has(Context c) {
		return has(c, "gemini");
	}

	static boolean save(Context c, String name, String plain) {
		try {
			Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
			cipher.init(Cipher.ENCRYPT_MODE, secretKey());
			byte[] iv = cipher.getIV();
			byte[] ct = cipher.doFinal(plain.getBytes(StandardCharsets.UTF_8));
			byte[] all = new byte[1 + iv.length + ct.length];
			all[0] = (byte) iv.length;
			System.arraycopy(iv, 0, all, 1, iv.length);
			System.arraycopy(ct, 0, all, 1 + iv.length, ct.length);
			prefs(c).edit().putString(slot(name), Base64.encodeToString(all, Base64.NO_WRAP)).apply();
			return true;
		} catch (Exception e) {
			return false;
		}
	}

	/** မရှိ / decrypt မရ (ဥပမာ backup မှ ပြန်ထည့်ထားသော ဖုန်းအသစ်) ဆိုလျှင် "" */
	static String load(Context c, String name) {
		String enc = prefs(c).getString(slot(name), "");
		if (enc.isEmpty()) {
			return "";
		}
		try {
			byte[] all = Base64.decode(enc, Base64.NO_WRAP);
			int ivLen = all[0] & 0xff;
			Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
			cipher.init(Cipher.DECRYPT_MODE, secretKey(), new GCMParameterSpec(128, all, 1, ivLen));
			byte[] pt = cipher.doFinal(all, 1 + ivLen, all.length - 1 - ivLen);
			return new String(pt, StandardCharsets.UTF_8);
		} catch (Exception e) {
			return "";
		}
	}

	static void clear(Context c, String name) {
		prefs(c).edit().remove(slot(name)).apply();
	}

	static boolean has(Context c, String name) {
		return !load(c, name).isEmpty();
	}
}

package org.fourlang.translator;

import android.Manifest;
import android.accounts.Account;
import android.accounts.AccountManager;
import android.accounts.AccountManagerCallback;
import android.accounts.AccountManagerFuture;
import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.media.AudioAttributes;
import android.media.AudioDeviceCallback;
import android.media.AudioDeviceInfo;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.speech.RecognizerIntent;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.PermissionRequest;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;

/**
 * 웹 화면(assets/www)을 앱 안에서 그대로 띄운다.
 * 파일을 https://appassets.androidplatform.net/ 주소로 내주어, 브라우저에서와 같은
 * 정상적인 출처(origin)로 번역·사전 서버에 요청하게 한다.
 */
public class MainActivity extends Activity {
    private static final String HOST = "appassets.androidplatform.net";
    private static final String HOME = "https://" + HOST + "/index.html";
    private WebView web;
    private String shared = null;
    private boolean learn = false; // 글을 선택해 "바로 학습"으로 들어왔다
    private boolean lesson = false;              // 아이콘을 길게 눌러 "오늘의 수업"을 골랐으면 수업을 바로 시작한다
    private Ear ear = null;
    private boolean study = false;               // 알림을 눌러 들어왔으면 학습 화면을 연다
    private static final int REQ_SPEECH = 41, REQ_SAVE = 42, REQ_OPEN = 43, REQ_MIC = 44, REQ_NOTIFY = 45, REQ_BT = 46, REQ_FILE = 48;
    private android.webkit.ValueCallback<Uri[]> fileAsk = null;   // 파일 고르기를 기다리는 웹 화면(글·자막·소리 파일)
    private String saveText = null;              // 저장할 곳을 고르는 동안 들고 있는 백업 내용
    private PermissionRequest micAsk = null;     // 마이크 허락을 기다리는 웹 화면의 요청

    private boolean talking = false;             // 실시간 대화 중
    private AudioFocusRequest focus = null;
    private AudioDeviceCallback devs = null;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        if ((getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0) WebView.setWebContentsDebuggingEnabled(true);   // 시험용 빌드에서만
        web = new WebView(this);
        setContentView(web);

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);                    // 찾은 낱말·발음 속도 저장
        s.setMediaPlaybackRequiresUserGesture(false);    // 긴 문장 발음을 끊김 없이 이어서 재생
        s.setTextZoom(100);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        web.setOverScrollMode(WebView.OVER_SCROLL_NEVER);
        web.addJavascriptInterface(new Bridge(), "AndroidApp");
        web.setWebChromeClient(new WebChromeClient() {   // 폴더 이름 입력·삭제 확인 같은 대화상자(prompt/confirm)를 띄우려면 필요
            /** 화면의 <input type="file">: 사용자가 고른 파일 하나만 넘긴다. 저장소 권한은 쓰지 않는다. */
            @Override
            public boolean onShowFileChooser(WebView v, android.webkit.ValueCallback<Uri[]> cb, FileChooserParams p) {
                if (fileAsk != null) fileAsk.onReceiveValue(null);
                fileAsk = cb;
                boolean audio = false;
                for (String a : p.getAcceptTypes()) if (a != null && a.startsWith("audio/")) audio = true;
                try { startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(audio ? "audio/*" : "*/*"), REQ_FILE); }
                catch (Exception e) { fileAsk = null; return false; }
                return true;
            }
            /** 따라 말하기 녹음: 앱 자신의 화면이 마이크만 요청할 때에 한해, 사용자가 기기에서 허락하면 내준다. */
            @Override
            public void onPermissionRequest(final PermissionRequest r) {
                runOnUiThread(new Runnable() {
                    @Override
                    public void run() {
                        String[] w = r.getResources();
                        boolean ok = HOST.equals(r.getOrigin().getHost()) && w.length == 1 && PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(w[0]);
                        if (!ok) { r.deny(); return; }
                        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) { r.grant(w); return; }
                        if (micAsk != null) micAsk.deny();
                        micAsk = r;
                        requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, REQ_MIC);
                    }
                });
            }
        });

        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if (!HOST.equals(u.getHost())) return null;          // 번역·사전 등 외부 요청은 그대로 통과
                String path = u.getPath();
                if (path == null || path.equals("/")) path = "/index.html";
                if (path.contains("..")) return notFound();
                try {
                    InputStream in = getAssets().open("www" + path);
                    WebResourceResponse res = new WebResourceResponse(mime(path), "UTF-8", in);
                    Map<String, String> h = new HashMap<>();
                    h.put("Cache-Control", "no-cache");
                    res.setResponseHeaders(h);
                    return res;
                } catch (Exception e) {
                    return notFound();
                }
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if (HOST.equals(u.getHost())) return false;
                try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception ignored) { }   // 사전 링크 등은 브라우저로
                return true;
            }

            @Override
            public void onPageFinished(WebView v, String url) {
                if (shared != null) { pushShared(); }
                pushStudy();
            }
        });

        takeShared(getIntent());
        if (state != null) web.restoreState(state);
        else web.loadUrl(HOME);
    }

    private static WebResourceResponse notFound() {
        return new WebResourceResponse("text/plain", "UTF-8", 404, "Not Found", new HashMap<String, String>(), null);
    }

    private static String mime(String p) {
        if (p.endsWith(".html")) return "text/html";
        if (p.endsWith(".js")) return "text/javascript";
        if (p.endsWith(".png")) return "image/png";
        if (p.endsWith(".webmanifest") || p.endsWith(".json")) return "application/manifest+json";
        if (p.endsWith(".css")) return "text/css";
        return "application/octet-stream";
    }

    /** 다른 앱에서 "공유"로 넘어온 글을 받아 둔다. */
    private void takeShared(Intent it) {
        if (it != null && it.getBooleanExtra("study", false)) { study = true; it.removeExtra("study"); }
        if (it != null && "org.fourlang.translator.LESSON".equals(it.getAction())) { study = lesson = true; it.setAction(Intent.ACTION_MAIN); }
        if (it != null && Intent.ACTION_SEND.equals(it.getAction())) {
            String t = it.getStringExtra(Intent.EXTRA_TEXT);
            if (t != null && !t.trim().isEmpty()) { shared = t.trim(); learn = it.getBooleanExtra("learn", false); }
        }
    }

    private void pushStudy() {
        if (!study) return;
        web.evaluateJavascript(lesson ? "typeof openLesson === 'function' && (openLesson(), 1)" : "typeof openStudy === 'function' && (openStudy('today'), 1)", new android.webkit.ValueCallback<String>() {
            @Override public void onReceiveValue(String v) { if ("1".equals(v)) study = lesson = false; }
        });
    }

    private void pushShared() {
        String t = shared; shared = null;
        String js = "window.receiveShared && window.receiveShared(" + org.json.JSONObject.quote(t) + ", " + learn + ")"; learn = false;
        web.evaluateJavascript(js, null);
    }

    @Override
    protected void onNewIntent(Intent it) {
        super.onNewIntent(it);
        takeShared(it);
        if (shared != null) pushShared();
        pushStudy();
    }

    /** 음성 입력 화면에서 돌아오면 알아들은 글을 웹 화면에 넘긴다(취소하면 빈 글). */
    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req == REQ_SAVE) { writeBackup(res == RESULT_OK && data != null ? data.getData() : null); return; }
        if (req == REQ_GOOGLE) {
            String n = res == RESULT_OK && data != null ? data.getStringExtra(AccountManager.KEY_ACCOUNT_NAME) : null;
            if (n == null) gaSend(true, "", null, "cancel"); else gaToken(n, "", true);
            return;
        }
        if (req == REQ_FILE) {
            android.webkit.ValueCallback<Uri[]> cb = fileAsk; fileAsk = null;
            if (cb != null) cb.onReceiveValue(res == RESULT_OK && data != null && data.getData() != null ? new Uri[]{data.getData()} : null);
            return;
        }
        if (req == REQ_OPEN) { if (res == RESULT_OK && data != null) readBackup(data.getData()); return; }
        if (req != REQ_SPEECH) return;
        String t = "";
        if (res == RESULT_OK && data != null) {
            ArrayList<String> list = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
            if (list != null && !list.isEmpty() && list.get(0) != null) t = list.get(0);
        }
        web.evaluateJavascript("window.receiveSpeech && window.receiveSpeech(" + org.json.JSONObject.quote(t) + ")", null);
    }

    @Override
    public void onRequestPermissionsResult(int req, String[] names, int[] got) {
        super.onRequestPermissionsResult(req, names, got);
        if (req == REQ_BT) { js("window.btDone && window.btDone()"); return; }
        if (req == REQ_NOTIFY) {
            if (got.length == 0 || got[0] != PackageManager.PERMISSION_GRANTED) web.evaluateJavascript("window.remDenied && window.remDenied()", null);
            return;
        }
        if (req != REQ_MIC || micAsk == null) return;
        PermissionRequest r = micAsk; micAsk = null;
        if (got.length > 0 && got[0] == PackageManager.PERMISSION_GRANTED) r.grant(new String[]{PermissionRequest.RESOURCE_AUDIO_CAPTURE});
        else r.deny();
    }

    /* ── 구글 드라이브: 휴대폰에 로그인된 계정을 고르고 허용하면, 이 앱이 만든 파일만 다룰 수 있는 짧은 열쇠를 받는다. 비밀번호는 이 앱에 오지 않는다 ── */
    private static final int REQ_GOOGLE = 46;
    private static final String GA_TYPE = "com.google", GA_SCOPE = "oauth2:https://www.googleapis.com/auth/drive.file";

    private void gaSend(boolean pick, String acc, String tok, String err) {
        org.json.JSONObject o = new org.json.JSONObject();
        try { o.put("pick", pick); o.put("acc", acc); o.put("tok", tok == null ? "" : tok); o.put("err", err == null ? "" : err); } catch (Exception ignored) { }
        js("window.gaGot && window.gaGot(" + org.json.JSONObject.quote(o.toString()) + ")");
    }

    /** ask: 사용자가 방금 계정을 골랐을 때만 허용 창을 띄운다. 저절로 저장할 때는 창 없이 받고, 안 되면 다시 연결하라고 알린다. */
    private void gaToken(final String acc, String bad, final boolean ask) {
        AccountManager m = AccountManager.get(this);
        if (bad != null && !bad.isEmpty()) m.invalidateAuthToken(GA_TYPE, bad);
        AccountManagerCallback<Bundle> cb = new AccountManagerCallback<Bundle>() {
            @Override
            public void run(AccountManagerFuture<Bundle> f) {
                try {
                    String t = f.getResult().getString(AccountManager.KEY_AUTHTOKEN);
                    gaSend(ask, acc, t, t == null ? "auth" : null);
                } catch (android.accounts.OperationCanceledException e) { gaSend(ask, acc, null, "cancel");
                } catch (java.io.IOException e) { gaSend(ask, acc, null, "net");
                } catch (Exception e) { gaSend(ask, acc, null, String.valueOf(e.getMessage())); }
            }
        };
        try {
            Account a = new Account(acc, GA_TYPE);
            if (ask) m.getAuthToken(a, GA_SCOPE, new Bundle(), this, cb, null);
            else m.getAuthToken(a, GA_SCOPE, new Bundle(), false, cb, null);
        } catch (Exception e) { gaSend(ask, acc, null, "auth"); }   // 계정이 이 기기에서 지워졌거나 볼 수 없게 되었다
    }

    /** 학습 기록 백업을 사용자가 고른 파일에 쓴다. */
    private void writeBackup(Uri u) {
        String t = saveText; saveText = null;
        if (u == null || t == null) return;
        try (OutputStream o = getContentResolver().openOutputStream(u, "wt")) {
            o.write(t.getBytes("UTF-8"));
        } catch (Exception e) {
            android.widget.Toast.makeText(this, String.valueOf(e.getMessage()), android.widget.Toast.LENGTH_LONG).show();
        }
    }

    /** 사용자가 고른 백업 파일을 읽어 웹 화면에 넘긴다(30MB까지). 내용 검사는 웹 화면이 한다. */
    private void readBackup(Uri u) {
        if (u == null) return;
        String t = "-";
        try (InputStream in = getContentResolver().openInputStream(u)) {
            ByteArrayOutputStream b = new ByteArrayOutputStream();
            byte[] buf = new byte[65536]; int n;
            while ((n = in.read(buf)) > 0) { b.write(buf, 0, n); if (b.size() > 30000000) throw new Exception("too big"); }
            t = b.toString("UTF-8");
        } catch (Exception ignored) { t = "-"; }
        web.evaluateJavascript("window.receiveBackup && window.receiveBackup(" + org.json.JSONObject.quote(t) + ")", null);
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        web.saveState(out);
    }

    @Override
    public void onBackPressed() {   // 대화 중이면 멈추고, 회화의 안쪽 화면이면 한 단계 뒤로. 아니면 전처럼 닫는다
        web.evaluateJavascript("window.appBack ? window.appBack() : 0", new android.webkit.ValueCallback<String>() {
            @Override public void onReceiveValue(String v) { if (!"1".equals(v)) { if (web.canGoBack()) web.goBack(); else finish(); } }
        });
    }

    private void js(final String code) {
        runOnUiThread(new Runnable() { @Override public void run() { web.evaluateJavascript(code, null); } });
    }

    /* ── 실시간 대화: 화면이 꺼지지 않게 하고, 전화가 오거나 다른 앱이 소리를 가져가면 멈추며, 이어폰을 꽂거나 빼면 알려 준다 ── */
    private AudioManager am() { return (AudioManager) getSystemService(Context.AUDIO_SERVICE); }

    private boolean btOk() { return Build.VERSION.SDK_INT < 31 || checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED; }

    /** kind 1: 유선·USB 이어폰, 2: 블루투스 이어폰 */
    private boolean hasDevice(int kind) {
        AudioManager a = am(); if (a == null) return false;
        for (AudioDeviceInfo d : a.getDevices(AudioManager.GET_DEVICES_OUTPUTS)) {
            int t = d.getType();
            boolean wired = t == AudioDeviceInfo.TYPE_WIRED_HEADSET || t == AudioDeviceInfo.TYPE_WIRED_HEADPHONES || t == AudioDeviceInfo.TYPE_USB_HEADSET || t == 23 /* 보청기 */;
            boolean bt = t == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || t == 26 /* BLE 이어폰 */;
            if (kind == 1 ? wired : bt) return true;
        }
        return false;
    }

    private boolean earphones() { return hasDevice(1) || (hasDevice(2) && btOk()); }   // 블루투스는 허락이 없으면 소리가 스피커로 나간다

    private final AudioManager.OnAudioFocusChangeListener lost = new AudioManager.OnAudioFocusChangeListener() {
        @Override public void onAudioFocusChange(int c) { if (talking && (c == AudioManager.AUDIOFOCUS_LOSS || c == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)) js("window.talkLost && window.talkLost()"); }
    };

    private void setTalk(boolean on) {
        AudioManager a = am(); if (on == talking || a == null) return; talking = on;
        if (on) {
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            if (Build.VERSION.SDK_INT >= 26) {
                focus = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).setOnAudioFocusChangeListener(lost)
                    .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()).build();
                a.requestAudioFocus(focus);
            } else a.requestAudioFocus(lost, AudioManager.STREAM_VOICE_CALL, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT);
            devs = new AudioDeviceCallback() {
                @Override public void onAudioDevicesAdded(AudioDeviceInfo[] d) { tell(); }
                @Override public void onAudioDevicesRemoved(AudioDeviceInfo[] d) { tell(); }
                private void tell() { if (talking) js("window.talkDev && window.talkDev(" + earphones() + ")"); }
            };
            a.registerAudioDeviceCallback(devs, null);
        } else {
            getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            if (Build.VERSION.SDK_INT >= 26) { if (focus != null) a.abandonAudioFocusRequest(focus); focus = null; } else a.abandonAudioFocus(lost);
            if (devs != null) a.unregisterAudioDeviceCallback(devs); devs = null;
        }
    }

    @Override
    protected void onPause() { super.onPause(); web.onPause(); }

    @Override
    protected void onResume() { super.onResume(); web.onResume(); }

    @Override
    protected void onDestroy() { setTalk(false); if (ear != null) ear.stop(); web.destroy(); super.onDestroy(); }

    /** 웹 화면에서 부르는 기기 기능 */
    private class Bridge {
        /** 실시간 대화의 시작과 끝 */
        @JavascriptInterface
        public void talk(final boolean on) { runOnUiThread(new Runnable() { @Override public void run() { setTalk(on); } }); }

        /** 학습에서 말할 때 기기 안의 음성 인식기에 소리를 함께 보낸다(안드로이드 13부터). 소리는 이 기기 밖으로 나가지 않는다. */
        @JavascriptInterface
        public void earStart(final String id, final String loc) { runOnUiThread(new Runnable() { @Override public void run() { if (ear == null) ear = new Ear(MainActivity.this, web); ear.start(id, loc); } }); }
        @JavascriptInterface
        public void earPcm(String id, String b64) { Ear e = ear; if (e != null) e.push(id, b64); }
        @JavascriptInterface
        public void earEnd(final String id, final boolean drop) { runOnUiThread(new Runnable() { @Override public void run() { if (ear != null) ear.end(id, drop); } }); }
        /** 이 언어를 기기 안에서 알아들을 수 있는지: ok 됨 · get 받으면 됨 · no 안 됨 */
        @JavascriptInterface
        public void earState(final String loc) { runOnUiThread(new Runnable() { @Override public void run() { if (ear == null) ear = new Ear(MainActivity.this, web); ear.state(loc); } }); }
        /** 사용자가 단추를 눌렀을 때만 기기의 인식 자료를 내려받는다. */
        @JavascriptInterface
        public void earGet(final String loc) { runOnUiThread(new Runnable() { @Override public void run() { if (ear != null) ear.get(loc); } }); }

        /** 이 기기에 구글 계정 기능이 있는지 */
        @JavascriptInterface
        public boolean gaHas() {
            for (android.accounts.AuthenticatorDescription d : AccountManager.get(MainActivity.this).getAuthenticatorTypes()) if (GA_TYPE.equals(d.type)) return true;
            return false;
        }
        @JavascriptInterface
        public void gaPick() {
            runOnUiThread(new Runnable() { @Override public void run() {
                try { startActivityForResult(AccountManager.newChooseAccountIntent(null, null, new String[]{GA_TYPE}, null, null, null, null), REQ_GOOGLE); }
                catch (Exception e) { gaSend(true, "", null, "cancel"); }
            } });
        }
        @JavascriptInterface
        public void gaToken(final String acc, final String bad) { runOnUiThread(new Runnable() { @Override public void run() { MainActivity.this.gaToken(acc, bad, false); } }); }

        /** 길게 눌러 떠올랐을 때의 짧은 떨림(기기 설정을 따른다) */
        @JavascriptInterface
        public void tick() { runOnUiThread(new Runnable() { @Override public void run() { web.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS); } }); }

        /** ChatGPT API: 본인 키로 OpenAI에만 직접 묻는다(키는 적어 두지 않는다). 브라우저는 OpenAI의 답을 못 읽을 때가 있다. */
        @JavascriptInterface
        public void oaAsk(final String id, final String key, final String body) {
            new Thread(new Runnable() { @Override public void run() {
                int st = 0; String out = ""; java.net.HttpURLConnection c = null;
                try {
                    c = (java.net.HttpURLConnection) new java.net.URL("https://api.openai.com/v1/responses").openConnection();
                    c.setRequestMethod("POST"); c.setConnectTimeout(20000); c.setReadTimeout(120000); c.setDoOutput(true);
                    c.setRequestProperty("Authorization", "Bearer " + key); c.setRequestProperty("Content-Type", "application/json");
                    java.io.OutputStream o = c.getOutputStream(); o.write(body.getBytes("UTF-8")); o.close();
                    int s = c.getResponseCode(); java.io.InputStream in = s >= 400 ? c.getErrorStream() : c.getInputStream(); java.io.ByteArrayOutputStream b = new java.io.ByteArrayOutputStream();
                    if (in != null) { byte[] k = new byte[16384]; int n; while ((n = in.read(k)) > 0) b.write(k, 0, n); in.close(); }
                    out = b.toString("UTF-8"); st = s;
                } catch (Exception e) { st = 0; } finally { if (c != null) c.disconnect(); }
                final String js = "window.oaGot && oaGot(" + org.json.JSONObject.quote(id) + ", " + st + ", " + org.json.JSONObject.quote(out) + ")";
                runOnUiThread(new Runnable() { @Override public void run() { if (web != null) web.evaluateJavascript(js, null); } });
            } }).start();
        }

        @JavascriptInterface
        public boolean headset() { return earphones(); }

        /** 블루투스 이어폰이 연결되어 있는데 허락이 없으면 묻는다. 물었으면 true(끝나면 btDone을 부른다). 한 번 거절하면 다시 묻지 않는다. */
        @JavascriptInterface
        public boolean btAsk() {
            if (btOk() || !hasDevice(2) || getPreferences(MODE_PRIVATE).getBoolean("btAsked", false)) return false;
            getPreferences(MODE_PRIVATE).edit().putBoolean("btAsked", true).apply();
            runOnUiThread(new Runnable() { @Override public void run() { requestPermissions(new String[]{Manifest.permission.BLUETOOTH_CONNECT}, REQ_BT); } });
            return true;
        }

        @JavascriptInterface
        public void copy(String text) {
            ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
            if (cm != null) cm.setPrimaryClip(ClipData.newPlainText("translation", text));
        }

        /** 학습 기록 백업: 저장할 곳을 고르는 화면을 띄운다. */
        @JavascriptInterface
        public void save(final String name, final String text) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    saveText = text;
                    pick(new Intent(Intent.ACTION_CREATE_DOCUMENT).setType(name.endsWith(".txt") ? "text/plain" : name.endsWith(".csv") ? "text/csv" : "application/json").putExtra(Intent.EXTRA_TITLE, name), REQ_SAVE);
                }
            });
        }

        /** 백업 파일을 고르는 화면을 띄운다. 기기마다 .json의 종류 이름이 달라 모든 파일을 보여 준다. */
        @JavascriptInterface
        public void open() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() { pick(new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), REQ_OPEN); }
            });
        }

        /** 하루 알림: 알림 시각과 날짜별 복습 개수를 받아 둔다. 세는 일은 웹 화면이 하고, 여기서는 정한 시각에 띄우기만 한다. */
        @JavascriptInterface
        public void remind(String json) { Reminder.save(MainActivity.this, json); }

        /** 알림 시각을 골랐을 때 알림 허락을 묻는다(안드로이드 13부터). */
        @JavascriptInterface
        public void remindAsk() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    if (android.os.Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
                        requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQ_NOTIFY);
                    else if (!Reminder.allowed(MainActivity.this)) web.evaluateJavascript("window.remDenied && window.remDenied()", null);
                }
            });
        }

        private void pick(Intent it, int req) {
            try { startActivityForResult(it.addCategory(Intent.CATEGORY_OPENABLE), req); }
            catch (Exception e) { android.widget.Toast.makeText(MainActivity.this, String.valueOf(e.getMessage()), android.widget.Toast.LENGTH_LONG).show(); }
        }

        /** 기기의 음성 입력 화면을 띄운다. lang은 "ko-KR", "en-US" 같은 언어 코드. */
        @JavascriptInterface
        public void listen(final String lang) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        Intent it = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
                        it.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
                        if (lang != null && !lang.isEmpty()) {
                            it.putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang);                 // "ko-KR"처럼 지역까지 붙은 코드
                            it.putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, lang);
                            it.putExtra("android.speech.extra.ONLY_RETURN_LANGUAGE_PREFERENCE", lang);
                        }
                        it.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1);
                        // 말이 잠깐 끊겨도 바로 끝내지 않도록 기다리는 시간을 늘린다(기기에 따라 무시될 수 있음)
                        it.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2500L);
                        it.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 2500L);
                        startActivityForResult(it, REQ_SPEECH);
                    } catch (Exception e) {
                        web.evaluateJavascript("window.speechError && window.speechError('none')", null);
                    }
                }
            });
        }
    }
}

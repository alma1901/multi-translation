package org.fourlang.translator;

import android.Manifest;
import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.speech.RecognizerIntent;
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
    private boolean study = false;               // 알림을 눌러 들어왔으면 학습 화면을 연다
    private static final int REQ_SPEECH = 41, REQ_SAVE = 42, REQ_OPEN = 43, REQ_MIC = 44, REQ_NOTIFY = 45;
    private String saveText = null;              // 저장할 곳을 고르는 동안 들고 있는 백업 내용
    private PermissionRequest micAsk = null;     // 마이크 허락을 기다리는 웹 화면의 요청

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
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
        if (it != null && Intent.ACTION_SEND.equals(it.getAction())) {
            String t = it.getStringExtra(Intent.EXTRA_TEXT);
            if (t != null && !t.trim().isEmpty()) shared = t.trim();
        }
    }

    private void pushStudy() {
        if (!study) return;
        web.evaluateJavascript("typeof openStudy === 'function' && (openStudy('today'), 1)", new android.webkit.ValueCallback<String>() {
            @Override public void onReceiveValue(String v) { if ("1".equals(v)) study = false; }
        });
    }

    private void pushShared() {
        String t = shared; shared = null;
        String js = "window.receiveShared && window.receiveShared(" + org.json.JSONObject.quote(t) + ")";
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
        if (req == REQ_NOTIFY) {
            if (got.length == 0 || got[0] != PackageManager.PERMISSION_GRANTED) web.evaluateJavascript("window.remDenied && window.remDenied()", null);
            return;
        }
        if (req != REQ_MIC || micAsk == null) return;
        PermissionRequest r = micAsk; micAsk = null;
        if (got.length > 0 && got[0] == PackageManager.PERMISSION_GRANTED) r.grant(new String[]{PermissionRequest.RESOURCE_AUDIO_CAPTURE});
        else r.deny();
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
    public void onBackPressed() {
        if (web.canGoBack()) web.goBack(); else super.onBackPressed();
    }

    @Override
    protected void onPause() { super.onPause(); web.onPause(); }

    @Override
    protected void onResume() { super.onResume(); web.onResume(); }

    @Override
    protected void onDestroy() { web.destroy(); super.onDestroy(); }

    /** 웹 화면에서 부르는 기기 기능 */
    private class Bridge {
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
                    pick(new Intent(Intent.ACTION_CREATE_DOCUMENT).setType("application/json").putExtra(Intent.EXTRA_TITLE, name), REQ_SAVE);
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

package org.fourlang.translator;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.speech.RecognizerIntent;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.InputStream;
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
    private static final int REQ_SPEECH = 41;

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
        web.setWebChromeClient(new WebChromeClient());   // 폴더 이름 입력·삭제 확인 같은 대화상자(prompt/confirm)를 띄우려면 필요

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
        if (it != null && Intent.ACTION_SEND.equals(it.getAction())) {
            String t = it.getStringExtra(Intent.EXTRA_TEXT);
            if (t != null && !t.trim().isEmpty()) shared = t.trim();
        }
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
    }

    /** 음성 입력 화면에서 돌아오면 알아들은 글을 웹 화면에 넘긴다(취소하면 빈 글). */
    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req != REQ_SPEECH) return;
        String t = "";
        if (res == RESULT_OK && data != null) {
            ArrayList<String> list = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
            if (list != null && !list.isEmpty() && list.get(0) != null) t = list.get(0);
        }
        web.evaluateJavascript("window.receiveSpeech && window.receiveSpeech(" + org.json.JSONObject.quote(t) + ")", null);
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

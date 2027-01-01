package org.fourlang.translator;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Intent;
import android.media.AudioFormat;
import android.os.Build;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.speech.RecognitionListener;
import android.speech.RecognitionSupport;
import android.speech.RecognitionSupportCallback;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.util.Base64;
import android.webkit.WebView;

import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * 웹 화면이 녹음하는 소리를 기기 안의 음성 인식기에 흘려보내고, 들은 글을 돌려준다.
 * 마이크는 웹 화면만 쓴다. 기기 안 인식기가 없거나 그 언어가 없으면 쓰지 않는다(그때는 지금까지처럼 AI가 듣는다).
 */
@SuppressLint("NewApi")
class Ear {
    private final Activity act;
    private final WebView web;
    private final ExecutorService io = Executors.newSingleThreadExecutor();
    private SpeechRecognizer rec = null;
    private volatile OutputStream out = null;
    private volatile String id = "";

    Ear(Activity a, WebView w) { act = a; web = w; }

    private boolean can() { return Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(act); }

    private static Intent ask(String loc) {
        return new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, loc);
    }

    private void js(String s) { web.evaluateJavascript(s, null); }
    private static String q(String t) { return org.json.JSONObject.quote(t); }
    private void text(String i, Bundle b, boolean fin) {
        ArrayList<String> l = b == null ? null : b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
        if (l != null && !l.isEmpty() && l.get(0) != null || fin) js("window.earText && earText(" + q(i) + "," + q(l == null || l.isEmpty() || l.get(0) == null ? "" : l.get(0)) + "," + fin + ")");
    }

    void start(final String i, String loc) {
        stop();
        if (!can()) { js("window.earFail && earFail(" + q(i) + ",'',true)"); return; }
        try {
            ParcelFileDescriptor[] p = ParcelFileDescriptor.createPipe();
            out = new ParcelFileDescriptor.AutoCloseOutputStream(p[1]); id = i;
            rec = SpeechRecognizer.createOnDeviceSpeechRecognizer(act);
            rec.setRecognitionListener(new RecognitionListener() {
                @Override public void onReadyForSpeech(Bundle b) { }
                @Override public void onBeginningOfSpeech() { }
                @Override public void onRmsChanged(float v) { }
                @Override public void onBufferReceived(byte[] b) { }
                @Override public void onEndOfSpeech() { }
                @Override public void onEvent(int t, Bundle b) { }
                @Override public void onPartialResults(Bundle b) { if (i.equals(id)) text(i, b, false); }
                @Override public void onResults(Bundle b) { if (i.equals(id)) { text(i, b, true); stop(); } }
                @Override public void onError(int e) {
                    if (!i.equals(id)) return;
                    boolean stay = e != SpeechRecognizer.ERROR_NO_MATCH && e != SpeechRecognizer.ERROR_SPEECH_TIMEOUT && e != SpeechRecognizer.ERROR_RECOGNIZER_BUSY && e != SpeechRecognizer.ERROR_CLIENT;
                    js("window.earFail && earFail(" + q(i) + ",''," + stay + ")"); stop();
                }
            });
            rec.startListening(ask(loc).putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, p[0])
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, 16000));
        } catch (Exception e) { js("window.earFail && earFail(" + q(i) + ",'',true)"); stop(); }
    }

    void push(final String i, final String b64) {
        final OutputStream o = out;
        if (o == null || !i.equals(id)) return;
        io.execute(new Runnable() { @Override public void run() { try { o.write(Base64.decode(b64, Base64.DEFAULT)); o.flush(); } catch (Exception ignored) { } } });
    }

    void end(String i, boolean drop) {
        if (!i.equals(id)) return;
        if (drop) { stop(); return; }
        shut();
        try { if (rec != null) rec.stopListening(); } catch (Exception ignored) { }
    }

    private void shut() {
        final OutputStream o = out; out = null;
        if (o != null) io.execute(new Runnable() { @Override public void run() { try { o.close(); } catch (Exception ignored) { } } });
    }

    void stop() {
        id = ""; shut(); SpeechRecognizer r = rec; rec = null;
        if (r != null) try { r.cancel(); r.destroy(); } catch (Exception ignored) { }
    }

    private void tell(String loc, String st) { js("window.earState && earState(" + q(loc) + "," + q(st) + ")"); }
    private static boolean has(List<String> l, String loc) {
        String b = loc.split("-")[0];
        for (String x : l) if (x != null && x.replace('_', '-').split("-")[0].equalsIgnoreCase(b)) return true;
        return false;
    }

    void state(final String loc) {
        if (!can()) { tell(loc, "no"); return; }
        try {
            final SpeechRecognizer r = SpeechRecognizer.createOnDeviceSpeechRecognizer(act);
            r.checkRecognitionSupport(ask(loc), act.getMainExecutor(), new RecognitionSupportCallback() {
                @Override public void onSupportResult(RecognitionSupport s) {
                    tell(loc, has(s.getInstalledOnDeviceLanguages(), loc) ? "ok" : has(s.getSupportedOnDeviceLanguages(), loc) || has(s.getPendingOnDeviceLanguages(), loc) ? "get" : "no");
                    try { r.destroy(); } catch (Exception ignored) { }
                }
                @Override public void onError(int e) { tell(loc, "no"); try { r.destroy(); } catch (Exception ignored) { } }
            });
        } catch (Exception e) { tell(loc, "no"); }
    }

    void get(String loc) {
        if (!can()) return;
        try { SpeechRecognizer r = SpeechRecognizer.createOnDeviceSpeechRecognizer(act); r.triggerModelDownload(ask(loc)); } catch (Exception ignored) { }
    }
}

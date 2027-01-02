package org.fourlang.translator;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;

/** 다른 앱에서 글을 선택했을 때 나오는 메뉴("번역", "바로 학습")를 받아 이미 열린 본 화면으로 넘긴다. 화면은 없다. */
public class TextPick extends Activity {
    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Intent it = getIntent();
        CharSequence t = it == null ? null : it.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT);
        if (t != null && t.toString().trim().length() > 0) {
            boolean learn = it.getComponent() != null && it.getComponent().getClassName().endsWith("PickStudy");
            startActivity(new Intent(this, MainActivity.class).setAction(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, t.toString()).putExtra("learn", learn)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP));
        }
        finish();
    }
}

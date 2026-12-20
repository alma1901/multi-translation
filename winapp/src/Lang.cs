using System;
using System.Drawing;

namespace MultiTran
{
    // 화면 언어: 전체 화면(또는 알림 영역 메뉴)에서 고른 언어를 따른다. 처음에는 영어. 문구 표는 Strings.cs(자동 생성)
    static partial class L
    {
        public static string Cur
        {
            get { var u = Prefs.Get("uiLang", ""); return Array.IndexOf(Langs, u) >= 0 ? u : "en"; }
        }
        public static bool Saved => Array.IndexOf(Langs, Prefs.Get("uiLang", "")) >= 0;
        public static string T(string k, params object[] a)
        {
            if (!S.TryGetValue(k, out var v)) return k;
            int i = Math.Max(0, Array.IndexOf(Langs, Cur));
            var s = i < v.Length && !string.IsNullOrEmpty(v[i]) ? v[i] : v[0];
            for (int n = 0; n < a.Length; n++) s = s.Replace("{" + n + "}", Convert.ToString(a[n]));
            return s;
        }
        // 한국어는 맑은 고딕, 그 밖에는 Windows 기본 글꼴(중국어·일본어 글자는 Windows가 알맞은 글꼴로 채운다)
        public static Font UiFont(float size = 9F) => Cur == "ko" ? new Font("Malgun Gothic", size) : new Font(SystemFonts.MessageBoxFont.FontFamily, size);
        public static string FontName => Cur == "ko" ? "Malgun Gothic" : Cur == "ja" ? "Yu Gothic UI" : Cur == "zh" ? "Microsoft YaHei UI" : Cur == "zh-TW" ? "Microsoft JhengHei UI" : "Segoe UI";
    }
}

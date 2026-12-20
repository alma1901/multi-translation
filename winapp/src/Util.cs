using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace MultiTran
{
    // 설정: %APPDATA%\Multi_Tran\settings.txt (한 줄에 이름=값)
    static class Prefs
    {
        public static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Multi_Tran");
        static readonly string FilePath = Path.Combine(Dir, "settings.txt");
        static readonly Dictionary<string, string> d = new Dictionary<string, string>();
        static Prefs()
        {
            try
            {
                if (!File.Exists(FilePath)) return;
                foreach (var line in File.ReadAllLines(FilePath, Encoding.UTF8))
                {
                    int i = line.IndexOf('='); if (i <= 0) continue;
                    d[line.Substring(0, i)] = line.Substring(i + 1).Replace("\\n", "\n").Replace("\\\\", "\\");
                }
            }
            catch (Exception e) { Log.Write("설정 읽기 실패: " + e.Message); }
        }
        static void Save()
        {
            try
            {
                Directory.CreateDirectory(Dir);
                File.WriteAllLines(FilePath, d.Select(kv => kv.Key + "=" + kv.Value.Replace("\\", "\\\\").Replace("\n", "\\n")), new UTF8Encoding(false));
            }
            catch (Exception e) { Log.Write("설정 저장 실패: " + e.Message); }
        }
        public static string Get(string k, string def = null) => d.TryGetValue(k, out var v) ? v : def;
        public static bool GetBool(string k, bool def) => d.TryGetValue(k, out var v) ? v == "1" || v == "True" || v == "true" : def;
        public static int GetInt(string k, int def) => d.TryGetValue(k, out var v) && int.TryParse(v, NumberStyles.Integer, CultureInfo.InvariantCulture, out var r) ? r : def;
        public static double GetDouble(string k, double def) => d.TryGetValue(k, out var v) && double.TryParse(v, NumberStyles.Float, CultureInfo.InvariantCulture, out var r) ? r : def;
        public static void Set(string k, object v)
        {
            d[k] = v is bool b ? (b ? "1" : "0") : Convert.ToString(v, CultureInfo.InvariantCulture) ?? "";
            Save();
        }
    }

    // 문제 기록: %LOCALAPPDATA%\Multi_Tran\Multi_Tran.log (번역한 글 내용은 남기지 않는다)
    static class Log
    {
        public static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Multi_Tran");
        public static readonly string FilePath = Path.Combine(Dir, "Multi_Tran.log");
        static readonly object gate = new object();
        public static void Write(string msg)
        {
            try
            {
                lock (gate)
                {
                    Directory.CreateDirectory(Dir);
                    var fi = new FileInfo(FilePath);
                    if (fi.Exists && fi.Length > 300_000) File.Delete(FilePath);
                    File.AppendAllText(FilePath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff ") + msg + Environment.NewLine, Encoding.UTF8);
                }
            }
            catch { }
        }
    }

    static class Json
    {
        static readonly JavaScriptSerializer js = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        public static string Str(string s) => js.Serialize(s ?? "");
        public static Dictionary<string, object> Obj(string json)
        {
            try { return js.Deserialize<Dictionary<string, object>>(json); } catch { return null; }
        }
    }

    // 클립보드 읽기·쓰기·잠시 보관
    static class ClipText
    {
        public static string Read()
        {
            for (int i = 0; i < 6; i++)
            {
                try { return ReadOnce(); }
                catch (ExternalException) { Thread.Sleep(40); }
                catch (Exception e) { Log.Write("클립보드 읽기 오류: " + e.GetType().Name); return null; }
            }
            return null;
        }
        static string ReadOnce()
        {
            var d = Clipboard.GetDataObject();
            if (d == null) return null;
            if (d.GetDataPresent(DataFormats.UnicodeText) && d.GetData(DataFormats.UnicodeText) is string u && u.Trim().Length > 0) return u;
            if (d.GetDataPresent(DataFormats.Text) && d.GetData(DataFormats.Text) is string t && t.Trim().Length > 0) return t;
            if (d.GetDataPresent(DataFormats.Rtf) && d.GetData(DataFormats.Rtf) is string rtf)
            {
                try { using (var rb = new RichTextBox { Rtf = rtf }) if (rb.Text.Trim().Length > 0) return rb.Text; } catch { }
            }
            if (d.GetDataPresent(DataFormats.Html) && d.GetData(DataFormats.Html) is string html)
            {
                var s = FromHtml(html); if (s.Trim().Length > 0) return s;
            }
            return null;
        }
        static string FromHtml(string h)
        {
            int a = h.IndexOf("<!--StartFragment-->", StringComparison.OrdinalIgnoreCase), b = h.IndexOf("<!--EndFragment-->", StringComparison.OrdinalIgnoreCase);
            if (a >= 0 && b > a) h = h.Substring(a + 20, b - a - 20);
            h = Regex.Replace(h, @"<(br|/p|/div|/li|/h\d|/tr)[^>]*>", "\n", RegexOptions.IgnoreCase);
            h = Regex.Replace(h, @"<(script|style)[^>]*>.*?</\1>", "", RegexOptions.IgnoreCase | RegexOptions.Singleline);
            h = Regex.Replace(h, "<[^>]+>", "");
            h = WebUtility.HtmlDecode(h);
            return Regex.Replace(h, @"[ \t]+\n", "\n").Trim();
        }
        public static void Write(string s)
        {
            for (int i = 0; i < 5; i++)
            {
                try { Clipboard.SetDataObject(new DataObject(DataFormats.UnicodeText, s ?? ""), true, 3, 50); return; }
                catch (ExternalException) { Thread.Sleep(40); }
            }
        }
        // 대신 Ctrl+C를 누르기 전에 원래 클립보드 내용을 보관한다
        public static DataObject Save()
        {
            try
            {
                var d = Clipboard.GetDataObject(); if (d == null) return null;
                var keep = new DataObject();
                // 글·서식·그림·파일 목록만 보관한다(엑셀처럼 형식이 수십 개인 경우 느려지지 않게)
                foreach (var f in d.GetFormats(false).Where(f => KeepFormats.Contains(f)))
                {
                    try { var v = d.GetData(f, false); if (v != null) keep.SetData(f, false, v); } catch { }
                }
                return keep;
            }
            catch { return null; }
        }
        static readonly string[] KeepFormats = { DataFormats.UnicodeText, DataFormats.Text, DataFormats.OemText, DataFormats.Rtf, DataFormats.Html, DataFormats.Bitmap, DataFormats.FileDrop, "Locale" };
        public static void Restore(DataObject keep)
        {
            try
            {
                if (keep == null || keep.GetFormats().Length == 0) Clipboard.Clear();
                else Clipboard.SetDataObject(keep, true, 3, 50);
            }
            catch (Exception e) { Log.Write("클립보드 되돌리기 실패: " + e.GetType().Name); }
        }
    }

    // WebView2(Edge) 화면 공용 준비: 앱 폴더의 web\ 을 https://multitran.local/ 로 연다
    static class Web
    {
        public const string Host = "multitran.example";
        public static string Folder => Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "web");
        static Task<CoreWebView2Environment> env;
        static Task<CoreWebView2Environment> Env
        {
            get
            {
                if (env == null || env.IsFaulted || env.IsCanceled)
                    env = CoreWebView2Environment.CreateAsync(null, Path.Combine(Log.Dir, "WebView2"), new CoreWebView2EnvironmentOptions("--autoplay-policy=no-user-gesture-required"));
                return env;
            }
        }
        public static void Reset() => env = null; // Edge 화면 프로세스가 죽었을 때 새로 만든다
        public static uint BrowserPid;

        public static async Task Setup(WebView2 w, string startScript)
        {
            await w.EnsureCoreWebView2Async(await Env);
            var c = w.CoreWebView2;
            try { BrowserPid = c.BrowserProcessId; } catch { }
            c.SetVirtualHostNameToFolderMapping(Host, Folder, CoreWebView2HostResourceAccessKind.Allow);
            c.Settings.AreDevToolsEnabled = false;
            c.Settings.IsStatusBarEnabled = false;
            c.Settings.IsZoomControlEnabled = false;
            c.Settings.AreBrowserAcceleratorKeysEnabled = false;
            if (!string.IsNullOrEmpty(startScript)) await c.AddScriptToExecuteOnDocumentCreatedAsync(startScript);
            c.NewWindowRequested += (s, e) => { e.Handled = true; OpenExternal(e.Uri); };
            c.NavigationStarting += (s, e) =>
            {
                if (e.Uri.StartsWith("https://" + Host + "/", StringComparison.OrdinalIgnoreCase) || e.Uri.StartsWith("about:") || e.Uri.StartsWith("data:")) return;
                e.Cancel = true; // 바깥 링크는 기본 브라우저로
                if (e.IsUserInitiated) OpenExternal(e.Uri);
            };
        }
        public static void OpenExternal(string u)
        {
            if (u == null || !(u.StartsWith("http://") || u.StartsWith("https://"))) return;
            try { Process.Start(new ProcessStartInfo(u) { UseShellExecute = true }); } catch { }
        }
    }
}

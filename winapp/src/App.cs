using System.Collections.Generic;
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Win32;

namespace MultiTran
{
    static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            N.PerMonitorDpi();
            // 이미 실행 중이면 그쪽에 "창 보여 줘"만 알리고 끝낸다
            var show = new EventWaitHandle(false, EventResetMode.AutoReset, "Local\\Multi_Tran_Show", out bool first);
            if (!first) { N.AllowSetForegroundWindow(-1); show.Set(); return; } // 실행 중인 쪽이 창을 앞으로 가져올 수 있게
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.ThreadException += (s, e) => Log.Write("오류: " + e.Exception);
            AppDomain.CurrentDomain.UnhandledException += (s, e) => Log.Write("오류: " + e.ExceptionObject);
            // 이 컴퓨터 종류(x64·ARM64·x86)에 맞는 WebView2 연결 파일을 쓴다
            try
            {
                var arch = RuntimeInformation.ProcessArchitecture == Architecture.Arm64 ? "win-arm64"
                    : RuntimeInformation.ProcessArchitecture == Architecture.X86 ? "win-x86" : "win-x64";
                var dir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "runtimes", arch, "native");
                if (Directory.Exists(dir)) CoreWebView2Environment.SetLoaderDllFolderPath(dir);
            }
            catch (Exception ex) { Log.Write("WebView2 연결 파일 경로 설정 실패: " + ex.Message); }
            try { CoreWebView2Environment.GetAvailableBrowserVersionString(); }
            catch (Exception ex)
            {
                Log.Write("WebView2 없음: " + ex.GetType().Name);
                if (MessageBox.Show(L.T("w_noWv"),
                    "Multi_Tran", MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                    Web.OpenExternal("https://developer.microsoft.com/microsoft-edge/webview2/");
                return;
            }
            Log.Write("시작 " + Application.ProductVersion + " / Windows " + Environment.OSVersion.Version);
            Application.Run(new App(args, show));
        }
    }

    sealed class App : ApplicationContext
    {
        readonly Control ui = new Control();
        readonly NotifyIcon tray = new NotifyIcon();
        readonly Icon icon;
        readonly PopupForm popup = new PopupForm();
        readonly MainForm main;
        readonly SelButton sel = new SelButton();
        readonly MsgWindow msg = new MsgWindow();
        readonly Hooks hooks = new Hooks();
        SettingsForm settings;
        ToolStripMenuItem selItem, themeItem, dueItem;
        int dueN; string dueMenu = ""; bool dueTip; Icon dueIcon;
        readonly System.Windows.Forms.Timer dueTimer = new System.Windows.Forms.Timer { Interval = 600000 }, prepTimer = new System.Windows.Forms.Timer { Interval = 15000 };

        public App(string[] args, EventWaitHandle show)
        {
            var _ = ui.Handle;
            icon = LoadIcon();
            main = new MainForm(icon);
            popup.OnFull = t => main.Open(t);
            popup.OnCopy = t => { ignoreClipUntil = N.Now + 500; ClipText.Write(t); };
            popup.OnUI = l => ChangeUI(l, "popup");
            main.OnUI = l => ChangeUI(l, "main");
            sel.Clicked = SelClicked;
            main.OnCopy = popup.OnCopy;
            main.OnDueNow = () => popup.Due();
            popup.OnDue = ShowDue;
            dueTimer.Tick += (s, e) => popup.Due(); dueTimer.Start();
            prepTimer.Tick += (s, e) => { prepTimer.Stop(); main.Prepare(); }; prepTimer.Start();

            msg.HotKey = HotKeyPressed;
            msg.ClipboardChanged = ClipboardChanged;
            if (!N.AddClipboardFormatListener(msg.Handle)) Log.Write("클립보드 감시 실패");
            ApplyHotKeys();

            hooks.CtrlC = CtrlC;
            hooks.OtherKey = () => sel.HideNow();
            hooks.LeftDown = LeftDown;
            hooks.LeftUp = LeftUp;
            hooks.OtherDown = p => { sel.HideNow(); HidePopupIfOutside(p); };
            hooks.Wheel = p => sel.HideNow();
            hooks.SelShown = () => sel.IsUp;
            hooks.PopupUp = () => popup.IsUp;
            hooks.Esc = () => { if (!popup.Pinned || N.IsOurWindow(N.GetForegroundWindow())) popup.HideNow(); };
            hooks.Start(a => { try { ui.BeginInvoke(a); } catch { } });

            BuildTray();
            popup.Preload();

            // 두 번째로 실행하면(시작 메뉴 등) 전체 화면을 연다
            new Thread(() => { while (show.WaitOne()) Post(() => main.Open(null)); }) { IsBackground = true }.Start();

            bool background = Array.IndexOf(args, "--background") >= 0;
            if (!Prefs.GetBool("welcomed", false)) { Prefs.Set("welcomed", true); Post(Welcome); }
            else if (!background)
                tray.ShowBalloonTip(4000, L.T("w_running"), L.T("w_balloon"), ToolTipIcon.Info);
        }
        void Post(Action a) { try { ui.BeginInvoke(a); } catch { } }

        static Icon LoadIcon()
        {
            try
            {
                var p = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "app.ico");
                if (File.Exists(p)) return new Icon(p);
                return Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            }
            catch { return SystemIcons.Application; }
        }

        // ── 알림 영역(작업 표시줄 오른쪽) 아이콘과 메뉴 ──
        // 화면 언어를 바꾼다: 알림 영역 메뉴·설정 창·작은 번역 창·전체 화면이 함께 바뀐다
        void ChangeUI(string l, string from)
        {
            if (Array.IndexOf(L.Langs, l) < 0 || Prefs.Get("uiLang", "") == l) return;
            Prefs.Set("uiLang", l);
            var old = tray.ContextMenuStrip; BuildTray(); old?.Dispose();
            if (settings != null && !settings.IsDisposed) { bool vis = settings.Visible; settings.Dispose(); settings = null; if (vis) OpenSettings(); }
            sel.Invalidate();
            if (from != "popup") popup.SetUI(l);
            if (from != "main") main.SetUI(l);
        }
        void BuildTray()
        {
            var m = new ContextMenuStrip { Font = L.UiFont() };
            m.Items.Add(L.T("n_mClip"), null, (s, e) => popup.ShowText(ClipText.Read()));
            m.Items.Add(L.T("n_mOpen"), null, (s, e) => main.Open(null));
            m.Items.Add("🚀 " + L.T("n_mLes"), null, (s, e) => main.OpenLesson());
            dueItem = new ToolStripMenuItem("🎓 " + dueMenu, null, (s, e) => main.OpenStudy()) { Visible = dueMenu != "" };
            m.Items.Add(dueItem);
            m.Items.Add(new ToolStripSeparator());
            selItem = new ToolStripMenuItem(L.T("n_mSel"), null, (s, e) => ToggleSel());
            m.Items.Add(selItem);
            themeItem = new ToolStripMenuItem(L.T("n_mColor"));
            foreach (var (k, n) in SettingsForm.Themes)
                themeItem.DropDownItems.Add(new ToolStripMenuItem(L.T(n), null, (s, e) => SetTheme(k)) { Tag = k });
            m.Items.Add(themeItem);
            m.Items.Add(L.T("n_mReset"), null, (s, e) => popup.ResetSize());
            var uiItem = new ToolStripMenuItem(L.T("n_mUi"));
            for (int i = 0; i < L.Langs.Length; i++) { var c = L.Langs[i]; uiItem.DropDownItems.Add(new ToolStripMenuItem(L.Names[i], null, (s, e) => ChangeUI(c, "menu")) { Tag = c }); }
            m.Items.Add(uiItem);
            m.Items.Add(new ToolStripSeparator());
            m.Items.Add(L.T("n_mSettings"), null, (s, e) => OpenSettings());
            m.Items.Add(L.T("n_mHelp"), null, (s, e) => Welcome());
            m.Items.Add(L.T("n_mLog"), null, (s, e) => OpenLog());
            m.Items.Add(new ToolStripSeparator());
            m.Items.Add(L.T("w_mQuit"), null, (s, e) => Quit());
            m.Opening += (s, e) =>
            {
                foreach (ToolStripMenuItem it in uiItem.DropDownItems) it.Checked = (string)it.Tag == L.Cur;
                selItem.Checked = Prefs.GetBool("selButton", true);
                var t = Prefs.Get("popupTheme", "auto");
                foreach (ToolStripMenuItem it in themeItem.DropDownItems) it.Checked = (string)it.Tag == t;
            };
            tray.ContextMenuStrip = m;
            PaintDue();
            tray.Visible = true;
            // 왼쪽 클릭에도 메뉴를 연다
            tray.MouseUp += (s, e) =>
            {
                if (e.Button != MouseButtons.Left) return;
                typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.Instance | BindingFlags.NonPublic)?.Invoke(tray, null);
            };
            tray.BalloonTipClicked += (s, e) => { if (dueTip) { dueTip = false; main.OpenStudy(); } else main.Open(null); };
            tray.BalloonTipClosed += (s, e) => dueTip = false;
        }
        // 하루 알림: 알림 영역 아이콘에 점을 찍고 개수를 보이며, 정한 시각이 지나면 하루 한 번 알린다
        void ShowDue(Dictionary<string, object> m)
        {
            try
            {
                dueN = m.TryGetValue("n", out var n) ? Convert.ToInt32(n) : 0;
                dueMenu = m.TryGetValue("menu", out var mv) ? mv as string ?? "" : "";
                if (dueItem != null) { dueItem.Text = "🎓 " + dueMenu; dueItem.Visible = dueMenu != ""; }
                PaintDue();
                int h = m.TryGetValue("h", out var hv) ? Convert.ToInt32(hv) : -1;
                var today = DateTime.Now.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
                if (h < 0 || dueN <= 0 || DateTime.Now.Hour < h || Prefs.Get("dueDay", "") == today) return;
                Prefs.Set("dueDay", today); dueTip = true;
                tray.ShowBalloonTip(8000, m["title"] as string ?? "Multi_Tran", m["text"] as string ?? " ", ToolTipIcon.Info);
            }
            catch (Exception ex) { Log.Write("하루 알림 오류: " + ex.Message); }
        }
        void PaintDue()
        {
            var old = dueIcon;
            dueIcon = new Icon(icon, SystemInformation.SmallIconSize);
            if (dueN > 0)
            {
                using (var b = dueIcon.ToBitmap())
                using (var g = Graphics.FromImage(b))
                {
                    g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                    float d = b.Width * 0.5f;
                    g.FillEllipse(Brushes.White, b.Width - d - 1, 0, d + 1, d + 1);
                    g.FillEllipse(Brushes.Crimson, b.Width - d, 1, d - 1, d - 1);
                    var hi = b.GetHicon();
                    using (var t = Icon.FromHandle(hi)) { dueIcon.Dispose(); dueIcon = (Icon)t.Clone(); }
                    // Clone은 원래 핸들을 함께 쓰므로, 새 아이콘으로 바꿀 때까지 핸들을 남겨 둔다(아래에서 이전 것을 정리)
                    dueHandle2 = dueHandle; dueHandle = hi;
                }
            }
            tray.Icon = dueIcon;
            var tip = L.T("w_tray") + (dueN > 0 ? " · " + dueMenu : "");
            tray.Text = tip.Length > 63 ? tip.Substring(0, 62) + "…" : tip;
            old?.Dispose();
            if (dueHandle2 != IntPtr.Zero) { DestroyIcon(dueHandle2); dueHandle2 = IntPtr.Zero; }
        }
        IntPtr dueHandle, dueHandle2;
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
        public void ToggleSel()
        {
            Prefs.Set("selButton", !Prefs.GetBool("selButton", true));
            if (!Prefs.GetBool("selButton", true)) sel.HideNow();
            settings?.Refresh2();
        }
        public void SetTheme(string t) { popup.SetTheme(t); settings?.Refresh2(); }
        public void ResetPopupSize() => popup.ResetSize();
        void OpenSettings()
        {
            if (settings == null || settings.IsDisposed) settings = new SettingsForm(this, icon);
            settings.Refresh2();
            settings.Show(); settings.Activate();
        }
        void OpenLog()
        {
            if (!File.Exists(Log.FilePath)) Log.Write("기록 시작");
            try { Process.Start(new ProcessStartInfo("notepad.exe", "\"" + Log.FilePath + "\"") { UseShellExecute = true }); } catch { }
        }
        void Welcome()
        {
            var r = MessageBox.Show(L.T("w_welBody", HotKeyName()),
                "Multi_Tran", MessageBoxButtons.YesNo, MessageBoxIcon.Information);
            if (r == DialogResult.Yes) OpenSettings();
        }
        void Quit()
        {
            hooks.Stop();
            UnregisterHotKey();
            N.RemoveClipboardFormatListener(msg.Handle);
            tray.Visible = false;
            Log.Write("종료");
            Application.Exit();
        }

        // ── 단축키 ──
        // 단축키 1 = 번역(Ctrl+Alt+T), 2 = 바로 학습(Ctrl+Alt+S)
        public static string OnKey(int n) => n == 2 ? "hotkey2On" : "hotkeyOn";
        public static string ModsKey(int n) => n == 2 ? "hot2Mods" : "hotMods";
        public static string VkKey(int n) => n == 2 ? "hot2Key" : "hotKey";
        public static int HotMods(int n) => Prefs.GetInt(ModsKey(n), (int)(N.MOD_CONTROL | N.MOD_ALT));
        public static int HotVk(int n) => Prefs.GetInt(VkKey(n), n == 2 ? 'S' : 'T');
        public static string HotKeyName(int n = 1) => KeyName(HotMods(n), HotVk(n));
        public static string KeyName(int mods, int vk)
        {
            var s = "";
            if ((mods & N.MOD_CONTROL) != 0) s += "Ctrl+";
            if ((mods & N.MOD_ALT) != 0) s += "Alt+";
            if ((mods & N.MOD_SHIFT) != 0) s += "Shift+";
            if ((mods & N.MOD_WIN) != 0) s += "Win+";
            if (vk >= 0x30 && vk <= 0x39 || vk >= 0x41 && vk <= 0x5A) s += (char)vk;
            else s += ((Keys)vk).ToString();
            return s;
        }
        public void UnregisterHotKey() { N.UnregisterHotKey(msg.Handle, 1); N.UnregisterHotKey(msg.Handle, 2); }
        public void ApplyHotKeys() { ApplyHotKey(1); ApplyHotKey(2); }
        public bool ApplyHotKey(int n)
        {
            N.UnregisterHotKey(msg.Handle, n);
            if (!Prefs.GetBool(OnKey(n), true)) return true;
            int mods = HotMods(n), vk = HotVk(n);
            bool ok = N.RegisterHotKey(msg.Handle, n, (uint)mods | N.MOD_NOREPEAT, (uint)vk);
            if (!ok) Log.Write("단축키 등록 실패(다른 프로그램이 사용 중일 수 있음): " + KeyName(mods, vk));
            return ok;
        }
        async void HotKeyPressed(int id)
        {
            Log.Write(id == 2 ? "바로 학습 단축키" : "단축키");
            // 단축키에서 손을 뗄 때까지 잠깐 기다린다(누른 채로 Ctrl+C를 보내면 다른 키가 되므로)
            for (int i = 0; i < 40 && (N.Down(N.VK_MENU) || N.Down(N.VK_SHIFT) || N.Down(N.VK_LWIN) || N.Down(N.VK_RWIN) || N.Down(N.VK_CONTROL)); i++)
                await Task.Delay(25);
            var t = await CopySelection();
            if (id == 2) // 작은 창 없이 본 창의 학습 화면으로 간다. 앞에 붙인 U+2063이 "바로 학습" 표시다
            {
                t = (t ?? "").Trim();
                if (t == "") main.OpenStudy(); else main.Open("\u2063" + t);
                return;
            }
            popup.ShowText(t ?? "");
        }

        // ── 선택한 글 가져오기: 대신 Ctrl+C → 읽기 → 원래 클립보드 되돌리기 ──
        long ignoreClipUntil;
        bool copying;
        // 클립보드가 더 바뀌지 않을 때까지 기다린다(여러 번 나눠 쓰는 앱 대비)
        static async Task WaitStable(int maxMs)
        {
            uint seq = N.GetClipboardSequenceNumber(); int stable = 0;
            for (int i = 0; i < maxMs / 10 && stable < 2; i++) // 10ms마다 보고 두 번 그대로면 다 쓴 것(예전 25ms×3 → 지금 20ms)
            {
                await Task.Delay(10);
                uint s2 = N.GetClipboardSequenceNumber();
                if (s2 == seq) stable++; else { seq = s2; stable = 0; }
            }
        }
        async Task<string> CopySelection()
        {
            if (copying) return null; // 앞의 요청이 끝나기 전에는 새로 하지 않는다(원래 클립보드를 잃지 않게)
            copying = true;
            try
            {
                var keep = ClipText.Save();
                uint seq = N.GetClipboardSequenceNumber();
                ignoreClipUntil = N.Now + 2000;
                N.SendCtrlC();
                string text = null; bool changed = false;
                for (int i = 0; i < 100; i++)
                {
                    await Task.Delay(8);
                    if (N.GetClipboardSequenceNumber() != seq) { changed = true; break; }
                }
                if (changed)
                {
                    await WaitStable(600);
                    for (int i = 0; i < 10 && string.IsNullOrWhiteSpace(text); i++) { text = ClipText.Read(); if (string.IsNullOrWhiteSpace(text)) await Task.Delay(50); }
                    ignoreClipUntil = N.Now + 600;
                    ClipText.Restore(keep);
                }
                Log.Write("선택한 글 가져오기 " + (changed ? (string.IsNullOrWhiteSpace(text) ? "(글 없음)" : "성공") : "실패(선택된 글이 없거나 복사가 막힘)"));
                return text;
            }
            finally { copying = false; }
        }

        // ── Ctrl+C 두 번 ──
        long lastCtrlC = -100000, lastCtrlCSeen = -100000, lastTrigger = -100000, lastChange = -100000, burstStart = -1;
        int Interval => (int)(Prefs.GetDouble("doubleInterval", 0.5) * 1000);
        void CtrlC()
        {
            long now = N.Now; lastCtrlCSeen = now;
            if (!Prefs.GetBool("doubleCopy", true)) return;
            if (N.IsOurWindow(N.GetForegroundWindow())) return;
            long gap = now - lastCtrlC;
            if (gap >= 40 && gap <= Interval) { lastCtrlC = -100000; Trigger("키"); }
            else lastCtrlC = now;
        }
        // 키 감시가 막힌 경우(관리자 권한 프로그램 등)를 위한 예비: 클립보드가 짧은 간격으로 두 번 바뀌면.
        // 키 감시가 방금 Ctrl+C를 봤다면(=키 감시가 살아 있음) 이쪽은 쓰지 않는다 — 한 번 복사에 두 번 쓰는 앱 때문에 잘못 뜨지 않게
        // 첫 Ctrl+C 때 복사된 글을 미리 번역해 두면, 두 번째 Ctrl+C로 창이 뜰 때 결과가 바로 나온다
        async void PreFromClip()
        {
            await Task.Delay(30);
            var t = ClipText.Read();
            if (!string.IsNullOrWhiteSpace(t)) popup.Pre(t);
        }
        void ClipboardChanged()
        {
            long now = N.Now;
            if (now >= ignoreClipUntil && now - lastCtrlCSeen < 400 && Prefs.GetBool("doubleCopy", true)) PreFromClip();
            if (now < ignoreClipUntil) { lastChange = now; return; }
            if (now - lastChange > 70) // 70ms 안의 연속 변경은 한 번의 복사로 본다
            {
                long prev = burstStart; burstStart = now;
                if (prev >= 0 && Prefs.GetBool("doubleCopy", true) && now - lastCtrlCSeen > Interval + 1500)
                {
                    long gap = now - prev;
                    if (gap >= 80 && gap <= Interval && !N.IsOurWindow(N.GetForegroundWindow())) { burstStart = -1; Trigger("클립보드"); }
                }
            }
            lastChange = now;
        }
        async void Trigger(string how)
        {
            long now = N.Now;
            if (now - lastTrigger < 1000) return;
            lastTrigger = now;
            Log.Write("Ctrl+C 두 번 (" + how + ")");
            sel.HideNow();
            await WaitStable(750);
            popup.ShowText(ClipText.Read() ?? "");
        }

        // ── 마우스: 바깥을 누르면 번역 창 닫기, 드래그하면 '번역' 단추 ──
        Point downAt, lastUpAt; long lastUpTick = -100000;
        // 이 위치의 창이 Multi_Tran 것인지(언어 목록·오른쪽 클릭 메뉴는 Edge 화면 프로세스가 따로 그린다)
        static bool IsOursAt(Point p)
        {
            var h = N.WindowFromPoint(new N.POINT { X = p.X, Y = p.Y });
            if (h == IntPtr.Zero) return false;
            var root = N.GetAncestor(h, 2);
            uint pid = N.PidOf(root);
            return pid == (uint)N.OwnPid || (Web.BrowserPid != 0 && pid == Web.BrowserPid);
        }
        void HidePopupIfOutside(Point p)
        {
            if (popup.IsUp && !popup.Pinned && !popup.Bounds.Contains(p) && !(sel.Visible && sel.Bounds.Contains(p)) && !IsOursAt(p))
                popup.HideNow();
        }
        void LeftDown(Point p)
        {
            downAt = p;
            if (Prefs.GetBool("selButton", true)) popup.Warm(); // 드래그를 시작하면 번역 서버 연결을 미리 열어 둔다(30초에 한 번)
            if (sel.Visible && !sel.Bounds.Contains(p)) sel.HideNow();
            HidePopupIfOutside(p);
        }
        static int Dist(Point a, Point b) => Math.Max(Math.Abs(a.X - b.X), Math.Abs(a.Y - b.Y));
        void LeftUp(Point p)
        {
            long now = N.Now;
            bool dbl = now - lastUpTick <= N.GetDoubleClickTime() && Dist(p, lastUpAt) < 6;
            lastUpTick = now; lastUpAt = p;
            if (!Prefs.GetBool("selButton", true)) return;
            if (sel.Visible && sel.Bounds.Contains(p)) return;
            if (!(Dist(p, downAt) > 8 || dbl)) return;
            if (!LooksLikeText(p)) return;
            sel.ShowAt(p);
        }
        // 창 제목줄·테두리·바탕 화면·작업 표시줄·이 앱 창에서는 단추를 띄우지 않는다
        static bool LooksLikeText(Point p)
        {
            var h = N.WindowFromPoint(new N.POINT { X = p.X, Y = p.Y });
            if (h == IntPtr.Zero || IsOursAt(p)) return false;
            var root = N.GetAncestor(h, 2);
            switch (N.ClassOf(root))
            {
                case "Progman": case "WorkerW": case "Shell_TrayWnd": case "Shell_SecondaryTrayWnd": case "NotifyIconOverflowWindow":
                case "TopLevelWindowForOverflowXamlIsland": case "Windows.UI.Core.CoreWindow": case "XamlExplorerHostIslandWindow":
                    return false;
            }
            if (N.SendMessageTimeout(h, N.WM_NCHITTEST, IntPtr.Zero, N.MakeLParam(p), 2 /*SMTO_ABORTIFHUNG*/, 60, out var res) != IntPtr.Zero)
            {
                int ht = res.ToInt32();
                if (ht == N.HTCAPTION || ht == 3 || ht == 8 || ht == 9 || (ht >= 10 && ht <= 18) || ht == 20 || ht == 21) return false;
            }
            return true;
        }
        async void SelClicked()
        {
            Log.Write("'번역' 단추");
            var t = await CopySelection();
            popup.ShowText(t ?? "");
        }

        // ── Windows 시작 시 자동 실행 ──
        const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        public static bool StartsWithWindows
        {
            get { try { using (var k = Registry.CurrentUser.OpenSubKey(RunKey)) return k?.GetValue("Multi_Tran") != null; } catch { return false; } }
            set
            {
                try
                {
                    using (var k = Registry.CurrentUser.CreateSubKey(RunKey))
                        if (value) k.SetValue("Multi_Tran", "\"" + Application.ExecutablePath + "\" --background");
                        else k.DeleteValue("Multi_Tran", false);
                }
                catch (Exception e) { Log.Write("자동 실행 설정 실패: " + e.Message); }
            }
        }
    }

    // ── 설정 창 ──
    sealed class SettingsForm : Form
    {
        public static readonly (string, string)[] Themes = { ("auto", "n_th_auto"), ("light", "n_th_light"), ("dark", "n_th_dark") };
        static readonly double[] Intervals = { 0.3, 0.4, 0.5, 0.7, 1.0 };
        readonly App app;
        readonly CheckBox dc = new CheckBox(), sb = new CheckBox(), hk = new CheckBox(), hk2 = new CheckBox(), login = new CheckBox();
        readonly ComboBox iv = new ComboBox(), theme = new ComboBox();
        readonly Button rec = new Button(), rec2 = new Button();
        int recN = 1;
        bool recording, loading;

        public SettingsForm(App app, Icon icon)
        {
            this.app = app;
            Text = L.T("n_setTitle");
            Icon = icon;
            AutoScaleDimensions = new SizeF(96F, 96F);
            AutoScaleMode = AutoScaleMode.Dpi;
            Font = L.UiFont();
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            KeyPreview = true;
            AutoSize = true; AutoSizeMode = AutoSizeMode.GrowAndShrink;

            var st = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true, Padding = new Padding(16, 12, 16, 12) };
            Controls.Add(st);
            Label Head(string t) => new Label { Text = t, AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(0, 12, 0, 4) };
            Label Note(string t) => new Label { Text = t, AutoSize = true, MaximumSize = new Size(500, 0), ForeColor = SystemColors.GrayText, Margin = new Padding(18, 0, 0, 6) };
            FlowLayoutPanel Row(params Control[] cs) { var r = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0, 2, 0, 2) }; r.Controls.AddRange(cs); return r; }

            // 1) 빠르게 번역하기
            st.Controls.Add(Head(L.T("n_hQuick")));
            dc.Text = L.T("w_dc"); dc.AutoSize = true;
            dc.CheckedChanged += (s, e) => { if (!loading) Prefs.Set("doubleCopy", dc.Checked); };
            iv.DropDownStyle = ComboBoxStyle.DropDownList; iv.Width = 90;
            foreach (var v in Intervals) iv.Items.Add(L.T(v == 0.5 ? "n_secDef" : "n_sec", v.ToString(System.Globalization.CultureInfo.InvariantCulture)));
            iv.SelectedIndexChanged += (s, e) => { if (!loading && iv.SelectedIndex >= 0) Prefs.Set("doubleInterval", Intervals[iv.SelectedIndex]); };
            st.Controls.Add(Row(dc, new Label { Text = L.T("n_gap"), AutoSize = true, Margin = new Padding(12, 6, 4, 0) }, iv));
            sb.Text = L.T("n_selBox"); sb.AutoSize = true;
            sb.CheckedChanged += (s, e) => { if (!loading && sb.Checked != Prefs.GetBool("selButton", true)) app.ToggleSel(); };
            st.Controls.Add(sb);
            st.Controls.Add(Note(L.T("w_btnNote")));

            // 2) 단축키
            st.Controls.Add(Head(L.T("w_hHot")));
            hk.Text = L.T("n_hk"); hk.AutoSize = true;
            hk.CheckedChanged += (s, e) => { if (loading) return; Prefs.Set("hotkeyOn", hk.Checked); app.ApplyHotKey(1); };
            rec.AutoSize = true; rec.MinimumSize = new Size(150, 0);
            rec.Click += (s, e) => StartRec(1);
            st.Controls.Add(Row(hk, rec));
            st.Controls.Add(Note(L.T("w_hkNote")));
            hk2.Text = L.T("n_hk2"); hk2.AutoSize = true;
            hk2.CheckedChanged += (s, e) => { if (loading) return; Prefs.Set("hotkey2On", hk2.Checked); app.ApplyHotKey(2); };
            rec2.AutoSize = true; rec2.MinimumSize = new Size(150, 0);
            rec2.Click += (s, e) => StartRec(2);
            st.Controls.Add(Row(hk2, rec2));
            st.Controls.Add(Note(L.T("n_hk2Note")));

            // 3) 번역 창
            st.Controls.Add(Head(L.T("n_hWin")));
            theme.DropDownStyle = ComboBoxStyle.DropDownList; theme.Width = 170;
            foreach (var (_, n) in Themes) theme.Items.Add(L.T(n));
            theme.SelectedIndexChanged += (s, e) => { if (!loading && theme.SelectedIndex >= 0) app.SetTheme(Themes[theme.SelectedIndex].Item1); };
            var reset = new Button { Text = L.T("n_resetSize"), AutoSize = true };
            reset.Click += (s, e) => app.ResetPopupSize();
            st.Controls.Add(Row(new Label { Text = L.T("n_winColor"), AutoSize = true, Margin = new Padding(3, 6, 4, 0) }, theme, reset));
            st.Controls.Add(Note(L.T("w_winNote")));

            // 4) 오른쪽 클릭
            st.Controls.Add(Head(L.T("n_hRight")));
            st.Controls.Add(Note(L.T("w_rightNote")));

            // 5) 언어
            st.Controls.Add(Head(L.T("n_hLang")));
            st.Controls.Add(Note(L.T("w_langNote")));

            // 6) 자동 실행
            login.Text = L.T("w_login"); login.AutoSize = true; login.Margin = new Padding(0, 12, 0, 4);
            login.CheckedChanged += (s, e) => { if (!loading) App.StartsWithWindows = login.Checked; };
            st.Controls.Add(login);
            var close = new Button { Text = L.T("n_close"), AutoSize = true, Margin = new Padding(0, 10, 0, 0) };
            close.Click += (s, e) => Close();
            st.Controls.Add(close);
            CancelButton = close;
        }
        public void Refresh2()
        {
            loading = true;
            dc.Checked = Prefs.GetBool("doubleCopy", true);
            int i = Array.IndexOf(Intervals, Prefs.GetDouble("doubleInterval", 0.5)); iv.SelectedIndex = i >= 0 ? i : 2;
            sb.Checked = Prefs.GetBool("selButton", true);
            hk.Checked = Prefs.GetBool("hotkeyOn", true); hk2.Checked = Prefs.GetBool("hotkey2On", true);
            RecNames();
            var t = Prefs.Get("popupTheme", "auto");
            theme.SelectedIndex = Math.Max(0, Array.FindIndex(Themes, x => x.Item1 == t));
            login.Checked = App.StartsWithWindows;
            loading = false;
        }
        void RecNames() { rec.Text = App.HotKeyName(1); rec2.Text = App.HotKeyName(2); }
        void StartRec(int n) { recN = n; recording = true; app.UnregisterHotKey(); RecNames(); (n == 2 ? rec2 : rec).Text = L.T("n_rec"); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (!recording) { base.OnKeyDown(e); return; }
            e.Handled = e.SuppressKeyPress = true;
            if (e.KeyCode == Keys.Escape) { recording = false; app.ApplyHotKeys(); RecNames(); return; }
            if (e.KeyCode == Keys.ControlKey || e.KeyCode == Keys.Menu || e.KeyCode == Keys.ShiftKey || e.KeyCode == Keys.LWin || e.KeyCode == Keys.RWin) return;
            int mods = (e.Control ? (int)N.MOD_CONTROL : 0) | (e.Alt ? (int)N.MOD_ALT : 0) | (e.Shift ? (int)N.MOD_SHIFT : 0);
            // Ctrl+C·Alt+T처럼 보조키 하나짜리는 다른 프로그램의 기본 키를 빼앗으므로 두 개 이상을 함께 쓴다
            int nm = (e.Control ? 1 : 0) + (e.Alt ? 1 : 0) + (e.Shift ? 1 : 0);
            if (nm < 2 || (mods & (int)(N.MOD_CONTROL | N.MOD_ALT)) == 0) { (recN == 2 ? rec2 : rec).Text = L.T("w_recNeed"); return; }
            int oldM = App.HotMods(recN), oldK = App.HotVk(recN), other = 3 - recN;
            bool same = mods == App.HotMods(other) && (int)e.KeyCode == App.HotVk(other); // 두 단축키가 같아지지 않게 한다
            recording = false;
            if (!same) { Prefs.Set(App.ModsKey(recN), mods); Prefs.Set(App.VkKey(recN), (int)e.KeyCode); }
            app.ApplyHotKey(other);
            if (!app.ApplyHotKey(recN) || same)
            {
                MessageBox.Show(L.T("w_hkTaken", App.KeyName(mods, (int)e.KeyCode)), "Multi_Tran", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                Prefs.Set(App.ModsKey(recN), oldM); Prefs.Set(App.VkKey(recN), oldK); app.ApplyHotKey(recN);
            }
            RecNames();
        }
        protected override bool ProcessCmdKey(ref Message m, Keys k)
        {
            if (recording) { OnKeyDown(new KeyEventArgs(k)); return true; } // Alt·Tab·화살표 등도 받는다
            return base.ProcessCmdKey(ref m, k);
        }
        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (recording) { recording = false; app.ApplyHotKeys(); RecNames(); }
            if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); }
            base.OnFormClosing(e);
        }
    }
}

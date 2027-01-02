using System.Collections.Generic;
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace MultiTran
{
    // 마우스 옆에 뜨는 작은 번역 창 (원문 + 번역, 🔊 원어민 발음) — 화면은 Mac 앱과 같은 popup.html
    sealed class PopupForm : Form
    {
        WebView2 web = new WebView2();
        bool ready, quiet;
        string pending;
        public bool Pinned;
        public Action<string> OnFull, OnCopy;
        public Action<Dictionary<string, object>> OnDue;
        // 복습할 것이 몇 개인지 다시 세어 달라고 한다(답은 'due' 메시지로 온다)
        public void Due() { if (ready) Run("MT.due && MT.due()"); }
        public Action<string> OnUI;
        public void SetUI(string l) { if (ready) Run("MT.setUI && MT.setUI(" + Json.Str(l) + ")"); }
        const int DefaultW = 420, MinW = 300, MinH = 150, Border = 4;
        float Dpi => DeviceDpi / 96f;
        Size sizeAtBegin; int dpiAtBegin;
        public volatile bool IsUp; // 키보드 감시 스레드가 읽는다

        // 사용자가 끌어서 정한 크기(100% 배율 기준). 없으면 내용에 맞춰 높이가 저절로 바뀐다
        Size? UserSize
        {
            get { int w = Prefs.GetInt("popupW", 0), h = Prefs.GetInt("popupH", 0); return w > 0 && h > 0 ? new Size(w, h) : (Size?)null; }
            set { Prefs.Set("popupW", value?.Width ?? 0); Prefs.Set("popupH", value?.Height ?? 0); }
        }

        public PopupForm()
        {
            Text = "Multi_Tran";
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            MaximizeBox = MinimizeBox = ControlBox = false;
            AutoScaleMode = AutoScaleMode.None;
            BackColor = Color.White;
            KeyPreview = true;
            web.DefaultBackgroundColor = Color.White;
            web.Dock = DockStyle.Fill;
            Controls.Add(web);
            Bounds = new Rectangle(-32000, -32000, DefaultW, 240);
            ResizeBegin += (s, e) => { sizeAtBegin = Size; dpiAtBegin = DeviceDpi; };
            // 옮기기만 했거나, 배율이 다른 모니터로 옮겨 Windows가 크기를 바꾼 경우는 '사용자가 정한 크기'로 치지 않는다
            ResizeEnd += (s, e) => { if (Size != sizeAtBegin && DeviceDpi == dpiAtBegin) SaveUserSize(); };
            VisibleChanged += (s, e) => IsUp = Visible && Left > -30000;
        }
        protected override bool ShowWithoutActivation => quiet;
        protected override CreateParams CreateParams
        {
            get { var cp = base.CreateParams; cp.ClassStyle |= N.CS_DROPSHADOW; cp.ExStyle |= N.WS_EX_TOOLWINDOW | N.WS_EX_TOPMOST; return cp; }
        }
        protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); N.RoundCorners(Handle, 2); }

        // 처음 한 번 화면 밖에서 미리 띄워 Edge 화면을 준비해 둔다(첫 번역이 빨리 뜨도록)
        public async void Preload()
        {
            quiet = true; Show(); // 화면 밖(-32000)에 띄워 둔다
            try
            {
                var prefs = Prefs.Get("popupPrefs", "");
                var theme = Prefs.Get("popupTheme", "auto");
                await Web.Setup(web, "window.MT_PREFS = " + (string.IsNullOrEmpty(prefs) ? "null" : prefs) + "; window.MT_THEME = " + Json.Str(theme) + ";" + (L.Saved ? " window.MT_UI = " + Json.Str(L.Cur) + ";" : ""));
                web.CoreWebView2.WebMessageReceived += OnMessage;
                web.CoreWebView2.ProcessFailed += OnProcessFailed;
                web.CoreWebView2.Navigate("https://" + Web.Host + "/popup.html");
            }
            catch (Exception ex) { Log.Write("번역 창 준비 실패: " + ex.Message); }
            if (!shownForReal) Hide();
            quiet = false;
        }
        // Edge 화면 프로세스가 죽으면(절전 복귀·백신 등) 다시 띄운다
        void OnProcessFailed(object s, CoreWebView2ProcessFailedEventArgs e)
        {
            Log.Write("번역 창 화면 프로세스 문제: " + e.ProcessFailedKind);
            ready = false;
            if (e.ProcessFailedKind == CoreWebView2ProcessFailedKind.BrowserProcessExited)
            {
                BeginInvoke(new Action(() =>
                {
                    var vis = Visible && Left > -30000;
                    Controls.Remove(web); web.Dispose();
                    web = new WebView2 { Dock = DockStyle.Fill, DefaultBackgroundColor = BackColor };
                    Controls.Add(web);
                    Web.Reset();
                    if (!vis) { shownForReal = false; Left = -32000; }
                    Preload();
                }));
            }
            else { try { web.CoreWebView2?.Reload(); } catch { } }
        }
        bool shownForReal;

        public void ShowText(string text)
        {
            text = (text ?? "").Trim();
            var cur = Cursor.Position;
            var scr = Screen.FromPoint(cur).WorkingArea;
            float s = N.ScaleAt(cur);
            var us = UserSize;
            int w = (int)((us?.Width ?? DefaultW) * s);
            int h = us != null ? (int)(us.Value.Height * s) : (Visible && Left > -30000 ? Height : (int)(240 * s));
            w = Math.Min(w, scr.Width); h = Math.Min(h, scr.Height);
            int gap = (int)(14 * s);
            int x = cur.X + gap, y = cur.Y + gap;
            if (x + w > scr.Right) x = Math.Max(scr.Left, cur.X - gap - w);
            if (y + h > scr.Bottom) y = Math.Max(scr.Top, cur.Y - gap - h);
            var r = new Rectangle(x, y, w, h);
            shownForReal = true; quiet = false;
            MinimumSize = Size.Empty; // 이전 모니터 배율의 최소 크기가 새 크기를 막지 않게
            Bounds = r; Bounds = r; // 배율이 다른 모니터로 옮겨 가며 크기가 바뀌는 것을 바로잡는다
            Padding = new Padding((int)Math.Round(Border * s));
            if (!Visible) Show();
            Bounds = r;
            MinimumSize = new Size((int)(MinW * s), (int)(MinH * s));
            IsUp = true;
            Activate(); web.Focus();
            if (ready) Call(text); else pending = text;
        }
        void Call(string t) => Run("MT.setSized(" + (UserSize != null ? "true" : "false") + "); MT.show(" + Json.Str(t) + ", " + (Pinned ? "true" : "false") + ")");
        void Run(string js) { try { web.CoreWebView2?.ExecuteScriptAsync(js); } catch { } }
        public void Pre(string t) { if (ready) Run("MT.pre && MT.pre(" + Json.Str(t) + ")"); }
        public void Warm() { if (ready) Run("MT.warm && MT.warm()"); }

        public void HideNow() { IsUp = false; Run("MT.stop && MT.stop()"); Hide(); }
        public void SetTheme(string t) { Prefs.Set("popupTheme", t); Run("MT.setTheme(" + Json.Str(t) + ")"); }
        public void ResetSize()
        {
            UserSize = null;
            Run("MT.setSized(false); fit()");
            if (Visible) Width = (int)(DefaultW * Dpi);
        }
        void SaveUserSize()
        {
            UserSize = new Size((int)Math.Round(Width / Dpi), (int)Math.Round(Height / Dpi));
            Run("MT.setSized(true)");
        }
        // 내용에 맞춰 높이 조절(위쪽 모서리는 그대로, 화면 밖으로 나가지 않게)
        void FitHeight(double cssHeight)
        {
            if (UserSize != null || !Visible) return;
            var scr = Screen.FromControl(this).WorkingArea;
            int h = Math.Min((int)Math.Ceiling(cssHeight * Dpi) + Padding.Vertical, scr.Height - 20);
            h = Math.Max(h, (int)(MinH * Dpi));
            int y = Top;
            if (y + h > scr.Bottom) y = Math.Max(scr.Top, scr.Bottom - h);
            Bounds = new Rectangle(Left, y, Width, h);
        }
        void ApplyColor(string css)
        {
            var m = Regex.Match(css ?? "", @"(\d+)\D+(\d+)\D+(\d+)");
            if (!m.Success) return;
            var c = Color.FromArgb(int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value), int.Parse(m.Groups[3].Value));
            BackColor = c; web.DefaultBackgroundColor = c;
        }

        void OnMessage(object sender, CoreWebView2WebMessageReceivedEventArgs e)
        {
            var m = Json.Obj(e.WebMessageAsJson); if (m == null) return;
            m.TryGetValue("t", out var tv); m.TryGetValue("v", out var v);
            switch (tv as string)
            {
                case "ready": ready = true;
                    // 화면 언어: 앱에 저장된 값이 있으면 그것을 따르게 하고, 없으면(처음) 전체 화면이 저장해 둔 값을 이어받는다
                    if (m.TryGetValue("ui", out var uv) && uv is string u) { if (L.Saved) { if (u != L.Cur) SetUI(L.Cur); } else OnUI?.Invoke(u); }
                    if (pending != null) { var p = pending; pending = null; Call(p); } break;
                case "height": try { FitHeight(Convert.ToDouble(v, CultureInfo.InvariantCulture)); } catch { } break;
                case "drag": BeginInvoke(new Action(() => NativeDrag(N.HTCAPTION))); break;
                case "resize": BeginInvoke(new Action(() => NativeDrag(N.HTBOTTOMRIGHT))); break;
                case "close": HideNow(); break;
                case "pin": Pinned = v is bool b && b; break;
                case "theme": if (v is string th) Prefs.Set("popupTheme", th); break;
                case "resetSize": ResetSize(); break;
                case "prefs": if (v is string pr) Prefs.Set("popupPrefs", pr); break;
                case "copy": OnCopy?.Invoke(v as string); break;
                case "full": HideNow(); OnFull?.Invoke(v as string); break;
                case "color": ApplyColor(v as string); break;
                case "due": OnDue?.Invoke(m); break;
            }
        }
        // Windows에 창 옮기기·크기 바꾸기를 맡긴다(마우스 단추를 놓을 때까지)
        void NativeDrag(int hit)
        {
            if (!N.PrimaryDown()) return;
            var before = Size;
            if (hit == N.HTBOTTOMRIGHT) Run("MT.setSized(true)");
            N.ReleaseCapture();
            N.SendMessage(Handle, N.WM_NCLBUTTONDOWN, (IntPtr)hit, IntPtr.Zero);
            if (hit == N.HTBOTTOMRIGHT)
            {
                if (Size != before) SaveUserSize();
                else if (UserSize == null) Run("MT.setSized(false); fit()");
            }
        }
        // 창 가장자리(테두리 몇 픽셀)를 끌어도 크기가 바뀌게
        protected override void WndProc(ref Message m)
        {
            if (m.Msg == N.WM_NCHITTEST)
            {
                base.WndProc(ref m);
                long lp = m.LParam.ToInt64();
                var p = PointToClient(new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF)));
                int b = Padding.Left + 2;
                bool l = p.X < b, r = p.X >= ClientSize.Width - b, t = p.Y < b, bo = p.Y >= ClientSize.Height - b;
                int hit = t && l ? N.HTTOPLEFT : t && r ? N.HTTOPRIGHT : bo && l ? N.HTBOTTOMLEFT : bo && r ? N.HTBOTTOMRIGHT
                    : l ? N.HTLEFT : r ? N.HTRIGHT : t ? N.HTTOP : bo ? N.HTBOTTOM : N.HTCLIENT;
                m.Result = (IntPtr)hit;
                return;
            }
            base.WndProc(ref m);
        }
        protected override bool ProcessCmdKey(ref Message msg, Keys k)
        {
            if (k == Keys.Escape) { HideNow(); return true; }
            return base.ProcessCmdKey(ref msg, k);
        }
        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; HideNow(); }
            base.OnFormClosing(e);
        }
    }

    // 전체 Multi_Tran 화면(문법·어원까지) — index.html
    sealed class MainForm : Form
    {
        WebView2 web = new WebView2();
        bool loaded, started, study; bool lesson;
        string pending;
        public Action<string> OnCopy;
        public Action OnDueNow;
        public MainForm(Icon icon)
        {
            Text = "Multi_Tran";
            Icon = icon;
            AutoScaleDimensions = new SizeF(96F, 96F);
            AutoScaleMode = AutoScaleMode.Dpi;
            ClientSize = new Size(1000, 820);
            StartPosition = FormStartPosition.CenterScreen;
            web.Dock = DockStyle.Fill;
            Controls.Add(web);
        }
        protected override void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            var wa = Screen.FromPoint(Cursor.Position).WorkingArea;
            Size = new Size(Math.Min(Width, (int)(wa.Width * 0.9)), Math.Min(Height, (int)(wa.Height * 0.92)));
            Location = new Point(wa.Left + (wa.Width - Width) / 2, wa.Top + (wa.Height - Height) / 2);
        }
        public void Open(string text)
        {
            if (!Visible) Show();
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Activate();
            if (!string.IsNullOrEmpty(text)) { if (loaded) Fill(text); else pending = text; }
            Start();
        }
        // 창을 띄우지 않고 화면만 미리 만들어 둔다: '열기'를 누르면 기다림 없이 나온다
        public void Prepare() { if (started || Visible) return; try { var a = Handle; var b = web.Handle; Start(); } catch (Exception ex) { Log.Write("전체 화면 미리 준비 실패: " + ex.Message); } }
        public void OpenStudy() { study = true; Open(null); GoStudy(); }
        public void OpenLesson() { study = lesson = true; Open(null); GoStudy(); } // 오늘의 수업을 바로 시작한다
        void GoStudy() { if (loaded && study) { study = false; web.CoreWebView2?.ExecuteScriptAsync(lesson ? "window.openLesson && openLesson()" : "window.openStudy && openStudy('today')"); lesson = false; } }
        readonly GoogleBack back = new GoogleBack();
#if PLAN
        const string PlanJs = " window.MT_CLP = true;"; // 본인 컴퓨터용 빌드에서만
#else
        const string PlanJs = "";
#endif
        async void Start()
        {
            if (started) return;
            started = true;
            try
            {
                await Web.Setup(web, "window.MT_WINAPP = true; window.MT_GA = true; window.MT_OA = true;" + PlanJs + (L.Saved ? " window.MT_UI = " + Json.Str(L.Cur) + ";" : ""));
                // 웹 화면의 🎤: WebView2는 웹 음성 인식을 지원하지 않으므로 Windows 내장 음성 입력(Win+H)을 켜고 끈다
                web.CoreWebView2.WebMessageReceived += (s, e) =>
                {
                    var m = Json.Obj(e.WebMessageAsJson); if (m == null) return;
                    m.TryGetValue("t", out var tv);
                    if (tv as string == "copy" && m.TryGetValue("v", out var cv) && cv is string ct) BeginInvoke(new Action(() => OnCopy?.Invoke(ct)));
                    if (tv as string == "dueNow") BeginInvoke(new Action(() => OnDueNow?.Invoke()));
                    if (tv as string == "oauth" && m.TryGetValue("v", out var av) && av is string au)
                    {
                        m.TryGetValue("ok", out var ao); m.TryGetValue("no", out var an);
                        back.Start(au, ao as string, an as string, (js, done) => { try { BeginInvoke(new Action(() => { web.CoreWebView2?.ExecuteScriptAsync(js); if (done) Activate(); })); } catch { } });
                    }
                    if (tv as string == "oauthStop") back.Stop();
                    if (tv as string == "oa" && m.TryGetValue("v", out var ov) && m.TryGetValue("id", out var oi) && m.TryGetValue("k", out var ok)) // ChatGPT API: 본인 키로 OpenAI에만 직접 묻는다(키는 적어 두지 않는다)
                        System.Threading.Tasks.Task.Run(() =>
                        {
                            int st = 0; var body = "";
                            try
                            {
                                var q = (System.Net.HttpWebRequest)System.Net.WebRequest.Create("https://api.openai.com/v1/responses"); q.Method = "POST"; q.Timeout = q.ReadWriteTimeout = 120000; q.ContentType = "application/json"; q.Headers["Authorization"] = "Bearer " + (ok as string);
                                var b = new System.Text.UTF8Encoding(false).GetBytes(ov as string ?? ""); using (var w = q.GetRequestStream()) w.Write(b, 0, b.Length);
                                System.Net.HttpWebResponse r; try { r = (System.Net.HttpWebResponse)q.GetResponse(); } catch (System.Net.WebException x) when (x.Response is System.Net.HttpWebResponse) { r = (System.Net.HttpWebResponse)x.Response; }
                                using (r) using (var s2 = new System.IO.StreamReader(r.GetResponseStream(), System.Text.Encoding.UTF8)) { body = s2.ReadToEnd(); st = (int)r.StatusCode; }
                            }
                            catch (Exception x) { Log.Write("ChatGPT API: " + x.GetType().Name); st = 0; }
                            try { BeginInvoke(new Action(() => web.CoreWebView2?.ExecuteScriptAsync("window.oaGot && oaGot(" + Json.Str(oi as string) + ", " + st + ", " + Json.Str(body) + ")"))); } catch { }
                        });
#if PLAN
                    if (tv as string == "cl" && m.TryGetValue("v", out var qv) && m.TryGetValue("id", out var qi))
                    {
                        m.TryGetValue("m", out var qm); m.TryGetValue("s", out var qs); m.TryGetValue("w", out var qw);
                        Action<string> back = r => { try { BeginInvoke(new Action(() => web.CoreWebView2?.ExecuteScriptAsync("window.clGot && clGot(" + Json.Str(qi as string) + ", " + Json.Str(r) + ")"))); } catch { } };
                        if (qw as string == "x" || qw as string == "a") Plan.Other((string)qw, qv as string, qm as string, qs as string, back); else Plan.Ask(qv as string, qm as string, qs as string, back);
                    }
#endif
                    if (tv as string == "voiceType") BeginInvoke(new Action(() => { Activate(); web.Focus(); N.SendWinH(); }));
                    if (tv as string == "ui" && m.TryGetValue("v", out var uv) && uv is string u) BeginInvoke(new Action(() => OnUI?.Invoke(u))); // 전체 화면에서 화면 언어를 바꿨다
                };
                web.CoreWebView2.NavigationCompleted += (s, e) => { loaded = true; if (pending != null) { var p = pending; pending = null; Fill(p); } GoStudy(); };
                web.CoreWebView2.ProcessFailed += (s, e) =>
                {
                    Log.Write("전체 화면 프로세스 문제: " + e.ProcessFailedKind);
                    if (e.ProcessFailedKind != CoreWebView2ProcessFailedKind.BrowserProcessExited) { try { web.CoreWebView2?.Reload(); } catch { } return; }
                    BeginInvoke(new Action(() =>
                    {
                        Controls.Remove(web); web.Dispose();
                        web = new WebView2 { Dock = DockStyle.Fill }; Controls.Add(web);
                        Web.Reset(); loaded = false; started = false;
                        if (Visible) Open(null);
                    }));
                };
                web.CoreWebView2.Navigate("https://" + Web.Host + "/www/index.html");
            }
            catch (Exception ex) { Log.Write("전체 화면 준비 실패: " + ex.Message); started = false; }
        }
        public Action<string> OnUI;
        public void SetUI(string l) { if (loaded) web.CoreWebView2?.ExecuteScriptAsync("typeof setUI === 'function' && UI !== " + Json.Str(l) + " && setUI(" + Json.Str(l) + ")"); }
        void Fill(string t)
        {
            web.CoreWebView2?.ExecuteScriptAsync("(function(t){var s=document.getElementById('setup'); if(s) s.hidden=true; var e=document.getElementById('src'); e.value=t; e.dispatchEvent(new Event('input')); run(); window.scrollTo(0,0);})(" + Json.Str(t) + ")");
        }
        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); }
            base.OnFormClosing(e);
        }
    }

    // 글을 드래그하면 마우스 옆에 잠깐 뜨는 작은 '번역' 단추 (누르는 동안에도 원래 앱의 선택이 유지되도록 활성화되지 않는다)
    sealed class SelButton : Form
    {
        readonly Timer timer = new Timer { Interval = 2500 };
        public Action Clicked;
        bool hot;
        public volatile bool IsUp;
        static readonly Color Accent = Color.FromArgb(79, 70, 229), AccentHot = Color.FromArgb(67, 56, 202);
        public SelButton()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            BackColor = Accent;
            Cursor = Cursors.Hand;
            DoubleBuffered = true;
            Text = "Multi_Tran";
            timer.Tick += (s, e) => { if (!hot) HideNow(); };
        }
        protected override bool ShowWithoutActivation => true;
        protected override CreateParams CreateParams
        {
            get { var cp = base.CreateParams; cp.ExStyle |= N.WS_EX_NOACTIVATE | N.WS_EX_TOOLWINDOW | N.WS_EX_TOPMOST; cp.ClassStyle |= N.CS_DROPSHADOW; return cp; }
        }
        protected override void WndProc(ref Message m)
        {
            if (m.Msg == N.WM_MOUSEACTIVATE) { m.Result = (IntPtr)N.MA_NOACTIVATE; return; }
            base.WndProc(ref m);
        }
        protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); N.RoundCorners(Handle, 3); }
        public void ShowAt(Point p)
        {
            float s = N.ScaleAt(p);
            int tw; using (var f = new Font(L.FontName, 12.5f * s, FontStyle.Bold, GraphicsUnit.Pixel)) tw = TextRenderer.MeasureText(L.T("n_btn"), f).Width;
            var sz = new Size(Math.Max((int)(54 * s), tw + (int)(16 * s)), (int)(26 * s));
            var scr = Screen.FromPoint(p).WorkingArea;
            int x = Math.Min(p.X + (int)(8 * s), scr.Right - sz.Width), y = p.Y + (int)(14 * s);
            if (y + sz.Height > scr.Bottom) y = p.Y - (int)(8 * s) - sz.Height;
            var r = new Rectangle(Math.Max(scr.Left, x), Math.Max(scr.Top, y), sz.Width, sz.Height);
            Bounds = r; Bounds = r;
            if (Environment.OSVersion.Version.Build < 22000) // Windows 10: 둥근 모서리를 직접 만든다
            {
                using (var gp = new GraphicsPath())
                {
                    int rad = (int)(7 * s), w = r.Width, h = r.Height;
                    gp.AddArc(0, 0, rad, rad, 180, 90); gp.AddArc(w - rad, 0, rad, rad, 270, 90);
                    gp.AddArc(w - rad, h - rad, rad, rad, 0, 90); gp.AddArc(0, h - rad, rad, rad, 90, 90); gp.CloseFigure();
                    Region = new Region(gp);
                }
            }
            hot = false; BackColor = Accent;
            if (!Visible) Show();
            IsUp = true;
            timer.Stop(); timer.Start();
            Invalidate();
        }
        public void HideNow() { timer.Stop(); IsUp = false; if (Visible) Hide(); }
        protected override void OnPaint(PaintEventArgs e)
        {
            float s = DeviceDpi / 96f;
            using (var f = new Font(L.FontName, 12.5f * s, FontStyle.Bold, GraphicsUnit.Pixel))
                TextRenderer.DrawText(e.Graphics, L.T("n_btn"), f, ClientRectangle, Color.White, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
        }
        protected override void OnMouseEnter(EventArgs e) { hot = true; BackColor = AccentHot; base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; BackColor = Accent; timer.Stop(); timer.Start(); base.OnMouseLeave(e); }
        protected override void OnMouseUp(MouseEventArgs e)
        {
            base.OnMouseUp(e);
            if (e.Button != MouseButtons.Left) return;
            HideNow();
            Clicked?.Invoke();
        }
    }
}

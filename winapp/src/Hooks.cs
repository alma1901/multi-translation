using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace MultiTran
{
    // 키보드·마우스 전체 감시(권한 필요 없음). 따로 된 스레드에서 받아 화면 스레드로 넘긴다.
    sealed class Hooks
    {
        public Action CtrlC, OtherKey, Esc;
        public Func<bool> PopupUp = () => false;
        public Action<Point> LeftDown, LeftUp, OtherDown, Wheel;
        public Func<bool> SelShown = () => false;
        N.HookProc kbProc, msProc;
        IntPtr kb, ms;
        Action<Action> ui;
        bool cDown;

        public void Start(Action<Action> post)
        {
            ui = post;
            var t = new Thread(() =>
            {
                kbProc = OnKey; msProc = OnMouse;
                Install(true);
                // Windows는 응답이 늦은 감시(절전 복귀 직후 등)를 말없이 떼어 버리므로 2분마다 다시 건다
                var t2 = new System.Windows.Forms.Timer { Interval = 120000 };
                t2.Tick += (s, e) => { if (!stopped) Install(false); };
                t2.Start();
                Application.Run();
            }) { IsBackground = true, Name = "Multi_Tran hooks" };
            t.SetApartmentState(ApartmentState.STA);
            t.Start();
        }
        void Install(bool log)
        {
            var mod = N.GetModuleHandle(null);
            var k2 = N.SetWindowsHookEx(N.WH_KEYBOARD_LL, kbProc, mod, 0);
            var m2 = N.SetWindowsHookEx(N.WH_MOUSE_LL, msProc, mod, 0);
            if (kb != IntPtr.Zero) N.UnhookWindowsHookEx(kb);
            if (ms != IntPtr.Zero) N.UnhookWindowsHookEx(ms);
            kb = k2; ms = m2;
            if (log || kb == IntPtr.Zero || ms == IntPtr.Zero)
                Log.Write("키보드 감시 " + (kb != IntPtr.Zero ? "켜짐" : "실패 " + Marshal.GetLastWin32Error()) + ", 마우스 감시 " + (ms != IntPtr.Zero ? "켜짐" : "실패"));
        }
        volatile bool stopped;
        public void Stop()
        {
            if (kb != IntPtr.Zero) N.UnhookWindowsHookEx(kb);
            if (ms != IntPtr.Zero) N.UnhookWindowsHookEx(ms);
            kb = ms = IntPtr.Zero; stopped = true;
        }
        static bool IsModifier(uint vk) => vk == 0x10 || vk == 0x11 || vk == 0x12 || (vk >= 0xA0 && vk <= 0xA5) || vk == 0x5B || vk == 0x5C;

        IntPtr OnKey(int code, IntPtr w, IntPtr l)
        {
            try
            {
                if (code >= 0)
                {
                    var k = (N.KBDLLHOOKSTRUCT)Marshal.PtrToStructure(l, typeof(N.KBDLLHOOKSTRUCT));
                    int msg = w.ToInt32();
                    bool injected = (k.flags & 0x10) != 0; // 프로그램이 대신 누른 키(우리 Ctrl+C 포함)는 세지 않는다
                    if (!injected)
                    {
                        if (msg == N.WM_KEYDOWN || msg == N.WM_SYSKEYDOWN)
                        {
                            if (k.vkCode == N.VK_C)
                            {
                                if (!cDown)
                                {
                                    cDown = true;
                                    if (N.Down(N.VK_CONTROL) && !N.Down(N.VK_MENU) && !N.Down(N.VK_LWIN) && !N.Down(N.VK_RWIN)) ui(CtrlC);
                                }
                            }
                            else if (k.vkCode == 0x1B && PopupUp()) ui(Esc);
                            else if (!IsModifier(k.vkCode) && SelShown()) ui(OtherKey);
                        }
                        else if ((msg == N.WM_KEYUP || msg == N.WM_SYSKEYUP) && k.vkCode == N.VK_C) cDown = false;
                    }
                }
            }
            catch { }
            return N.CallNextHookEx(IntPtr.Zero, code, w, l);
        }

        IntPtr OnMouse(int code, IntPtr w, IntPtr l)
        {
            try
            {
                if (code >= 0)
                {
                    var m = (N.MSLLHOOKSTRUCT)Marshal.PtrToStructure(l, typeof(N.MSLLHOOKSTRUCT));
                    if ((m.flags & 1) == 0)
                    {
                        var p = new Point(m.pt.X, m.pt.Y);
                        switch (w.ToInt32())
                        {
                            case N.WM_LBUTTONDOWN: ui(() => LeftDown(p)); break;
                            case N.WM_LBUTTONUP: ui(() => LeftUp(p)); break;
                            case N.WM_RBUTTONDOWN: case N.WM_MBUTTONDOWN: ui(() => OtherDown(p)); break;
                            case N.WM_MOUSEWHEEL: if (SelShown()) ui(() => Wheel(p)); break;
                        }
                    }
                }
            }
            catch { }
            return N.CallNextHookEx(IntPtr.Zero, code, w, l);
        }
    }

    // 단축키·클립보드 변경 알림을 받는 보이지 않는 창
    sealed class MsgWindow : NativeWindow
    {
        public Action<int> HotKey; // 1 = 번역, 2 = 바로 학습
        public Action ClipboardChanged;
        public MsgWindow() { CreateHandle(new CreateParams { Parent = new IntPtr(-3) }); }
        protected override void WndProc(ref Message m)
        {
            if (m.Msg == N.WM_HOTKEY) HotKey?.Invoke(m.WParam.ToInt32());
            else if (m.Msg == N.WM_CLIPBOARDUPDATE) ClipboardChanged?.Invoke();
            base.WndProc(ref m);
        }
    }
}

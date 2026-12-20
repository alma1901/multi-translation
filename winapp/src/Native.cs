using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;

namespace MultiTran
{
    // Windows API 모음
    static class N
    {
        public const int WM_HOTKEY = 0x0312, WM_CLIPBOARDUPDATE = 0x031D, WM_NCHITTEST = 0x0084,
            WM_NCLBUTTONDOWN = 0x00A1, WM_MOUSEACTIVATE = 0x0021;
        public const int HTNOWHERE = 0, HTCLIENT = 1, HTCAPTION = 2, HTLEFT = 10, HTRIGHT = 11, HTTOP = 12, HTTOPLEFT = 13,
            HTTOPRIGHT = 14, HTBOTTOM = 15, HTBOTTOMLEFT = 16, HTBOTTOMRIGHT = 17;
        public const int MA_NOACTIVATE = 3;
        public const int WH_KEYBOARD_LL = 13, WH_MOUSE_LL = 14;
        public const int WM_KEYDOWN = 0x100, WM_KEYUP = 0x101, WM_SYSKEYDOWN = 0x104, WM_SYSKEYUP = 0x105;
        public const int WM_LBUTTONDOWN = 0x201, WM_LBUTTONUP = 0x202, WM_RBUTTONDOWN = 0x204, WM_MBUTTONDOWN = 0x207, WM_MOUSEWHEEL = 0x20A;
        public const uint MOD_ALT = 1, MOD_CONTROL = 2, MOD_SHIFT = 4, MOD_WIN = 8, MOD_NOREPEAT = 0x4000;
        public const int VK_LBUTTON = 1, VK_SHIFT = 0x10, VK_CONTROL = 0x11, VK_MENU = 0x12, VK_LWIN = 0x5B, VK_RWIN = 0x5C, VK_C = 0x43;
        public const int WS_EX_TOPMOST = 0x8, WS_EX_TOOLWINDOW = 0x80, WS_EX_NOACTIVATE = 0x08000000;
        public const int CS_DROPSHADOW = 0x20000;

        public delegate IntPtr HookProc(int code, IntPtr w, IntPtr l);

        [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
        [StructLayout(LayoutKind.Sequential)] public struct KBDLLHOOKSTRUCT { public uint vkCode, scanCode, flags, time; public IntPtr extra; }
        [StructLayout(LayoutKind.Sequential)] public struct MSLLHOOKSTRUCT { public POINT pt; public uint mouseData, flags, time; public IntPtr extra; }
        [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public InputUnion u; }
        [StructLayout(LayoutKind.Explicit)] public struct InputUnion { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
        [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public IntPtr extra; }
        [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk, wScan; public uint dwFlags, time; public IntPtr extra; }

        [DllImport("user32.dll", SetLastError = true)] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
        [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
        [DllImport("user32.dll", SetLastError = true)] public static extern IntPtr SetWindowsHookEx(int id, HookProc fn, IntPtr mod, uint thread);
        [DllImport("user32.dll")] public static extern bool UnhookWindowsHookEx(IntPtr h);
        [DllImport("user32.dll")] public static extern IntPtr CallNextHookEx(IntPtr h, int code, IntPtr w, IntPtr l);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr GetModuleHandle(string name);
        [DllImport("user32.dll", SetLastError = true)] public static extern bool AddClipboardFormatListener(IntPtr h);
        [DllImport("user32.dll")] public static extern bool RemoveClipboardFormatListener(IntPtr h);
        [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
        [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
        [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
        [DllImport("user32.dll")] public static extern bool ReleaseCapture();
        [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr h, int msg, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);
        [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
        [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int max);
        [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] public static extern uint GetDoubleClickTime();
        [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
        [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
        [DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(POINT p, uint flags);
        [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr mon, int type, out uint x, out uint y);
        [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr v);
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);

        public static bool Down(int vk) => (GetAsyncKeyState(vk) & 0x8000) != 0;
        // 주 마우스 단추가 눌려 있는지(왼손잡이 설정으로 단추를 바꾼 경우 포함)
        public static bool PrimaryDown() => Down(GetSystemMetrics(23) != 0 ? 2 : VK_LBUTTON);
        public static uint PidOf(IntPtr h) { if (h == IntPtr.Zero) return 0; GetWindowThreadProcessId(h, out uint pid); return pid; }
        // 시간 재기: Environment.TickCount는 약 25일마다 음수로 넘어가므로 쓰지 않는다
        static readonly System.Diagnostics.Stopwatch clk = System.Diagnostics.Stopwatch.StartNew();
        public static long Now => clk.ElapsedMilliseconds + 1_000_000;
        public static int OwnPid = System.Diagnostics.Process.GetCurrentProcess().Id;

        // 이 화면 위치가 속한 모니터의 배율(100% = 1.0)
        public static float ScaleAt(Point p)
        {
            try
            {
                var m = MonitorFromPoint(new POINT { X = p.X, Y = p.Y }, 2);
                if (GetDpiForMonitor(m, 0, out uint x, out _) == 0 && x > 0) return x / 96f;
            }
            catch { }
            return 1f;
        }
        public static void PerMonitorDpi()
        {
            try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
        }
        // Windows 11: 둥근 모서리 (2 = 보통, 3 = 작게). Windows 10에서는 아무 일도 하지 않는다
        public static void RoundCorners(IntPtr h, int kind)
        {
            try { DwmSetWindowAttribute(h, 33, ref kind, 4); } catch { }
        }
        public static string ClassOf(IntPtr h)
        {
            var sb = new StringBuilder(256); GetClassName(h, sb, sb.Capacity); return sb.ToString();
        }
        public static bool IsOurWindow(IntPtr h)
        {
            if (h == IntPtr.Zero) return false;
            GetWindowThreadProcessId(h, out uint pid); return pid == OwnPid;
        }
        static INPUT Key(int vk, bool up) => new INPUT { type = 1, u = new InputUnion { ki = new KEYBDINPUT { wVk = (ushort)vk, dwFlags = up ? 2u : 0u } } };
        // Ctrl+C를 대신 누른다 (선택한 글을 가져올 때)
        public static void SendCtrlC()
        {
            var a = new[] { Key(VK_CONTROL, false), Key(VK_C, false), Key(VK_C, true), Key(VK_CONTROL, true) };
            SendInput((uint)a.Length, a, Marshal.SizeOf(typeof(INPUT)));
        }
        // Win+H: Windows 10·11 내장 음성 입력을 켜고 끈다(누를 때마다 번갈아)
        public static void SendWinH()
        {
            var a = new[] { Key(0x5B, false), Key(0x48, false), Key(0x48, true), Key(0x5B, true) };
            SendInput((uint)a.Length, a, Marshal.SizeOf(typeof(INPUT)));
        }
        public static IntPtr MakeLParam(Point p) => (IntPtr)((p.Y << 16) | (p.X & 0xFFFF));
    }
}

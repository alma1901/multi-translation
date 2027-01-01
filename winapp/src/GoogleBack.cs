using System;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;

namespace MultiTran
{
    // 구글 계정 연결: 로그인은 기본 브라우저에서 하고, 끝나면 이 컴퓨터 안의 임시 주소(127.0.0.1)로 답을 받는다.
    // 바깥에서는 들어올 수 없고, 답을 받거나 5분이 지나면 닫는다. 답이 맞는지는 화면(state)이 확인한다.
    sealed class GoogleBack
    {
        TcpListener li; int n;
        public void Stop() { n++; var l = li; li = null; try { l?.Stop(); } catch { } }
        public async void Start(string url, string ok, string no, Action<string, bool> run)
        {
            Stop(); int me = n;
            if (!url.StartsWith("https://accounts.google.com/", StringComparison.Ordinal) || !url.Contains("redirect_uri=__R__")) return;
            try
            {
                var l = li = new TcpListener(IPAddress.Loopback, 0); l.Start();
                int port = ((IPEndPoint)l.LocalEndpoint).Port; string red = "http://127.0.0.1:" + port;
                Process.Start(new ProcessStartInfo(url.Replace("__R__", Uri.EscapeDataString(red))) { UseShellExecute = true });
                var _ = Task.Delay(300000).ContinueWith(t => { if (n == me) { Stop(); run("window.gaFail && gaFail('cancel')", false); } });
                while (n == me)
                {
                    var c = await l.AcceptTcpClientAsync();
                    var __ = Task.Run(async () =>
                    {
                        string q = null; try { q = await Take(c, ok ?? "", no ?? ""); } catch (Exception e) { Log.Write("구글 연결 답 받기: " + e.GetType().Name); } finally { c.Close(); }
                        if (q == null || n != me) return;
                        run("window.gaBack && gaBack(" + Json.Str(q) + ", " + Json.Str(red) + ")", true);
                        await Task.Delay(2000); if (n == me) Stop();
                    });
                }
            }
            catch (Exception e) { if (n == me) { Log.Write("구글 연결: " + e.GetType().Name); Stop(); run("window.gaFail && gaFail('net')", false); } }
        }
        static async Task<string> Take(TcpClient c, string ok, string no)
        {
            var s = c.GetStream(); var b = new byte[65536]; int k = 0; string t = "";
            while (k < b.Length && !t.Contains("\r\n\r\n"))
            {
                var rd = s.ReadAsync(b, k, b.Length - k); if (await Task.WhenAny(rd, Task.Delay(10000)) != rd) return null;
                int r = rd.Result; if (r <= 0) return null; k += r; t = Encoding.UTF8.GetString(b, 0, k);
            }
            int eol = t.IndexOf("\r\n", StringComparison.Ordinal); if (eol < 0) return null;
            var w = t.Substring(0, eol).Split(' ');
            string path = w.Length > 1 && w[0] == "GET" ? w[1] : "", q = path.StartsWith("/?", StringComparison.Ordinal) ? path.Substring(2) : "";
            bool hit = q.Contains("state=") && (q.Contains("code=") || q.Contains("error="));
            string body = hit ? "<!doctype html><meta charset=utf-8><meta name=viewport content=\"width=device-width\"><title>Multi_Tran</title><body style=\"font:18px/1.6 system-ui;text-align:center;padding:15vh 24px\"><h1>Multi_Tran</h1><p>" + WebUtility.HtmlEncode(q.Contains("error=") ? no : ok) + "</p>" : "";
            var bb = Encoding.UTF8.GetBytes(body);
            var h = Encoding.ASCII.GetBytes("HTTP/1.1 " + (hit ? "200 OK" : "404 Not Found") + "\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: " + bb.Length + "\r\nReferrer-Policy: no-referrer\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
            await s.WriteAsync(h, 0, h.Length); await s.WriteAsync(bb, 0, bb.Length); await s.FlushAsync();
            return hit ? q : null;
        }
    }
}

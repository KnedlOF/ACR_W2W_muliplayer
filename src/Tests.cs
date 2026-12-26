// The checks: real sockets on this PC, with test clients on good and bad lines. No game needed.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Threading;

namespace W2W
{
    public static class Tests
    {
        static int _bad; static readonly object L = new object();
        static void Is(bool good, string what) { lock (L) { Console.WriteLine((good ? "ok   " : "FAIL ") + what); if (!good) _bad++; } }
        static bool Wait(Func<bool> f, int ms = 4000) { var t = Clock.Ms + ms; while (Clock.Ms < t) { if (f()) return true; Thread.Sleep(5); } return f(); }
        static IPEndPoint To(Server s) { return new IPEndPoint(IPAddress.Loopback, s.Port); }
        static State At(double t, float x) { var s = new State { T = t }; s.Set(new float[] { x, 2, 3, 4, 5, 6, 700, 8, 9, 10, 11, 12, 13, 14, 5000, 0.5f, 0.25f, 3 }); return s; }

        static void Joining()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "abcde", "Ana")) using (var wrong = new Client(To(s), "XXXXX", "Eve"))
            {
                Is(Wait(() => a.Connected && a.Synced && a.Now().Players.Count == 1), "join: the code works, big or small letters"); Is(Wait(() => wrong.Error.Contains("code")) && !wrong.Connected, "join: a wrong code is refused");
                using (var b = new Client(To(s), "ABCDE", "Ana")) using (var c = new Client(To(s), "ABCDE", "Ž%s\n<b>")) using (var d = new Client(To(s), "ABCDE", new string('x', 90)))
                {
                    Is(Wait(() => a.Now().Players.Count == 4), "join: four fit"); using (var e = new Client(To(s), "ABCDE", "Five")) Is(Wait(() => e.Error.Contains("full")), "join: a fifth is told it's full");
                    var n = a.Now().Players.Select(p => p.Name).ToList(); Is(n.Distinct().Count() == 4 && n.Contains("Ana 2") && n.Contains("Žsb") && n.All(x => System.Text.Encoding.UTF8.GetByteCount(x) < 24), "join: names are cleaned and different: " + string.Join("|", n));
                }
                Is(Wait(() => a.Now().Players.Count == 1), "leave: the others see it at once");
            }
            using (var nobody = new Server(0, "A")) { var ep = To(nobody); nobody.Dispose(); using (var a = new Client(ep, "A", "x")) { Thread.Sleep(300); Is(!a.Connected && a.Error == "", "join: no host, it keeps trying"); } }
        }
        static void Lines()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bad line", false, new Line { Delay = 60, Jitter = 20, Loss = 0.05 }))
            {
                Is(Wait(() => a.Synced && b.Synced && b.Now().Players.Count == 2, 8000), "bad line: joins all the same"); Thread.Sleep(2500);
                // all clocks here are the same one, so the host's time minus ours must be nothing
                Is(Math.Abs(a.Offset) < 2, "clock: good line off by " + a.Offset.ToString("0.00") + " ms"); Is(Math.Abs(b.Offset) < 15, "clock: bad line off by " + b.Offset.ToString("0.00") + " ms"); Is(b.Ping > 110 && b.Ping < 190, "ping of the bad line: " + b.Ping.ToString("0"));
                int id = a.Id, got = 0; uint last = 0; double age = 0, back = 0; var until = Clock.Ms + 3000; double next = 0; int sent = 0;
                while (Clock.Ms < until) { if (Clock.Ms >= next) { next = Clock.Ms + 16; a.Move(At(Clock.Ms, sent++)); } State x; if (b.Cars().TryGetValue(id, out x) && x.Seq != last) { if (x.Seq < last) back++; last = x.Seq; got++; age += Clock.Ms + b.Offset - x.T; } Thread.Sleep(1); }
                Is(got > sent * 0.6, "cars: " + got + " of " + sent + " arrived over the bad line"); Is(back == 0, "cars: never an older place after a newer one"); Is(age / got > 55 && age / got < 110, "cars: " + (age / got).ToString("0") + " ms old on arrival");
                a.Move(At(Clock.Ms, float.NaN)); var evil = At(Clock.Ms, 1); evil.Vx = 9e6f; a.Move(evil); Thread.Sleep(250); State y; Is(b.Cars().TryGetValue(id, out y) && y.Sane(), "cars: nonsense isn't passed on");
            }
        }
        static void Garbage()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var u = new UdpClient())
            {
                Wait(() => a.Synced); var r = new Random(3); for (int i = 0; i < 20000; i++) { var b = new byte[r.Next(0, 300)]; r.NextBytes(b); if (b.Length > 4 && i % 2 == 0) { b[0] = (byte)'W'; b[1] = (byte)'2'; b[2] = 1; b[3] = (byte)r.Next(0, 12); } u.Send(b, b.Length, To(s)); if (i % 200 == 0) Thread.Sleep(1); }
                Thread.Sleep(300); var n = a.Now().Players; Is(a.Connected && n.Count == 1 && n[0].Name == "Ana", "garbage: 20000 broken packets change nothing"); a.Tell("A/B", "X", true, 0, -1); Is(Wait(() => a.Now().Players[0].Stage == "X"), "garbage: the host still answers");
            }
        }
        static void Race()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor"))
            {
                s.Lead = 700; Wait(() => b.Synced); a.Tell("A/A", "One", true, 0, -1); b.Tell("B/B", "Two", true, 0, -1); Is(Wait(() => s.Waiting().Contains("another stage")), "race: another stage is noticed"); Thread.Sleep(500); Is(a.Now().Phase == Phase.Lobby, "race: and it doesn't start");
                b.Begin(); Thread.Sleep(300); Is(a.Now().Phase == Phase.Lobby, "race: only the host can start it"); b.Tell("B/B", "One", true, 0, -1); Is(Wait(() => a.Now().Phase == Phase.Countdown, 6000), "race: starts by itself when all are there"); var l = a.Now(); Is(l.Race == 1 && l.Of(a.Id).Slot == 0 && l.Of(b.Id).Slot == 1, "race: the host is first on the grid");
                Is(Math.Abs((a.Now().Go - a.HostNow) - (b.Now().Go - b.HostNow)) < 3, "race: the same GO for both"); b.Tell("B/B", "One", true, 1, 5); Thread.Sleep(300); Is(a.Now().Of(b.Id).Finish < 0, "race: nobody finishes before GO");
                b.Tell("B/B", "One", true, 1, -1); Is(Wait(() => a.Now().Phase == Phase.Racing), "race: runs"); b.Tell("B/B", "One", true, 1, 61000); Is(Wait(() => a.Now().Of(b.Id).Finish == 61000) && a.Now().Phase == Phase.Racing, "race: one is in, the other still drives"); a.Tell("A/A", "One", true, 1, 62000); Is(Wait(() => a.Now().Phase == Phase.Results), "race: results when all are in");
                a.Begin(); Is(Wait(() => a.Now().Race == 2 && a.Now().Phase == Phase.Countdown), "race: another one"); Thread.Sleep(300); Is(a.Now().Race == 2, "race: three asks are one start"); Is(a.Now().Of(b.Id).Slot == 0 && a.Now().Of(b.Id).Finish < 0, "race: the winner is first on the next grid");
                s.Order = 2; Wait(() => a.Now().Race == 2 && a.Now().Phase == Phase.Racing); a.Tell("A/A", "One", true, 2, 100); b.Tell("B/B", "One", true, 2, 200); Is(Wait(() => a.Now().Phase == Phase.Results), "race: the second is over"); int first = a.Now().Of(a.Id).Slot; s.Up(first == 1 ? a.Id : b.Id); Is(Wait(() => a.Now().Of(a.Id).Slot == 1 - first), "grid: the host moves a player up"); a.Begin(); Is(Wait(() => a.Now().Race == 3) && a.Now().Of(a.Id).Slot == 1 - first, "grid: and that order stays"); s.Up(a.Id); Thread.Sleep(150); Is(a.Now().Of(a.Id).Slot == 1 - first, "grid: not while a race is on");
                s.Order = 1; var got = new HashSet<int>(); for (int i = 0; i < 40; i++) { s.Start(); var want = 4 + i; Wait(() => a.Now().Race == want); var o = a.Now(); got.Add(o.Of(a.Id).Slot); if (o.Of(a.Id).Slot == o.Of(b.Id).Slot) got.Add(99); } Is(got.Count == 2 && !got.Contains(99), "grid: by lot, both come first at times");
                s.Pick("Alsace/AlsaceS2MunsterFullReverse"); Is(Wait(() => b.Now().Stage == "Alsace/AlsaceS2MunsterFullReverse"), "stage: the guests hear what the host picked"); s.Pick("no | good"); Is(Wait(() => b.Now().Stage == ""), "stage: nonsense isn't passed on");
                a.Tell("", "", false, 2, -1); b.Tell("", "", false, 2, -1); Is(Wait(() => a.Now().Phase == Phase.Lobby), "race: back to the lobby when all have left the stage");
            } }
        }
        static void Files()
        {
            var ck = new GameClock(); double ct = 0; for (int i = 0; i < 100; i++) { ct += 16; ck.Take(ct + 500 + i % 3, ct); } Is(Math.Abs(ck.Off - 500) < 1, "game clock: found"); ck.Take(ct + 2000, ct); Is(Math.Abs(ck.Off - 500) < 1, "game clock: a stutter of 1.5 s doesn't move it"); for (int i = 0; i < 30; i++) { ct += 16; ck.Take(ct + 90000, ct); } Is(Math.Abs(ck.Off - 90000) < 1, "game clock: a new one is followed");
            var dir = Path.Combine(Path.GetTempPath(), "w2wtest" + System.Diagnostics.Process.GetCurrentProcess().Id); Directory.CreateDirectory(dir); try
            {
                using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bor")) using (var br = new Bridge(dir))
                {
                    Wait(() => a.Synced && b.Synced); a.Tell("A/A", "One", true, 0, -1); s.Auto = false; s.Lead = 0; b.Tell("SkodaFabiaRSRally2/SkodaFabiaRSRally2", "One", true, 0, -1); Wait(() => a.Now().Players.Count(p => p.OnStage) == 2); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); b.Tell("SkodaFabiaRSRally2/SkodaFabiaRSRally2", "One", true, 1, -1, new[] { 61.5f, -1, -1, -1, -1, -1 }); b.Move(At(Clock.Ms, 77)); Wait(() => a.Now().Of(b.Id).Splits[0] > 0); Wait(() => a.Cars().Count == 1 && a.Now().Players.All(p => p.OnStage)); br.Write(a, true, "Živjo"); File.Copy(Path.Combine(dir, "in.bin"), "build\\sample_in.bin", true);
                    Is(new FileInfo("build\\sample_in.bin").Length == Bridge.InSize, "files: the game's file has its size"); Is(br.Read() == null, "files: nothing from the game yet");
                    var road = Path.Combine(dir, "road.txt"); var lines = new List<string> { "One 5000.0 80000.0 7000.0 80000.0" }; for (int i = 0; i < 400; i++) lines.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture, "{0:0.0} {1:0.0} 0.0", i * 300.0, 2000 * Math.Sin(i / 30.0))); File.WriteAllText(road, string.Join("\n", lines) + "\n"); Is(Road.Load(road, "One") == null, "files: a road that is still being written is left alone"); File.AppendAllText(road, "end\n"); var r = Road.Load(road, "One"); Is(r != null && r.Marks.Length == 2 && r.P.Count == 400 && Road.Load(road, "Two") == null, "files: the road is read, only for its own stage");
                    // a test driver over a bad line, on that road
                    var g = new FromGame { OnStage = true, Stage = "One" }; s.Auto = false; using (var bot = new Bot(To(s), "ABCDE", 0, new Line { Delay = 40, Jitter = 10, Loss = 0.02 }, () => g, x => r)) { Is(Wait(() => a.Now().Players.Any(p => p.Bot && p.OnStage)), "test driver: is on the stage"); s.Lead = 500; s.Start(); Thread.Sleep(3500); int id = bot.Client.Id; State q; Is(a.Cars().TryGetValue(id, out q) && q.Vx > 800 && q.S > r.Line - 4000, "test driver: drives off, " + (q.Vx * 0.036).ToString("0")  + " km/h after 3 s"); Is(Wait(() => a.Now().Of(id).Splits[0] > 0, 6000) && a.Now().Of(id).Splits[1] < 0, "test driver: its first sector time arrives"); }
                }
            }
            finally { foreach (var f in Directory.GetFiles(dir)) File.Delete(f); Directory.Delete(dir); }
        }
        static void Menu()
        {
            var ask = new byte[20]; ask[1] = 1; ask[4] = 0x21; ask[5] = 0x12; ask[6] = 0xA4; ask[7] = 0x42; ask[9] = 7; var mir = new byte[32]; Array.Copy(ask, mir, 20); mir[0] = 1; mir[1] = 1; mir[3] = 12; mir[21] = 0x20; mir[23] = 8; mir[25] = 1; mir[28] = 203 ^ 0x21; mir[29] = 0 ^ 0x12; mir[30] = 113 ^ 0xA4; mir[31] = 9 ^ 0x42; Is(Server.Mirrored(mir, 32, ask) == "203.0.113.9", "public address: read"); mir[9] = 8; Is(Server.Mirrored(mir, 32, ask) == null && Server.Mirrored(new byte[5], 5, ask) == null, "public address: somebody else's answer is refused");
            string code; List<string> at; int port; Is(Invitation.Read("hey! ACR W2W K3F7P 192.168.1.20,100.90.1.2:27961\r\n".Substring(5), out code, out at, out port) && code == "K3F7P" && at.Count == 2 && at[1] == "100.90.1.2" && port == 27961, "invitation: read back");
            Is(Invitation.Read("my.house.net k3f7p", out code, out at, out port) && code == "K3F7P" && at[0] == "my.house.net" && port == Wire.Port, "invitation: written by hand"); Is(!Invitation.Read("192.168.1.20", out code, out at, out port) && !Invitation.Read("", out code, out at, out port) && !Invitation.Read(null, out code, out at, out port) && !Invitation.Read("K3F7P ../x.y/z", out code, out at, out port), "invitation: anything else is refused");
            var d = Path.GetFullPath("build\\menu"); if (Directory.Exists(d)) Directory.Delete(d, true); Directory.CreateDirectory(d + "\\net"); InGame.Start(d + "\\net"); var ui = d + "\\link\\ui.txt";
            Func<string> says = () => { try { return File.ReadAllText(ui); } catch (IOException) { return ""; } }; Action<string> order = s => { Wait(() => !File.Exists(d + "\\link\\cmd.txt")); File.WriteAllText(d + "\\link\\cmd.tmp", s + "\n"); File.Move(d + "\\link\\cmd.tmp", d + "\\link\\cmd.txt"); };
            Is(Wait(() => says().Contains("state|off")), "menu: starts with nothing"); order("host|Ana"); Is(Wait(() => says().Contains("state|host") && says().Contains("p|Ana|")), "menu: hosting"); order("bots|2"); Is(Wait(() => says().Contains("p|Test driver 2|")), "menu: test drivers come");
            var mine = says().Split('\n').First(l => l.StartsWith("code|")).Substring(5); order("gap|30\nauto|0"); Is(Wait(() => says().Contains("gap|30") && says().Contains("auto|0")), "menu: rules"); order("leave"); Is(Wait(() => says().Contains("state|off")), "menu: leaving");
            order("join|Bor|nonsense"); Is(Wait(() => says().Contains("right yet")), "menu: a wrong invitation is explained");
            using (var v = new Server(0, "ABCDE")) { order("join|Bor|ACR W2W ABCDE 127.0.0.1:" + v.Port); Is(Wait(() => says().Contains("state|guest") && says().Contains("p|Bor|")), "menu: joining"); order("leave"); Wait(() => says().Contains("state|off")); order("join|Bor|ACR W2W XXXXX 127.0.0.1:" + v.Port); Is(Wait(() => says().Contains("code")), "menu: a wrong code is explained"); }
            InGame.Stop();
        }
        public static int Main(string[] only)
        {
            Directory.CreateDirectory("build"); var all = new Action[] { Joining, Lines, Garbage, Race, Files, Menu }.Where(t => only.Length == 0 || only.Contains(t.Method.Name)).Select(t => new Thread(() => { try { t(); } catch (Exception e) { Is(false, t.Method.Name + ": " + e); } })).ToList(); all.ForEach(t => t.Start()); all.ForEach(t => t.Join()); Console.WriteLine(_bad == 0 ? "All fine." : _bad + " failed."); return _bad;
        }
    }
}

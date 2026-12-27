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
        static State At(double t, float x) { var s = new State { T = t }; s.Set(new float[] { x, 2, 3, 4, 5, 6, 700, 8, 9, 10, 11, 12, 13, 14, 5000, 0.5f, 0.25f, 3 }); s.Live = Enumerable.Range(1, 12).Select(i => (byte)(i * 20)).ToArray(); return s; }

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
                b.Tell("B/B", "One", true, 1, -1); Is(Wait(() => a.Now().Phase == Phase.Racing), "race: runs"); b.Tell("B/B", "One", true, 1, 61000, null, null, true); Is(Wait(() => a.Now().Of(b.Id).Finish == 61000) && a.Now().Phase == Phase.Racing, "race: one is in, the other still drives"); a.Tell("A/A", "One", true, 1, 62000, null, null, true); Is(Wait(() => a.Now().Phase == Phase.Results), "race: results when all are in");
                a.Begin(); Is(Wait(() => a.Now().Race == 2 && a.Now().Phase == Phase.Countdown), "race: another one"); Thread.Sleep(300); Is(a.Now().Race == 2, "race: three asks are one start"); Is(a.Now().Of(b.Id).Slot == 0 && a.Now().Of(b.Id).Finish < 0, "race: the winner is first on the next grid");
                s.Order = 2; Wait(() => a.Now().Race == 2 && a.Now().Phase == Phase.Racing); a.Tell("A/A", "One", true, 2, 100, null, null, true); b.Tell("B/B", "One", true, 2, 200, null, null, true); Is(Wait(() => a.Now().Phase == Phase.Results), "race: the second is over"); int first = a.Now().Of(a.Id).Slot; s.Up(first == 1 ? a.Id : b.Id); Is(Wait(() => a.Now().Of(a.Id).Slot == 1 - first), "grid: the host moves a player up"); s.Order = 0; s.Place(a.Id, 0); Is(Wait(() => a.Now().Of(a.Id).Slot == 0 && a.Now().Of(b.Id).Slot == 1) && s.Order == 2, "grid: the host drags a player to the front"); s.Place(a.Id, 9); Is(Wait(() => a.Now().Of(a.Id).Slot == 1), "grid: and to the end"); s.Place(77, 0); s.Up(first == 1 ? a.Id : b.Id); if (a.Now().Of(a.Id).Slot != 1 - first) { Wait(() => a.Now().Of(a.Id).Slot == 1 - first, 300); s.Place(a.Id, 1 - first); Wait(() => a.Now().Of(a.Id).Slot == 1 - first); } a.Begin(); Is(Wait(() => a.Now().Race == 3) && a.Now().Of(a.Id).Slot == 1 - first, "grid: and that order stays"); s.Up(a.Id); Thread.Sleep(150); Is(a.Now().Of(a.Id).Slot == 1 - first, "grid: not while a race is on");
                s.Order = 1; var got = new HashSet<int>(); for (int i = 0; i < 40; i++) { s.Start(); var want = 4 + i; Wait(() => a.Now().Race == want); var o = a.Now(); got.Add(o.Of(a.Id).Slot); if (o.Of(a.Id).Slot == o.Of(b.Id).Slot) got.Add(99); } Is(got.Count == 2 && !got.Contains(99), "grid: by lot, both come first at times");
                s.Pick("Alsace/AlsaceS2MunsterFullReverse"); Is(Wait(() => b.Now().Stage == "Alsace/AlsaceS2MunsterFullReverse"), "stage: the guests hear what the host picked"); s.Pick("no | good"); Is(Wait(() => b.Now().Stage == ""), "stage: nonsense isn't passed on");
                a.Tell("", "", false, 2, -1); b.Tell("", "", false, 2, -1); Is(Wait(() => a.Now().Phase == Phase.Lobby), "race: back to the lobby when all have left the stage");
            } }
        }
        static void Files()
        {
            var ck = new GameClock(); double ct = 0; for (int i = 0; i < 100; i++) { ct += 16; ck.Take(ct + 500 + i % 3, ct); } Is(Math.Abs(ck.Off - 500) < 1, "game clock: found"); ck.Take(ct + 2000, ct); Is(Math.Abs(ck.Off - 500) < 1, "game clock: a stutter of 1.5 s doesn't move it"); for (int i = 0; i < 30; i++) { ct += 16; ck.Take(ct + 90000, ct); } Is(Math.Abs(ck.Off - 90000) < 1, "game clock: a new one is followed");
            ck.Take(ct + 90016, 5); Is(Math.Abs(ck.Off - (ct + 90011)) < 1 && !ck.Sure, "game clock: back at 0, a new one at once"); double cn = ct + 90016, cg = 5; for (int i = 0; i < 20; i++) ck.Take(cn += 16, cg += 16); var c0 = ck.Off; cn += 700; for (int i = 0; i < 13; i++) ck.Take(cn += 16, cg += 16); Is(Math.Abs(ck.Off - c0 - 700) < 1, "game clock: time the game lost while loading is noticed in a dozen pictures");
            var cr = new Random(5); double worst = 0, was = ck.Off; for (int i = 0; i < 3000; i++) { ck.Take((cn += 16) + 5 + cr.NextDouble() * 30, cg += 16); worst = Math.Max(worst, Math.Abs(ck.Off - was)); was = ck.Off; } Is(worst < 0.5, "game clock: uneven pictures move it by " + worst.ToString("0.00") + " ms at most");
            var dir = Path.Combine(Path.GetTempPath(), "w2wtest" + System.Diagnostics.Process.GetCurrentProcess().Id); Directory.CreateDirectory(dir); try
            {
                using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bor")) using (var br = new Bridge(dir))
                {
                    Wait(() => a.Synced && b.Synced); a.Tell("A/A", "One", true, 0, -1); s.Auto = false; s.Lead = 0; b.Tell("SkodaFabiaRSRally2/SkodaFabiaRSRally2", "One", true, 0, -1); Wait(() => a.Now().Players.Count(p => p.OnStage) == 2); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); b.Tell("SkodaFabiaRSRally2/SkodaFabiaRSRally2", "One", true, 1, 65000, new[] { 61.5f, -1, -1, -1, -1, -1 }, Hurt(), true); b.Move(At(Clock.Ms, 77)); Wait(() => a.Now().Of(b.Id).Home); Wait(() => a.Cars().Count == 1 && a.Now().Players.All(p => p.OnStage)); br.Write(a, true, "Živjo"); File.Copy(Path.Combine(dir, "in.bin"), "build\\sample_in.bin", true);
                    Is(new FileInfo("build\\sample_in.bin").Length == Bridge.InSize, "files: the game's file has its size"); Is(br.Read() == null, "files: nothing from the game yet");
                    var ob = new byte[Bridge.OutSize]; ob[0] = ob[Bridge.OutSize - 4] = 9; BitConverter.GetBytes(12.5).CopyTo(ob, 4); ob[12] = 1; ob[13] = 3; ob[17] = 2; BitConverter.GetBytes(-1.0).CopyTo(ob, 21); System.Text.Encoding.ASCII.GetBytes("One").CopyTo(ob, 29); System.Text.Encoding.ASCII.GetBytes("A/B").CopyTo(ob, 93); for (int i = 0; i < 24; i++) BitConverter.GetBytes(i + 0.5f).CopyTo(ob, 157 + i * 4); Hurt().CopyTo(ob, 253); ob[285] = 1; At(0, 0).Live.CopyTo(ob, 286);
                    using (var of = new FileStream(Path.Combine(dir, "out.bin"), FileMode.Open, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) of.Write(ob, 0, ob.Length); File.WriteAllBytes("build\\sample_out.bin", ob); var og = br.Read(); Is(og != null && og.Seq == 9 && og.Time == 12.5 && og.Stage == "One" && og.Car == "A/B" && og.S.Lamps == 17.5f && og.Splits[5] == 23.5f && og.Damage.SequenceEqual(Hurt()) && og.Home && og.S.Live.SequenceEqual(At(0, 0).Live), "files: the game's words are read, damage and all");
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
            var mine = says().Split('\n').First(l => l.StartsWith("code|")).Substring(5); order("gap|30\nauto|0"); Is(Wait(() => says().Contains("gap|30") && says().Contains("auto|0")), "menu: rules"); order("bots|1|echobad"); Is(Wait(() => says().Contains("bots|1\n") && says().Contains("p|Test driver 1|") && !says().Contains("p|Test driver 2|")), "menu: other test drivers"); order("leave"); Is(Wait(() => says().Contains("state|off")), "menu: leaving");
            order("join|Bor|nonsense"); Is(Wait(() => says().Contains("right yet")), "menu: a wrong invitation is explained");
            using (var v = new Server(0, "ABCDE")) { order("join|Bor|ACR W2W ABCDE 127.0.0.1:" + v.Port); Is(Wait(() => says().Contains("state|guest") && says().Contains("p|Bor|")), "menu: joining"); order("leave"); Wait(() => says().Contains("state|off")); order("join|Bor|ACR W2W XXXXX 127.0.0.1:" + v.Port); Is(Wait(() => says().Contains("code")), "menu: a wrong code is explained"); }
            InGame.Stop();
        }
        static byte[] Hurt() { return Enumerable.Range(1, Player.Hurt).Select(i => (byte)(i * 7)).ToArray(); }
        /// <summary>Silent for longer than anybody waits, and back: the same player on the same seat.</summary>
        static void Silence()
        {
            var bad = new Line(); var worse = new Line();
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor", false, bad)) { Wait(() => b.Synced); using (var c = new Client(To(s), "ABCDE", "Cene", false, worse))
            {
                s.Auto = false; s.Lead = 0; Wait(() => c.Synced && a.Now().Players.Count == 3); int id = b.Id, slot = a.Now().Of(id).Slot, cid = c.Id; foreach (var x in new[] { a, b, c }) x.Tell("A/A", "One", true, 0, -1); Wait(() => a.Now().Players.All(p => p.OnStage)); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); slot = a.Now().Of(id).Slot;
                c.Tell("A/A", "One", true, 1, 500, null, null, true); Wait(() => a.Now().Of(cid).Finish > 0); for (int i = 0; i < 100; i++) c.Move(At(Clock.Ms, i)); Wait(() => a.Cars().ContainsKey(cid));
                bad.Loss = worse.Loss = 1; Thread.Sleep(2000); // Cene's game crashed: a new client from the same PC
                using (var c2 = new Client(To(s), "ABCDE", "Cene"))
                {
                    Is(Wait(() => c2.Synced) && c2.Id == cid && a.Now().Players.Count == 3 && a.Now().Of(cid).Name == "Cene" && a.Now().Of(cid).Finish == 500, "silence: back after a crash, the same number and time"); c2.Tell("A/A", "One", true, 1, 500, null, null, true); c2.Move(At(Clock.Ms, 4242)); State q; Is(Wait(() => a.Cars().TryGetValue(cid, out q) && q.X == 4242, 500), "silence: and is seen from the first word");
                    Is(Wait(() => b.Lost), "silence: the silent one knows it"); a.Tell("A/A", "One", true, 1, 600, null, null, true); Thread.Sleep(500); Is(a.Now().Phase == Phase.Racing, "silence: the race waits a little"); Is(Wait(() => a.Now().Phase == Phase.Results, 8000), "silence: but not for ever"); Is(a.Now().Of(id) != null && !a.Now().Of(id).OnStage, "silence: the seat stays");
                    Thread.Sleep(6000); bad.Loss = 0; Is(Wait(() => a.Now().Of(id) != null && a.Now().Of(id).OnStage) && b.Id == id && b.Error == "" && a.Now().Of(id).Slot == slot && a.Now().Of(id).Name == "Bor", "silence: 15 s later on the same seat"); b.Move(At(Clock.Ms, 777)); Is(Wait(() => a.Cars().TryGetValue(id, out q) && q.X == 777, 500), "silence: and seen again");
                    worse.Loss = 0; Is(Wait(() => a.Now().Players.Count == 4) && Wait(() => c.Id != cid) && c.Id == a.Now().Players.First(p => p.Name == "Cene 2").Id, "silence: who lost their seat to themselves gets another");
                }
                s.Dispose(); Is(Wait(() => a.Error.Contains("closed") && b.Error.Contains("closed"), 500), "silence: a host who leaves says so");
            } } }
            // a router gives a new port in the middle of a race
            using (var s = new Server(0, "ABCDE")) using (var u = new UdpClient()) using (var u2 = new UdpClient())
            {
                var from = new IPEndPoint(IPAddress.Any, 0); u.Client.ReceiveTimeout = u2.Client.ReceiveTimeout = 1000; var j = Wire.Pack(Wire.Kind.Join, w => { w.Write(77u); w.Write("ABCDE"); w.Write("Ana"); w.Write(false); }); u.Send(j, j.Length, To(s)); var r = u.Receive(ref from); uint token = BitConverter.ToUInt32(r, 9);
                var ping = Wire.Pack(Wire.Kind.Ping, w => { w.Write(token); w.Write(5.0); w.Write(0f); }); u2.Send(ping, ping.Length, To(s)); bool pong = false, lobby = false; try { for (int i = 0; i < 5; i++) { r = u2.Receive(ref from); pong |= r[3] == (byte)Wire.Kind.Pong; lobby |= r[3] == (byte)Wire.Kind.Lobby; } } catch (SocketException) { } Is(pong && lobby, "silence: a new port at the router is followed");
            }
        }
        /// <summary>The game's side without the game: writes out.bin 60 times a second with a clock of its own, and looks at in.bin as the game does.</summary>
        class Pretend : IDisposable
        {
            const int Car = 177; readonly FileStream _o, _i; double _zero = Clock.Ms - 5000, _new = Clock.Ms; uint _seq; public bool On = true; public float Speed = 4000; readonly byte[] _b = new byte[Bridge.InSize];
            public Pretend(string dir) { _o = new FileStream(Path.Combine(dir, "out.bin"), FileMode.Open, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete, 1); _i = new FileStream(Path.Combine(dir, "in.bin"), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1); }
            public void Restart() { _zero = _new = Clock.Ms; }
            public void Picture()
            {
                var m = new MemoryStream(new byte[Bridge.OutSize]); var w = new BinaryWriter(m); var now = Clock.Ms; w.Write(++_seq); w.Write((now - _zero) / 1000); w.Write((byte)(On ? 1 : 0)); w.Write(0u); w.Write(0u); w.Write(-1.0); var t = new byte[128]; if (On) { t[0] = (byte)'X'; t[64] = (byte)'A'; } w.Write(t);
                var f = new float[24]; f[0] = (float)(now * Speed / 1000 % 1e6); f[6] = Speed; foreach (var x in f) w.Write(x); w.Flush(); m.Position = Bridge.OutSize - 4; w.Write(_seq); w.Flush(); _o.Position = 0; _o.Write(m.ToArray(), 0, Bridge.OutSize); _o.Flush();
            }
            /// <summary>0 no news, 1 the other car isn't there, 2 it is; off: how many cm from where it really is.</summary>
            public int Look(out double off)
            {
                off = 0; _i.Position = 0; if (_i.Read(_b, 0, _b.Length) < _b.Length || BitConverter.ToUInt32(_b, 0) != BitConverter.ToUInt32(_b, _b.Length - 4) || Clock.Ms - _new < 60) return 0; if (_b[Car] != 2) return 1; var now = Clock.Ms; var age = (now - _zero) / 1000 - BitConverter.ToDouble(_b, Car + 108); if (age > 3) return 1;
                off = Math.Abs(BitConverter.ToSingle(_b, Car + 116) + BitConverter.ToSingle(_b, Car + 140) * age - now * Speed / 1000 % 1e6); if (off > 5e5) off = Math.Abs(off - 1e6); return 2;
            }
            public void Dispose() { _o.Dispose(); _i.Dispose(); }
        }
        /// <summary>Two whole sides, each with a game of its own: is the other car always there, and where it should be?</summary>
        static void Flicker()
        {
            var root = Path.Combine(Path.GetTempPath(), "w2wflick" + System.Diagnostics.Process.GetCurrentProcess().Id); var d1 = root + "a"; var d2 = root + "b";
            try
            {
                var s = new Server(0, "ABCDE"); s.Auto = false; using (var b1 = new Bridge(d1)) using (var b2 = new Bridge(d2)) using (var g1 = new Pretend(d1)) using (var g2 = new Pretend(d2)) using (var one = new Session(b1, s, new Client(To(s), "ABCDE", "Ana"))) using (var two = new Session(b2, null, new Client(To(s), "ABCDE", "Bor", false, new Line { Delay = 60, Jitter = 20, Loss = 0.05 })))
                {
                    Func<int, Action<int>, string> run = (ms, each) =>
                    {
                        int seen1 = 0, seen2 = 0, gone = 0; double worst = 0, off; var end = Clock.Ms + ms; for (int i = 0; Clock.Ms < end; i++) { each(i); g1.Picture(); g2.Picture(); Thread.Sleep(8); int x = g1.Look(out off); if (x == 2) seen1++; if (x == 1) gone++; worst = Math.Max(worst, off); x = g2.Look(out off); if (x == 2) seen2++; if (x == 1) gone++; worst = Math.Max(worst, off); Thread.Sleep(7); }
                        return (gone == 0 && seen1 > 50 && seen2 > 50 && worst < 250 ? "good" : "bad") + ", seen " + seen1 + " and " + seen2 + " times, gone " + gone + ", " + worst.ToString("0") + " cm off at worst";
                    };
                    run(4000, i => { }); var r = run(4000, i => { }); Is(r.StartsWith("good"), "seen: quiet drive over a bad line: " + r); r = run(6000, i => { if (i % 50 == 25) g1.Restart(); if (i % 70 == 35) g2.Restart(); }); Is(r.StartsWith("good"), "seen: both games start their clocks again and again: " + r);
                    r = run(6000, i => { g1.On = i % 60 > 15; g2.On = i % 75 > 15; }); g1.On = g2.On = true; Is(r.StartsWith("good"), "seen: a game that is off the stage for a moment: " + r); r = run(5000, i => { if (i % 40 == 20) Thread.Sleep(250); }); Is(r.StartsWith("good"), "seen: stutters: " + r);
                }
            }
            finally { foreach (var d in new[] { d1, d2 }) if (Directory.Exists(d)) Directory.Delete(d, true); }
        }
        static void Clocks()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) using (var b = new Client(To(s), "ABCDE", "Bor", false, new Line { Delay = 40, Jitter = 60, Loss = 0.05 })) using (var m = new Client(To(s), "ABCDE", "Mixed", false, new Line { Delay = 5, Jitter = 500 }))
            {
                Is(Wait(() => a.Synced && b.Synced && m.Synced, 9000), "clocks: all there"); a.Tell("A/A", "One", true, 0, -1); s.Auto = false; uint high = 0; int back = 0; var end = Clock.Ms + 4000; double next = 0; while (Clock.Ms < end) { if (Clock.Ms > next) { next = Clock.Ms + 150; s.Start(); } var r = m.Now().Race; if (r < high) back++; high = Math.Max(high, r); Thread.Sleep(2); } Is(high > 10 && back == 0, "clocks: late packets don't bring an old race back (" + high + " races)");
                double was = b.Offset, at = Clock.Ms, worst = 0; end = Clock.Ms + 5000; while (Clock.Ms < end) { Thread.Sleep(5); var o = b.Offset; var n = Clock.Ms; worst = Math.Max(worst, Math.Abs(o - was) - (n - at) * 0.0101); was = o; at = n; } Is(worst < 0.05, "clocks: the host's time never jumps on an uneven line"); Is(Math.Abs(b.Offset) < 40, "clocks: off by " + b.Offset.ToString("0.0") + " ms there");
                var nan = At(Clock.Ms, 55); nan.Rpm = float.NaN; nan.Ax = float.PositiveInfinity; a.Move(nan); State q; Is(Wait(() => b.Cars().TryGetValue(a.Id, out q) && q.X == 55 && q.Rpm == 0 && q.Ax == 0, 1000), "clocks: a broken rev counter doesn't hide the car");
                // a player whose time is a minute off
                end = Clock.Ms + 3000; double last = 0, uneven = 0; uint seq = 0; bool good = false; while (Clock.Ms < end) { a.Move(At(Clock.Ms - 60000, 1)); Thread.Sleep(10); if (b.Cars().TryGetValue(a.Id, out q) && q.Seq != seq) { good = Math.Abs(b.HostNow - q.T) < 500; if (good && last > 0 && Clock.Ms > end - 1200) uneven = Math.Max(uneven, q.T - last); seq = q.Seq; last = q.T; } } Is(good && uneven < 300, "clocks: a time that is a minute off is put right, and stays even");
                // a number that goes to somebody else
                using (var c = new Client(To(s), "ABCDE", "Old")) { Wait(() => c.Synced); int id = c.Id; for (int i = 0; i < 300; i++) c.Move(At(Clock.Ms, 1)); Wait(() => a.Cars().ContainsKey(id)); c.Dispose(); using (var d = new Client(To(s), "ABCDE", "New")) { Wait(() => d.Synced); d.Move(At(Clock.Ms, 99)); Is(Wait(() => a.Cars().TryGetValue(id, out q) && q.X == 99, 500) && d.Id == id, "clocks: a new player with an old number is seen at once"); } }
            }
        }
        static void Home()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana")) { Wait(() => a.Synced); using (var b = new Client(To(s), "ABCDE", "Bor", false, new Line { Delay = 20, Jitter = 20, Loss = 0.1 })) using (var c = new Client(To(s), "ABCDE", "Cene"))
            {
                s.Auto = false; s.Lead = 0; Wait(() => b.Synced && c.Synced); a.Tell("A/A", "One", true, 0, -1); c.Tell("A/A", "One", true, 0, -1); b.Tell("A/A", "One", true, 0, -1, null, Hurt()); Is(Wait(() => a.Now().Of(b.Id) != null && a.Now().Of(b.Id).Damage.SequenceEqual(Hurt())) && a.Now().Of(c.Id).Damage.All(x => x == 0), "damage: arrives, also over a bad line"); Wait(() => a.Now().Players.All(p => p.OnStage));
                Action<Client, uint, bool> fin = (x, race, home) => x.Tell("A/A", "One", true, race, 1000 + x.Id, null, Hurt(), home); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); a.Tell("A/A", "One", true, 1, -1, null, null, true); Thread.Sleep(400); Is(!a.Now().Of(a.Id).Home, "marshal: not before the finish"); fin(a, 1, true); fin(b, 1, true); fin(c, 1, false);
                Is(Wait(() => a.Now().Players.All(p => p.Finish > 0) && a.Now().Of(b.Id).Home && a.Now().Of(a.Id).Home), "marshal: two are there"); Thread.Sleep(400); Is(a.Now().Phase == Phase.Racing && !a.Now().Of(c.Id).Home, "marshal: no results while one still drives there"); fin(c, 1, true); Is(Wait(() => a.Now().Phase == Phase.Results), "marshal: all there, results");
                s.Start(); Is(Wait(() => a.Now().Race == 2) && a.Now().Players.All(p => !p.Home && p.Finish < 0) && a.Now().Of(b.Id).Damage.SequenceEqual(Hurt()), "marshal: a new race forgets it, but not the damage"); s.Patience = 1500; Wait(() => a.Now().Phase == Phase.Racing); fin(a, 2, true); fin(b, 2, true); Thread.Sleep(2000); Is(a.Now().Phase == Phase.Racing, "marshal: the wait begins with the last one in"); var t = Clock.Ms; fin(c, 2, false); Is(Wait(() => a.Now().Phase == Phase.Results) && Clock.Ms - t > 1400, "marshal: who never goes there doesn't stop the results"); s.Patience = 120000;
                s.Start(); Wait(() => a.Now().Race == 3 && a.Now().Phase == Phase.Racing); fin(a, 3, true); fin(b, 3, true); Wait(() => a.Now().Of(b.Id).Home); c.Dispose(); Is(Wait(() => a.Now().Phase == Phase.Results), "marshal: who leaves ends the wait");
                var r = new Road { Stage = "One", Line = 3000, Finish = 8000 }; for (int i = 0; i < 300; i++) r.P.Add(new[] { i * 300.0, 0, 0 }); var g = new FromGame { OnStage = true, Stage = "One" }; using (var bot = new Bot(To(s), "ABCDE", 0, null, () => g, x => r)) { Wait(() => a.Now().Players.Any(p => p.Bot && p.OnStage)); s.Start(); Is(Wait(() => a.Now().Of(bot.Client.Id).Finish > 0, 15000) && !a.Now().Of(bot.Client.Id).Home, "marshal: a test driver is in"); Is(Wait(() => a.Now().Of(bot.Client.Id).Home, 15000), "marshal: and stops there"); }
            } }
            var l = new Lobby { Stage = new string('s', 63) }; for (int i = 0; i < Wire.Most; i++) l.Players.Add(new Player { Name = new string('n', 23), Car = new string('c', 63), Stage = new string('s', 63) }); int size = Wire.Pack(Wire.Kind.Lobby, l.Write).Length; Is(size < 1200, "packets: four players are " + size + " bytes at most");
        }
        static void Knock()
        {
            // the bot stands at 0,0 facing +Y; a car comes from behind at 50 km/h, both give way by the same rule
            foreach (var way in new[] { new[] { 0.0, -900, 0, 1400 }, new[] { -500.0, 40, 700, 0 } })
            {
                double x = 0, y = 0, vx = 0, vy = 0, near = 1e9; var o = new State { X = (float)way[0], Y = (float)way[1], Vx = (float)way[2], Vy = (float)way[3] };
                for (int i = 0; i < 180; i++) { var me = new State { X = (float)x, Y = (float)y, Vx = (float)vx, Vy = (float)vy }; var k = Bot.Push(x, y, 0, 0, vx, vy, o, 0.016); var q = Bot.Push(o.X, o.Y, 0, 0, o.Vx, o.Vy, me, 0.016); vx += k[0]; vy += k[1]; o.Vx += (float)q[0]; o.Vy += (float)q[1]; x += vx * 0.016; y += vy * 0.016; o.X += o.Vx * 0.016f; o.Y += o.Vy * 0.016f; near = Math.Min(near, way[0] == 0 ? y - o.Y : x - o.X); }
                double whole = way[0] == 0 ? 440 : 196; Is(near > whole - 75, "knock: at most " + (whole - near).ToString("0") + " cm into each other"); Is(way[0] == 0 ? vy > 600 : vx > 300, "knock: the test driver is pushed on");
            }
            Is(Bot.Push(0, 0, 0, 0, 0, 0, new State { X = 300, Y = 0 }, 0.016).All(q => q == 0) && Bot.Push(0, 0, 0, 0, 0, 0, new State { Z = 400 }, 0.016).All(q => q == 0), "knock: nothing without touching");
        }
        static void Echo()
        {
            using (var s = new Server(0, "ABCDE")) using (var a = new Client(To(s), "ABCDE", "Ana"))
            {
                s.Auto = false; s.Lead = 0; Wait(() => a.Synced); a.Tell("Car/Mine", "One", true, 0, -1); FromGame g = null; using (var bot = new Bot(To(s), "ABCDE", 0, null, () => g, x => null, true)) using (var bot2 = new Bot(To(s), "ABCDE", 1, null, () => g, x => null, true))
                {
                    Wait(() => bot.Client.Synced && bot2.Client.Synced); s.Start(); Wait(() => a.Now().Phase == Phase.Racing); var sent = new Dictionary<float, State>(); var got = new Dictionary<float, State>(); int wrong = 0, late = 0, got2 = 0; double end = Clock.Ms + 6000, next = 0, evil = 0; uint n = 0;
                    while (Clock.Ms < end)
                    {
                        if (Clock.Ms >= next) { next = Clock.Ms + 15; var o = At(Clock.Ms, ++n); o.Yaw = n * 0.37f; o.Rpm = 1000 + n; sent[n] = o; g = new FromGame { Seq = n, S = o, OnStage = true, Stage = "One", Car = "Car/Mine", Race = 1, Finish = n > 100 ? 5000 : -1, Damage = Hurt(), Home = n > 150, Arrived = Clock.Ms }; }
                        State q; if (a.Cars().TryGetValue(bot.Client.Id, out q) && !got.ContainsKey(q.X)) { got[q.X] = q; var o = sent[q.X]; if (!o.Floats().SequenceEqual(q.Floats()) || o.Flags != q.Flags) wrong++; evil = Math.Max(evil, Math.Abs(q.T - o.T - 2000)); if (Clock.Ms - q.T > 40) late++; } if (a.Cars().TryGetValue(bot2.Client.Id, out q)) { got2++; if (Math.Abs(q.T - sent[q.X].T - 4000) > 3) wrong++; } Thread.Sleep(1);
                    }
                    Is(got.Count > 180 && wrong == 0 && got2 > 0, "echo: " + got.Count + " places repeated, every number the same"); Is(evil < 3 && late < 5, "echo: 2 s later to " + evil.ToString("0.0") + " ms, and sent in time"); /* on a busy PC the pictures come slower, and so does the finish */ Wait(() => a.Now().Of(bot2.Client.Id).Finish > 0 && a.Now().Of(bot.Client.Id).Home); var p = a.Now().Of(bot.Client.Id); Is(p.Car == "Car/Mine" && p.Damage.SequenceEqual(Hurt()) && p.Finish == 7000 && p.Home && a.Now().Of(bot2.Client.Id).Finish == 9000, "echo: the same car, its damage and its finish");
                }
            }
        }
        public static int Main(string[] only)
        {
            Directory.CreateDirectory("build"); var all = new Action[] { Joining, Lines, Garbage, Race, Files, Menu, Silence, Flicker, Clocks, Home, Knock, Echo }.Where(t => only.Length == 0 || only.Contains(t.Method.Name)).Select(t => new Thread(() => { try { t(); } catch (Exception e) { Is(false, t.Method.Name + ": " + e); } })).ToList(); all.ForEach(t => t.Start()); all.ForEach(t => t.Join()); Console.WriteLine(_bad == 0 ? "All fine." : _bad + " failed."); return _bad;
        }
    }
}

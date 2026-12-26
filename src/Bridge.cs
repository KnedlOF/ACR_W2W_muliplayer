// Talks to the part inside the game through two small files that stay open, and puts that part into the game.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace W2W
{
    /// <summary>What the game says, once per picture. Times are the game's own clock in seconds.</summary>
    public class FromGame { public uint Seq, BeginKey, Race; public double Time, Finish; public bool OnStage; public string Stage = "", Car = ""; public State S; public double Arrived; }

    public class Bridge : IDisposable
    {
        public const int OutSize = 256, InSize = 1024; readonly FileStream _out, _in; readonly byte[] _b = new byte[OutSize]; uint _seen, _seq;
        readonly Queue<double[]> _offs = new Queue<double[]>(); double _off; double _last = -1e9; public readonly string Dir;
        public Bridge(string dir)
        {
            Dir = dir; Directory.CreateDirectory(dir); _out = Open("out.bin", OutSize); _in = Open("in.bin", InSize);
        }
        FileStream Open(string n, int size) { var f = new FileStream(Path.Combine(Dir, n), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.ReadWrite | FileShare.Delete, 1); f.SetLength(size); f.Position = 0; f.Write(new byte[size], 0, size); f.Flush(); return f; }
        static string Str(byte[] b, int at, int n) { int e = at; while (e < at + n && b[e] != 0) e++; return Encoding.UTF8.GetString(b, at, e - at); }
        public bool GameThere { get { return Clock.Ms - _last < 2000; } }
        /// <summary>null when there is nothing new. The number stands at both ends: when they differ the game was just writing.</summary>
        public FromGame Read()
        {
            _out.Position = 0; int n = 0, k; while (n < OutSize && (k = _out.Read(_b, n, OutSize - n)) > 0) n += k; if (n < OutSize) return null;
            var seq = BitConverter.ToUInt32(_b, 0); if (seq == 0 || seq == _seen || BitConverter.ToUInt32(_b, OutSize - 4) != seq) return null; _seen = seq; var now = Clock.Ms; _last = now;
            var g = new FromGame { Seq = seq, Arrived = now, Time = BitConverter.ToDouble(_b, 4), OnStage = _b[12] == 1, BeginKey = BitConverter.ToUInt32(_b, 13), Race = BitConverter.ToUInt32(_b, 17), Finish = BitConverter.ToDouble(_b, 21), Stage = Text.Id(Str(_b, 29, 64)), Car = Text.Id(Str(_b, 93, 64)) };
            var f = new float[State.Count]; for (int i = 0; i < State.Count; i++) f[i] = BitConverter.ToSingle(_b, 157 + i * 4); g.S.Set(f);
            // the game's clock against ours: the quickest answer of the last seconds is the truest
            var d = now - g.Time * 1000; if (_offs.Count > 0 && Math.Abs(d - _off) > 1000) _offs.Clear(); _offs.Enqueue(new[] { now, d }); while (now - _offs.Peek()[0] > 3000) _offs.Dequeue(); _off = _offs.Min(x => x[1]); g.S.T = g.Time * 1000 + _off; return g;
        }
        /// <summary>Our clock to the game's, in seconds.</summary>
        public double ToGame(double ms) { return (ms - _off) / 1000; }
        static void Str(BinaryWriter w, string s, int n) { var b = Encoding.UTF8.GetBytes(s); var r = new byte[n]; Array.Copy(b, r, Math.Min(b.Length, n - 1)); w.Write(r); }
        public static byte[] Frame(uint seq, Client c, bool host, string note, Func<double, double> game)
        {
            var m = new MemoryStream(new byte[InSize]); var w = new BinaryWriter(m); var l = c == null ? new Lobby() : c.Now(); bool on = c != null && c.Connected; var me = on ? l.Of(c.Id) : null; double off = on ? c.Offset : 0; Func<double, double> t = h => game(h - off);
            w.Write(seq); w.Write((byte)(on && me != null ? 1 : 0)); w.Write((byte)l.Phase); w.Write((byte)(host ? 1 : 0)); w.Write((byte)(me == null ? 0 : me.Slot)); w.Write((byte)l.Players.Count); w.Write(l.Race); w.Write(on ? t(l.Go) : 0.0); w.Write(l.Gap); w.Write(me == null ? -1.0 : me.Finish); Str(w, me == null ? "" : me.Name, 24); Str(w, note, 96);
            var cars = on ? c.Cars() : new Dictionary<int, State>(); int n = 0;
            foreach (var p in l.Players.Where(p => me != null && p.Id != me.Id).Take(3)) { State s; bool has = cars.TryGetValue(p.Id, out s) && p.OnStage && p.Stage == me.Stage; w.Write((byte)(has ? 2 : 1)); w.Write(p.Id); w.Write(p.Slot); w.Write(s.Flags); Str(w, p.Name, 24); Str(w, p.Car, 64); w.Write(p.Finish); w.Write(p.Ping); w.Write(s.Seq); w.Write(has ? t(s.T) : 0.0); foreach (var f in s.Floats()) w.Write(f); n++; }
            w.Flush(); m.Position = InSize - 4; w.Write(seq); w.Flush(); return m.ToArray();
        }
        public void Write(Client c, bool host, string note) { if (++_seq == 0) _seq = 1; var b = Frame(_seq, c, host, note, ToGame); _in.Position = 0; _in.Write(b, 0, b.Length); _in.Flush(); }
        /// <summary>The road the game wrote down: a point every 3 m, in cm. Null when it isn't whole or is another stage's.</summary>
        public Road Road(string stage) { return W2W.Road.Load(Path.Combine(Dir, "road.txt"), stage); }
        public void Dispose() { try { _in.Position = 0; _in.Write(new byte[InSize], 0, InSize); _in.Flush(); } catch (IOException) { } _in.Dispose(); _out.Dispose(); }
    }

    public class Road
    {
        public string Stage; public double Line, Finish; public List<double[]> P = new List<double[]>(); // cm
        public static Road Load(string file, string stage)
        {
            try
            {
                if (!File.Exists(file)) return null; string[] l; using (var f = new StreamReader(new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))) l = f.ReadToEnd().Replace("\r", "").TrimEnd('\n').Split('\n'); if (l.Length < 100 || l[l.Length - 1] != "end") return null;
                var i = System.Globalization.CultureInfo.InvariantCulture; var h = l[0].Split(' '); if (h[0] != stage) return null; var r = new Road { Stage = h[0], Line = double.Parse(h[1], i), Finish = double.Parse(h[2], i) }; for (int k = 1; k < l.Length - 1; k++) r.P.Add(l[k].Split(' ').Select(x => double.Parse(x, i)).ToArray()); return r;
            }
            catch (IOException) { return null; } catch (FormatException) { return null; } catch (IndexOutOfRangeException) { return null; }
        }
        public double[] At(double s) { var i = Math.Max(0, Math.Min(P.Count - 1.001, s / 300)); int k = (int)i; var t = i - k; return new[] { P[k][0] + (P[k + 1][0] - P[k][0]) * t, P[k][1] + (P[k + 1][1] - P[k][1]) * t, P[k][2] + (P[k + 1][2] - P[k][2]) * t }; }
        public double Heading(double s, double reach = 400) { var a = At(s - reach); var b = At(s + reach); return Math.Atan2(b[1] - a[1], b[0] - a[0]); }
        public double Bend(double s) { var d = Heading(s + 500) - Heading(s - 500); return Math.Abs(Math.IEEERemainder(d, 2 * Math.PI)) / 1000; } // 1/cm
    }

    /// <summary>A test driver: another player over a real connection, only without a person. It keeps to its own side of the road.</summary>
    public class Bot : IDisposable
    {
        readonly Client _c; readonly System.Threading.Thread _t; volatile bool _stop; readonly Func<FromGame> _game; readonly Func<string, Road> _road; readonly double _pace, _lane; readonly int _n; readonly string _car;
        public Client Client { get { return _c; } }
        public Bot(System.Net.IPEndPoint host, string code, int n, Line line, Func<FromGame> game, Func<string, Road> road)
        {
            _n = n % 3; _lane = new[] { -130.0, 130.0, 0.0 }[_n]; _game = game; _road = road; _pace = new[] { 1.0, 0.93, 1.07 }[n % 3]; _car = new[] { "SkodaFabiaRSRally2/SkodaFabiaRSRally2", "LanciaDeltaHFIntegraleEvo/LanciaDeltaHFIntegraleEvo", "SubaruImprezaS3/SubaruImprezaS3" }[n % 3];
            _c = new Client(host, code, "Test driver " + (n + 1), true, line); _t = new System.Threading.Thread(Run) { IsBackground = true }; _t.Start();
        }
        /// <summary>Where a grid place is on the road, in cm along it, and how far to the side. The same sums as in the game's part.</summary>
        public static double[] Grid(Road r, int slot) { return new[] { Math.Max(500, r.Line - 1200 - slot * 900.0), slot % 2 == 0 ? -90.0 : 90.0 }; }
        void Run()
        {
            Road road = null; double s = 0, v = 0, side = 0, lane = _lane, slide = 0, last = Clock.Ms, fin = -1, yaw0 = 0; uint race = 0; string stage = "";
            while (!_stop)
            {
                System.Threading.Thread.Sleep(16); var now = Clock.Ms; var dt = Math.Min(0.05, (now - last) / 1000); last = now; if (dt <= 0) continue; var g = _game(); bool on = g != null && g.OnStage && g.Stage != "";
                if (on && (road == null || g.Stage != stage)) { road = _road(g.Stage); stage = g.Stage; if (road != null) { s = road.Line + 1500 + _n * 900; side = _lane; v = 0; } } if (!on) road = null;
                var l = _c.Now(); var me = l.Of(_c.Id); if (road == null || me == null) { _c.Tell(_car, stage, false, l.Race, -1); continue; }
                if (l.Race != race) { race = l.Race; fin = -1; var p = Grid(road, me.Slot); s = p[0]; side = p[1]; v = 0; yaw0 = 0; }
                double go = l.Go + me.Slot * l.Gap * 1000, h = _c.HostNow, want = 0, end = 6000 - _n * 900;
                if (l.Phase != Phase.Lobby && h >= go + 350 && s < road.Finish + end) { want = 3300 * _pace; for (double a = 0; a < 9000; a += 500) { var b = road.Bend(s + a); if (b > 1e-6) want = Math.Min(want, Math.Sqrt(Math.Pow(Math.Sqrt(620 * _pace / b), 2) + 2 * 500 * a)); } }
                foreach (var o_ in _c.Cars().Values) // the cars are solid: stay behind a slower one until there is room beside it
                {
                    var gap = o_.S - s; if (gap <= 0 || gap > 1500 + v * 1.5) continue; var q = road.At(o_.S); var a = road.Heading(o_.S, 250); var at = (o_.Y - q[1]) * Math.Cos(a) - (o_.X - q[0]) * Math.Sin(a); if (Math.Abs(at) > 500) continue;
                    if (gap < 1500 + v * 0.5) lane = at > 0 ? at - 230 : at + 230; if (Math.Abs(at - side) < 210) want = Math.Min(want, Math.Max(0, Math.Sqrt(o_.Vx * o_.Vx + o_.Vy * o_.Vy) + (gap - 700) * 0.8));
                }
                var acc = Math.Max(-700, Math.Min(380, (want - v) * 3)); v = Math.Max(0, v + acc * dt); s += v * dt; if (s > road.Finish + end) v = 0; if (v > 100 || lane != _lane) side += Math.Max(-60 * dt, Math.Min(60 * dt, lane - side)); lane = _lane; if (fin < 0 && l.Phase != Phase.Lobby && s >= road.Finish) fin = h - go;
                var x = road.At(s); var yaw = road.Heading(s, 250); var turn = yaw0 == 0 || dt <= 0 ? 0 : Math.IEEERemainder(yaw - yaw0, 2 * Math.PI) / dt; yaw0 = yaw; var was = slide; slide += (Math.Max(-22, Math.Min(22, turn * 180 / Math.PI * 0.7)) * Math.Min(1, v / 1200) - slide) * Math.Min(1, dt * 4); var up = Math.Atan2(road.At(s + 135)[2] - road.At(s - 135)[2], 270); double c = Math.Cos(yaw), n = Math.Sin(yaw), deg = 180 / Math.PI;
                double kmh = v * 0.036, low = 0; int gear = 0; var tops = new[] { 55.0, 85, 115, 145, 250 }; while (gear < 4 && kmh > tops[gear]) low = tops[gear++]; var rpm = kmh < 3 ? 1700 : Math.Max(1700, 7300 * kmh / tops[gear]);
                var o = new State { T = now, Flags = 1 }; o.Set(new[] { x[0] - n * side, x[1] + c * side, x[2], 0, yaw * deg - 90 + slide, -up * deg, v * c, v * n, v * Math.Sin(up), acc * c - v * turn * n, acc * n + v * turn * c, turn * deg + (slide - was) / dt, v < 50 ? 0 : Math.Max(-30, Math.Min(30, Math.Atan(turn * 260 / v) * deg - slide)), s, rpm, acc > 0 && v > 0 ? 1 : 0, acc < -150 ? 1 : 0 }.Select(q => (float)q).ToArray());
                _c.Tell(_car, stage, true, race, fin); _c.Move(o);
            }
        }
        public void Dispose() { _stop = true; _t.Join(500); _c.Dispose(); }
    }

    public static class Install
    {
        const string Name = "ACR W2W", Note = "acrw2w-installed.txt";
        [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool GetProcessMitigationPolicy(IntPtr h, int policy, out uint flags, IntPtr size);
        public static string FindGame()
        {
            var steam = Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string; if (steam == null) return null;
            var libs = new List<string> { steam }; var vdf = Path.Combine(steam, "steamapps", "libraryfolders.vdf"); if (File.Exists(vdf)) foreach (Match m in Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\"")) libs.Add(m.Groups[1].Value.Replace("\\\\", "\\"));
            return libs.Select(l => Path.Combine(l, "steamapps", "common", "Assetto Corsa Rally", "acr", "Binaries", "Win64")).FirstOrDefault(p => File.Exists(Path.Combine(p, "acr.exe")));
        }
        static string Mod(string game) { return Path.Combine(game, "ue4ss", "Mods", Name); }
        static readonly string[] Lua = { "main.lua", "motion.lua" };
        public static bool Running { get { var p = Process.GetProcessesByName("acr"); foreach (var q in p) q.Dispose(); return p.Length > 0; } }
        public static bool InGame(string game, string home) { return game != null && File.Exists(Path.Combine(game, "dwmapi.dll")) && File.Exists(Path.Combine(Mod(game), "enabled.txt")) && Lua.All(f => { var a = Path.Combine(home, "game", Name, "Scripts", f); var b = Path.Combine(Mod(game), "Scripts", f); return File.Exists(a) && File.Exists(b) && File.ReadAllBytes(a).SequenceEqual(File.ReadAllBytes(b)); }); }
        /// <summary>Puts the in-game part and, when there is none, the mod loader in place. Returns what went wrong, or "".</summary>
        public static string Put(string game, string home, string link)
        {
            if (game == null) return "I can't find Assetto Corsa Rally in your Steam libraries."; if (Running) return "Close the game first."; var bad = Loader(game, home); if (bad != "") return bad; var to = Path.Combine(Mod(game), "Scripts"); Directory.CreateDirectory(to);
            foreach (var f in Lua) File.Copy(Path.Combine(home, "game", Name, "Scripts", f), Path.Combine(to, f), true); File.WriteAllText(Path.Combine(to, "link.txt"), link.Replace('\\', '/') + "\n", Encoding.Default); File.WriteAllText(Path.Combine(Mod(game), "enabled.txt"), ""); return "";
        }
        static string Loader(string game, string home)
        {
            bool dll = File.Exists(Path.Combine(game, "ue4ss", "UE4SS.dll")) || File.Exists(Path.Combine(game, "UE4SS.dll")), door = File.Exists(Path.Combine(game, "dwmapi.dll")); if (dll && door) return "";
            if (door) return "Another mod uses dwmapi.dll in the game's folder, so the mod loader (UE4SS) can't be put there."; var from = Path.Combine(home, "game", "loader"); var list = Path.Combine(from, "files.txt"); if (!File.Exists(list)) return "The folder game\\loader is missing. Unpack the whole zip again."; var made = new List<string>();
            foreach (var a in File.ReadAllLines(list).Where(l => l.Contains("|")).Select(l => l.Split('|'))) { var to = Path.Combine(game, a[1]); if (File.Exists(to)) continue; Directory.CreateDirectory(Path.GetDirectoryName(to)); using (var i = new System.IO.Compression.GZipStream(File.OpenRead(Path.Combine(from, a[0])), System.IO.Compression.CompressionMode.Decompress)) using (var o = File.Create(to)) i.CopyTo(o); made.Add(a[1]); }
            var txt = Path.Combine(game, "ue4ss", "Mods", "mods.txt"); if (!File.Exists(txt)) { File.WriteAllText(txt, ""); made.Add("ue4ss\\Mods\\mods.txt"); } File.WriteAllLines(Path.Combine(game, "ue4ss", Note), made); return "";
        }
        /// <summary>Takes our part out. The loader goes too, if it came from here and no other mod needs it.</summary>
        public static string Remove(string game)
        {
            if (game == null || !Directory.Exists(Mod(game))) return "It isn't in the game."; if (Running) return "Close the game first.";
            foreach (var f in Lua.Concat(new[] { "link.txt" })) File.Delete(Path.Combine(Mod(game), "Scripts", f)); File.Delete(Path.Combine(Mod(game), "enabled.txt")); foreach (var d in new[] { Path.Combine(Mod(game), "Scripts"), Mod(game) }) if (Directory.Exists(d) && !Directory.EnumerateFileSystemEntries(d).Any()) Directory.Delete(d);
            var mods = Path.Combine(game, "ue4ss", "Mods"); var note = Path.Combine(game, "ue4ss", Note); if (!File.Exists(note) || Directory.GetDirectories(mods).Any(d => !Path.GetFileName(d).Equals("shared", StringComparison.OrdinalIgnoreCase))) return "Taken out of the game.";
            foreach (var f in File.ReadAllLines(note).Concat(new[] { "ue4ss\\UE4SS.log", "ue4ss\\" + Note })) File.Delete(Path.Combine(game, f)); foreach (var d in new[] { Path.Combine(mods, "shared", "UEHelpers"), Path.Combine(mods, "shared"), mods, Path.Combine(game, "ue4ss") }) if (Directory.Exists(d) && !Directory.EnumerateFileSystemEntries(d).Any()) Directory.Delete(d); return "Taken out of the game, with the mod loader.";
        }
        /// <summary>Does Steam run with the Windows protection that keeps mod loaders out of the games it starts?</summary>
        public static bool SteamHeld() { foreach (var p in Process.GetProcessesByName("steam")) using (p) { uint f; try { if (GetProcessMitigationPolicy(p.Handle, 10, out f, (IntPtr)4) && (f & 4) != 0) return true; } catch (System.ComponentModel.Win32Exception) { } catch (InvalidOperationException) { } } return false; }
    }
}

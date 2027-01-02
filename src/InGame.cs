// The multiplayer runs inside the game: the menu there writes orders to cmd.txt, this does them and writes to ui.txt how things stand.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Threading;

[assembly: System.Reflection.AssemblyTitle("ACR W2W")]
[assembly: System.Reflection.AssemblyVersion("0.9.4.0")]

namespace W2W
{
    /// <summary>One session: the connection, the host's part if this is the host, and the thread between them and the game.</summary>
    public class Session : IDisposable
    {
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
        public readonly Server Server; public readonly Client Client; public IDisposable Line; /* through Steam: a SteamHost or a SteamGuest */ public readonly List<Bot> Bots = new List<Bot>(); readonly Bridge _b; readonly Thread _t; volatile bool _stop; volatile FromGame _g; string _kind = ""; double _on = -1e9; uint _key; bool _first = true;
        public FromGame Game { get { return _b.GameThere ? _g : null; } }
        public Session(Bridge b, Server server, Client client) { _b = b; Server = server; Client = client; _t = Safe.Thread(Run); }
        /// <summary>kind: "" drives by itself, "bad" over a bad line, "echo" repeats the host's own drive, "echobad" both.</summary>
        public void SetBots(int n, string kind)
        {
            if (kind != _kind) { foreach (var x in Bots) x.Dispose(); Bots.Clear(); _kind = kind; } var line = kind.EndsWith("bad") ? new Line { Delay = 55, Jitter = 25, Loss = 0.03 } : new Line { Delay = 12, Jitter = 5, Loss = 0.002 };
            while (Bots.Count > n) { Bots[Bots.Count - 1].Dispose(); Bots.RemoveAt(Bots.Count - 1); } while (Bots.Count < n) Bots.Add(new Bot(new IPEndPoint(IPAddress.Loopback, Server.Port), Server.Code, Bots.Count, line, () => Game, _b.Road, kind.StartsWith("echo")));
        }
        public string Note()
        {
            if (Client.Error != "") return Client.Error; if (Client.Lost) return "The connection is gone. Trying again"; var l = Client.Now(); if (l.Phase != Phase.Lobby) return ""; if (Server == null) return "Waiting for the host to start"; var w = Server.Waiting(); if (w != "") return w; if (l.Players.Count < 2) return "Waiting for other players"; var no = Server.Without(); return no != "" ? "F9 starts the race without " + no + ": the stage isn't in their game, or not all of it" : "Everybody is here. F9 starts the race";
        }
        void Run()
        {
            timeBeginPeriod(1); double next = 0, note = 0; var says = "";
            while (!_stop)
            {
                try
                {
                    var g = _b.Read(); var l = Client.Now();
                    if (g != null) {
                        _g = g; if (g.OnStage) _on = Clock.Ms; if (g.OnStage || Clock.Ms - _on > 1000) Client.Tell(g.Car, g.Stage, g.OnStage, g.Race, g.Finish, g.Splits, g.Damage, g.Home); // off the stage for a few pictures only: the others must not see the car go and come
                        if (g.OnStage && g.Sure) Client.Move(g.S); if (_first) { _first = false; _key = g.BeginKey; } else if (g.BeginKey != _key) { _key = g.BeginKey; if (Server != null) Client.Begin(); }
                    }
                    else if (!_b.GameThere) Client.Tell("", "", false, l.Race, -1);
                    if (Clock.Ms > note) { note = Clock.Ms + 250; says = Note(); } if (Clock.Ms > next) { next = Clock.Ms + 7; _b.Write(Client, Server != null, says); }
                }
                catch (IOException) { } catch (Exception e) { System.Diagnostics.Trace.WriteLine("ACR W2W: " + e); } // whatever it was: this thread is what makes the car seen
                Thread.Sleep(2);
            }
            timeEndPeriod(1);
        }
        public void Dispose() { _stop = true; _t.Join(500); foreach (var x in Bots) x.Dispose(); Client.Dispose(); if (Server != null) Server.Dispose(); if (Line != null) Line.Dispose(); _b.Clear(); }
    }

    /// <summary>What the host sends to the others, in one line: the code, the port and every address this PC has.</summary>
    public static class Invitation
    {
        public static string Make(string code, int port, IEnumerable<string> addresses) { return "ACR W2W " + code + " " + string.Join(",", addresses.Take(6)) + ":" + port; }
        /// <summary>Also takes a hand-written "192.168.1.20 K3F7P". False when it isn't one.</summary>
        public static bool Read(string s, out string code, out List<string> hosts, out int port)
        {
            code = null; hosts = new List<string>(); port = Wire.Port; if (s == null || s.Length > 500) return false;
            foreach (var w in s.Split(new[] { ' ', ',', ';', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            {
                if (w.Contains(".")) { var p = w.Split(':'); int n; if (p.Length > 2 || p[0].Any(c => c > 127 || !(char.IsLetterOrDigit(c) || c == '.' || c == '-'))) return false; if (p.Length == 2) { if (!int.TryParse(p[1], out n) || n < 1 || n > 65535) return false; port = n; } if (hosts.Count < 8) hosts.Add(p[0]); }
                else if (w.Length == 5 && w.All(c => c < 128 && char.IsLetterOrDigit(c))) code = w.ToUpperInvariant();
            }
            return code != null && hosts.Count > 0;
        }
        /// <summary>A code without an address: the race is found through Steam. From the clipboard only with the mod's name before it, any word of five letters would do otherwise.</summary>
        public static string Alone(string s, bool named)
        {
            var w = (s ?? "").Length > 100 ? new string[0] : (s ?? "").Split(new[] { ' ', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries); if (w.Length == 3 && w[0].ToUpperInvariant() == "ACR" && w[1].ToUpperInvariant() == "W2W") w = new[] { w[2] }; else if (named) return null;
            return w.Length == 1 && w[0].Length == 5 && w[0].All(c => c < 128 && char.IsLetterOrDigit(c)) ? w[0].ToUpperInvariant() : null;
        }
        /// <summary>This PC's addresses. A virtual network such as Tailscale is among them. The ones with a way out come first.</summary>
        public static List<string> Addresses()
        {
            return NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback).OrderByDescending(n => n.GetIPProperties().GatewayAddresses.Count > 0)
                .SelectMany(n => n.GetIPProperties().UnicastAddresses).Select(a => a.Address).Where(a => a.AddressFamily == AddressFamily.InterNetwork && !a.ToString().StartsWith("169.254")).Select(a => a.ToString()).Distinct().ToList();
        }
    }

    /// <summary>Is there a newer version? One small file in the mod's own repository says so. Nothing about the player or the PC is sent, nothing is downloaded or installed; without an answer nobody hears of it.</summary>
    public static class Update
    {
        public static string Ask(string url)
        {
            try
            {
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; /* TLS 1.2 */ var q = (HttpWebRequest)WebRequest.Create(url); q.Timeout = q.ReadWriteTimeout = 6000; q.AllowAutoRedirect = false; q.UserAgent = "version-check"; q.KeepAlive = false;
                using (var r = (HttpWebResponse)q.GetResponse()) { if (r.StatusCode != HttpStatusCode.OK) return ""; using (var s = r.GetResponseStream()) { var b = new byte[64]; int n = 0, k; while (n < b.Length && (k = s.Read(b, n, b.Length - n)) > 0) n += k; if (n == b.Length) q.Abort(); return n == b.Length ? "" : Encoding.ASCII.GetString(b, 0, n); } }
            }
            catch (Exception) { return ""; } // offline, no such file, anything
        }
        /// <summary>1.2 or 1.2.3 as three numbers, or null for anything else.</summary>
        static int[] Read(string s) { var p = (s ?? "").Trim().Split('.'); if (p.Length < 2 || p.Length > 4 || p.Any(x => x.Length < 1 || x.Length > 3 || x.Any(c => c < '0' || c > '9'))) return null; return p.Concat(new[] { "0", "0" }).Take(3).Select(int.Parse).ToArray(); }
        public static string Newer(string said, string mine = null)
        {
            var a = Read(said); var b = Read(mine ?? typeof(Update).Assembly.GetName().Version.ToString()); if (a == null || b == null) return ""; for (int i = 0; i < 3; i++) if (a[i] != b[i]) return a[i] > b[i] ? a[0] + "." + a[1] + (a[2] > 0 ? "." + a[2] : "") : ""; return "";
        }
    }

    /// <summary>Is a level from a mod installed? A mod can add a stage to the game's lists without having the stage itself. The name of the level's file stands in plain text in the list of files inside a mod's .utoc or .pak.
    /// The files are only read, on a thread of its own, one level after the other. The level's name is only compared, it never becomes a path.</summary>
    public static class Levels
    {
        public const int No = 0, Yes = 1, Unsure = 2; public static string Paks = ""; public static long MostAll = 1L << 30, MostPak = 32 << 20; static readonly Dictionary<string, int> _known = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase); static readonly object _lock = new object(), _one = new object();
        public static void Ask(string level)
        {
            if (string.IsNullOrEmpty(level) || level.Length > 80 || !level.All(c => c < 128 && (char.IsLetterOrDigit(c) || c == '_' || c == '-'))) return;
            lock (_lock) { if (_known.ContainsKey(level) || _known.Count >= 40) return; _known[level] = -1; } Safe.Thread(() => { int r; lock (_one) r = Search(Paks, level); lock (_lock) _known[level] = r; });
        }
        public static List<KeyValuePair<string, int>> Known() { lock (_lock) return _known.Where(x => x.Value >= 0).ToList(); }
        public static int Search(string dir, string level)
        {
            try
            {
                if (!Directory.Exists(dir)) return Unsure; dir = Path.GetFullPath(dir).TrimEnd('\\'); var want = Encoding.ASCII.GetBytes((level + ".umap").ToLowerInvariant()); long left = MostAll; bool whole = true;
                var files = Directory.GetFiles(dir, "*", SearchOption.AllDirectories).Where(f => { var n = Path.GetFileName(f).ToLowerInvariant(); return (n.EndsWith(".utoc") || n.EndsWith(".pak")) && !(string.Equals(Path.GetDirectoryName(f), dir, StringComparison.OrdinalIgnoreCase) && (n.StartsWith("pakchunk") || n.StartsWith("global"))); }).OrderBy(f => f.EndsWith(".pak", StringComparison.OrdinalIgnoreCase)); // the game's own are left out
                foreach (var f in files) try
                    {
                        using (var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1))
                        {
                            if (f.EndsWith(".pak", StringComparison.OrdinalIgnoreCase) && s.Length > MostPak) s.Position = s.Length - MostPak; /* the list stands at the end */ if (s.Length - s.Position > left) { whole = false; continue; } left -= s.Length - s.Position; if (Holds(s, want)) return Yes;
                        }
                    }
                    catch (IOException) { whole = false; } catch (UnauthorizedAccessException) { whole = false; }
                return whole ? No : Unsure;
            }
            catch (Exception) { return Unsure; }
        }
        static bool Name(byte c) { return c >= '0' && c <= '9' || c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '_' || c == '-'; }
        static bool Holds(Stream s, byte[] want) // want: in small letters. What stands before it must not belong to the name
        {
            var b = new byte[1 << 20]; bool first = true; int have = 0, k; while ((k = s.Read(b, have, b.Length - have)) > 0)
            {
                have += k; int dot = want.Length - 5; for (int i = Array.IndexOf(b, (byte)'.', 0, have); i >= 0; i = i + 1 < have ? Array.IndexOf(b, (byte)'.', i + 1, have - i - 1) : -1)
                {
                    int at = i - dot; if (at < 0 || at + want.Length > have) continue; int j = 0; while (j < want.Length && (b[at + j] >= 'A' && b[at + j] <= 'Z' ? b[at + j] + 32 : b[at + j]) == want[j]) j++; if (j == want.Length && (at == 0 ? first : !Name(b[at - 1]))) return true; // at 0 later on: it was looked at in the piece before
                }
                int keep = Math.Min(have, want.Length + 1); Array.Copy(b, have - keep, b, 0, keep); if (keep < have) first = false; have = keep;
            }
            return false;
        }
    }

    /// <summary>What is pressed on a controller, for our page in the menu. The game's own menu takes these buttons for itself, so they are read here, past it. One byte in pad.bin: 1 up, 2 down, 4 left, 8 right (the cross or the left stick), 16 A, 32 B.
    /// Only while the menu asks for it and the game is the window in front.</summary>
    public class Pad
    {
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)] struct State_ { public uint Packet; public ushort Buttons; public byte Lt, Rt; public short Lx, Ly, Rx, Ry; }
        [System.Runtime.InteropServices.DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint i, out State_ s);
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        static readonly string[] Names = { "up", "down", "left", "right", "A", "B" }; volatile bool _stop; double _until; readonly double[] _next = new double[4]; readonly bool[] _there = new bool[4]; bool _none; int _test; double _testEnd; Thread _t; readonly object _lock = new object();
        public void Want() { lock (_lock) _until = Clock.Ms + 20000; }
        public void Press(string name, int ms) { var i = Array.IndexOf(Names, name); if (i >= 0) lock (_lock) { _test = 1 << i; _testEnd = Clock.Ms + Math.Max(20, Math.Min(5000, ms)); } }
        public static int Bits(ushort b, short x, short y) { return ((b & 1) != 0 || y > 18000 ? 1 : 0) | ((b & 2) != 0 || y < -18000 ? 2 : 0) | ((b & 4) != 0 || x < -18000 ? 4 : 0) | ((b & 8) != 0 || x > 18000 ? 8 : 0) | ((b & 0x1000) != 0 ? 16 : 0) | ((b & 0x2000) != 0 ? 32 : 0); }
        int Real()
        {
            if (_none) return 0; uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); if (pid != (uint)System.Diagnostics.Process.GetCurrentProcess().Id) return 0; int r = 0;
            for (uint i = 0; i < 4; i++) { if (!_there[i] && Clock.Ms < _next[i]) continue; State_ s; _there[i] = XInputGetState(i, out s) == 0; if (_there[i]) r |= Bits(s.Buttons, s.Lx, s.Ly); else _next[i] = Clock.Ms + 3000 + i * 200; } // asking for one that isn't there takes long
            return r;
        }
        public void Start(string dir)
        {
            _stop = false; _t = Safe.Thread(() =>
            {
                using (var f = new FileStream(Path.Combine(dir, "pad.bin"), FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete, 1))
                {
                    int was = -1; while (!_stop)
                    {
                        bool on; int now = 0; lock (_lock) { on = Clock.Ms < _until; if (Clock.Ms < _testEnd) { now = _test; on = true; } } if (on) try { now |= Real(); } catch (Exception) { _none = true; } // no XInput on this PC
                        if (now != was) { was = now; f.Position = 0; f.WriteByte((byte)now); f.Flush(); } Thread.Sleep(on ? 8 : 100);
                    }
                }
            });
        }
        public void Stop() { _stop = true; if (_t != null) _t.Join(500); }
    }

    public static class InGame
    {
        public static ISteam Steam = new SteamApi(); static volatile List<Found> _races; static volatile bool _searching; static volatile string _list = ""; static int _called;
        static string _dir; static Bridge _b; static volatile Session _s; static string _said = "", _last = "", _invite = "", _found = "", _at = ""; static int _bots; static bool _public; static bool _connecting, _started; static readonly Pad _pad = new Pad(); static volatile string _new = ""; public static string News = "https://raw.githubusercontent.com/KnedlOF/ACR_W2W_muliplayer/main/version.txt"; /* "": don't ask */
        public static void Start(string net)
        {
            if (_started) return; _started = true; _dir = Path.GetFullPath(Path.Combine(net, "..", "link")); Levels.Paks = Path.GetFullPath(Path.Combine(net, "..\\..\\..\\..\\..\\..", "Content", "Paks")); /* from acr\Binaries\Win64\ue4ss\Mods\ACR W2W\net */ Directory.CreateDirectory(_dir); foreach (var f in new[] { "cmd.txt", "cmd.tmp", "ui.txt" }) File.Delete(Path.Combine(_dir, f));
            _b = new Bridge(_dir); _pad.Start(_dir); if (News != "") Safe.Thread(() => _new = Update.Newer(Update.Ask(News))); AppDomain.CurrentDomain.ProcessExit += (o, e) => { var s = _s; if (s != null) { s.Client.Goodbye(); if (s.Server != null) s.Server.Goodbye(); if (s.Line != null) Thread.Sleep(50); } }; Safe.Thread(Run);
        }
        public static void Stop() { End(); _pad.Stop(); _b.Dispose(); _started = false; }
        static void Run()
        {
            double next = 0;
            while (_started)
            {
                try
                {
                    var f = Path.Combine(_dir, "cmd.txt"); if (File.Exists(f)) { var l = File.ReadAllLines(f, Encoding.UTF8); File.Delete(f); next = 0; foreach (var x in l) try { Do(x.Split('|')); } catch (Exception) { } } // one order that fails must not take the others with it
                    var s = _s; if (s != null && s.Client.Error != "") { var e = s.Client.Error; End(); _said = e; }
                    var call = Steam.Invited(); if (call != 0) { _called++; if (_s != null) _said = "Leave this race first, then accept the invitation again"; else Enter(call, "", Steam.Name); next = 0; }
                    if (Clock.Ms > next) { next = Clock.Ms + 200; Show(); }
                }
                catch (Exception) { } // a file in use, or anything else: next time
                Thread.Sleep(40);
            }
        }
        static void End() { var s = _s; _s = null; _bots = 0; _public = false; if (s != null) s.Dispose(); }
        static void Do(string[] a)
        {
            Func<int, string> at = i => a.Length > i ? a[i] : ""; int n; int.TryParse(at(1), out n); var v = _s == null ? null : _s.Server; if (a[0] != "note" && a[0] != "stage" && a[0] != "go" && a[0] != "pad" && a[0] != "thin" && a[0] != "have" && a[0] != "level" && a[0] != "list" && a[0] != "warm") _said = "";
            switch (a[0])
            {
                case "host": if (_s == null) Host(at(1), at(2)); break; // the third word: public or private through Steam, nothing without it
                case "warm": Steam.Warm(); break; // the page is open
                case "list": Search(); break;
                case "enter": { ulong id; if (_s == null && ulong.TryParse(at(1), out id)) Enter(id, "", at(2)); } break; // a race from the list
                case "open": { var h = _s == null ? null : _s.Line as SteamHost; if (h != null) h.Open = n == 1; } break;
                case "invite": { var h = _s == null ? null : _s.Line as SteamHost; if (h == null || !h.Invite()) _said = h != null && h.State == "wait" ? "Steam is still opening the race. Try again in a moment" : "Steam's window doesn't open over the game. Copy the code for the others instead"; } break;
                case "join": if (_s == null) Join(at(2) != "" ? at(2) : Clip(null), at(1)); break;
                case "leave": End(); break;
                case "look": { string code; List<string> at_; int port; _found = Invitation.Read(Clip(null), out code, out at_, out port) ? string.Join(",", at_) + (port == Wire.Port ? "" : ":" + port) + "|" + code : Invitation.Alone(Clip(null), true) != null ? "|" + Invitation.Alone(Clip(null), true) : ""; } break; // an invitation in the clipboard fills in the join page
                case "public": if (v != null) { _public = n == 1; if (_public && (v.Public == "" || v.Public == "?")) v.AskPublic(); } break;
                case "order": if (v != null) v.Order = Math.Max(0, Math.Min(2, n)); break;
                case "up": if (v != null) v.Up(n); break;
                case "place": { int to; if (v != null && int.TryParse(at(2), out to)) v.Place(n, to); } break;
                case "stage": if (v != null) { int m; int.TryParse(at(4), out m); v.Pick(at(1), at(2), at(3), m); } break;
                case "have": if (_s != null) _s.Client.Have(n, at(2)); break; // is the host's stage in this game
                case "level": Levels.Ask(at(1)); break; // is this level installed? The answer comes in ui.txt
                case "go": if (v != null) v.Go(at(1) != "0"); break; // the host is on the way to the stage
                case "thin": if (v != null) v.Thin = n == 1; break;
                case "laps": if (v != null) v.Laps = Lobby.Lap(n); break;
                case "pad": _pad.Want(); break; // the menu can use a controller now; it asks again every few seconds
                case "press": { int ms; if (!int.TryParse(at(2), out ms)) ms = 120; _pad.Press(at(1), ms); } break; // as if a button on a controller was pressed, for trying it out without one
                case "copy": if (v != null) { var h = _s.Line as SteamHost; Clip(h != null && h.State == "yes" && !_public ? "ACR W2W " + v.Code : _public && v.Public.Contains(".") ? _invite.Replace("ACR W2W " + v.Code + " ", "ACR W2W " + v.Code + " " + v.Public + ",") : _invite); _said = "The invitation is copied. Paste it into a message to the others"; } break;
                case "auto": if (v != null) v.Auto = n == 1; break;
                case "gap": if (v != null) v.Gap = Math.Max(0, Math.Min(120, n)); break;
                case "bots": if (v != null) { for (int i = 0; i < 100 && !_s.Client.Connected; i++) Thread.Sleep(10); /* the host has the first seat */ _bots = Math.Max(0, Math.Min(3, n)); _s.SetBots(_bots, at(2) == "bad" || at(2) == "echo" || at(2) == "echobad" ? at(2) : ""); } break;
                case "start": if (v != null) { var w = v.Waiting(); if (w != "") _said = w; else v.Start(); } break;
            }
        }
        static void Host(string name, string how)
        {
            for (int port = Wire.Port; port < Wire.Port + 10; port++) try
                {
                    var v = new Server(port, Wire.Code()); _at = string.Join(",", Invitation.Addresses().Take(4)) + (v.Port == Wire.Port ? "" : ":" + v.Port); _invite = Invitation.Make(v.Code, v.Port, Invitation.Addresses()); _s = new Session(_b, v, new Client(new IPEndPoint(IPAddress.Loopback, v.Port), v.Code, Text.Name(name))); if (Steam.Ready && (how == "public" || how == "private")) { var c = _s.Client; _s.Line = new SteamHost(Steam, v, () => c.Now(), name, how == "public"); } return;
                }
                catch (SocketException) { }
            _said = "No free port for the race. Is another program hosting one?";
        }
        static void Join(string invitation, string name)
        {
            string code; List<string> hosts; int port; var alone = Invitation.Alone(invitation, false); if (alone != null && Steam.Ready) { Enter(0, alone, name); return; }
            if (!Invitation.Read(invitation, out code, out hosts, out port)) { _said = "That isn't right yet. The IP address looks like 192.168.1.20, the code is 5 letters or digits. The host sees both on this page"; return; }
            _connecting = true; try
            {
                try { Show(); } catch (IOException) { } /* the game is just reading it: joining goes on all the same */ foreach (var h in hosts)
                {
                    IPAddress ip; if (!IPAddress.TryParse(h, out ip)) try { ip = Dns.GetHostAddresses(h).FirstOrDefault(x => x.AddressFamily == AddressFamily.InterNetwork); } catch (SocketException) { } if (ip == null) continue;
                    var c = new Client(new IPEndPoint(ip, port), code, Text.Name(name)); var end = Clock.Ms + 2500; while (Clock.Ms < end && !c.Connected && c.Error == "") Thread.Sleep(20);
                    if (c.Connected) { _s = new Session(_b, null, c); return; } var e = c.Error; c.Dispose(); if (e != "") { _said = e; return; }
                }
                _said = "No answer from the host. Is their race still open? Over the internet you both need the same virtual network, or an open port";
            }
            finally { _connecting = false; }
        }
        /// <summary>Into a race through Steam. lobby 0: the one with this code.</summary>
        static void Enter(ulong lobby, string code, string name)
        {
            if (!Steam.Ready) { _said = "Steam doesn't answer. Is it running?"; return; } SteamGuest g = null; _connecting = true; _said = ""; try
            {
                try { Show(); } catch (IOException) { } var all = new List<ulong> { lobby }; if (lobby == 0) { Steam.Warm(); all = Steam.Find("code", SteamHost.Lock(code)); if (all == null) { _said = "Steam doesn't answer. Try again in a moment"; return; } if (all.Count == 0) { _said = "No race with this code. Is it right, and is the race still open?"; return; } }
                foreach (var l in all.Take(3))
                {
                    g = new SteamGuest(Steam, l, code); if (g.Error != "") { _said = g.Error; g.Dispose(); g = null; continue; }
                    var c = new Client(g.At, g.Code, Text.Name(name)); var end = Clock.Ms + 8000; while (Clock.Ms < end && !c.Connected && c.Error == "") Thread.Sleep(20);
                    if (c.Connected) { _said = ""; _s = new Session(_b, null, c) { Line = g }; g = null; return; } _said = c.Error != "" ? c.Error : "The host doesn't answer. Try again"; c.Dispose(); g.Dispose(); g = null;
                }
            }
            finally { if (g != null) g.Dispose(); _connecting = false; }
        }
        static void Search()
        {
            if (_searching) return; if (!Steam.Ready) { _list = "no"; return; } _searching = true; if (_races == null) _list = "busy";
            Safe.Thread(() => { try { Steam.Warm(); var r = Found.All(Steam); if (r != null) _races = r; _list = r == null ? "no" : "ok"; } catch (Exception) { _list = "no"; } finally { _searching = false; } });
        }
        /// <summary>The clipboard: puts s there, or with null gives what is there. It only works from a thread of its own.</summary>
        static string Clip(string s)
        {
            string r = ""; var t = new Thread(() => { try { if (s != null) System.Windows.Forms.Clipboard.SetText(s); else r = System.Windows.Forms.Clipboard.GetText(); } catch (Exception) { } }) { IsBackground = true }; t.SetApartmentState(ApartmentState.STA); t.Start(); t.Join(2000); return r;
        }
        static string One(string s) { return s.Replace("|", " ").Replace("\r", "").Replace("\n", " "); }
        static void Show()
        {
            var t = new StringBuilder(); var s = _s; t.Append("state|" + (_connecting ? "connecting" : s == null ? "off" : s.Server != null ? "host" : "guest") + "\nsaid|" + One(_said) + "\nsteam|" + (Steam.Ready ? 1 : 0) + "\ncalled|" + _called + "\n" + (_list == "" ? "" : "list|" + _list + "\n") + (_found == "" ? "" : "found|" + _found + "\n") + (_new == "" ? "" : "new|" + _new + "\n"));
            var races = _races; if (s == null && races != null) foreach (var r in races) t.Append("r|" + r.Id + "|" + r.Name + "|" + r.Players + "|" + r.Most + "|" + (r.Ping < 0 ? -1 : (r.Ping + 2) / 5 * 5) + "|" + (r.Racing ? 1 : 0) + "|" + (r.Same ? 1 : 0) + "|" + r.Laps + "|" + r.Stage + "|" + One(r.Title) + "\n");
            if (s != null)
            {
                var line = s.Line as SteamHost; if (line != null) t.Append("online|" + line.State + "\nopen|" + (line.Open ? 1 : 0) + "\n");
                var l = s.Client.Now(); var v = s.Server; t.Append("note|" + One(l.Phase == Phase.Lobby || s.Client.Lost ? s.Note() : l.Phase == Phase.Results ? "Finished" : "A race is on") + "\n"); if (v != null) t.Append("code|" + v.Code + "\nat|" + _at + "\nauto|" + (v.Auto ? 1 : 0) + "\ngap|" + (int)v.Gap + "\norder|" + v.Order + "\npub|" + (_public ? v.Public : "") + "\nport|" + v.Port + "\nbots|" + _bots + "\n");
                foreach (var p in l.Players.OrderBy(p => p.Slot)) t.Append("p|" + One(p.Name) + "|" + (int)(Math.Round(p.Ping / 5) * 5) + "|" + (p.OnStage ? One(p.Stage) : "") + "|" + (p.Id == s.Client.Id ? 1 : 0) + "|" + p.Id + "|" + p.Has + "\n"); if (l.Stage != "") t.Append("stage|" + l.Stage + "\ntitle|" + One(l.Title) + "\nmetres|" + l.Metres + "\n"); if (l.Weather != "") t.Append("weather|" + l.Weather + "\n"); if (l.Seq != 0) t.Append("ready|" + (l.Ready ? 1 : 0) + "\nthin|" + (l.Thin ? 1 : 0) + "\nlaps|" + l.Laps + "\n");
            }
            foreach (var q in Levels.Known()) t.Append("level|" + q.Key + "|" + q.Value + "\n"); t.Append("end\n"); var x = t.ToString(); if (x == _last) return; File.WriteAllText(Path.Combine(_dir, "ui.txt"), x, new UTF8Encoding(false)); _last = x;
        }
    }
}

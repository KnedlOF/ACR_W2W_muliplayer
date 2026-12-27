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
[assembly: System.Reflection.AssemblyVersion("0.8.2.0")]

namespace W2W
{
    /// <summary>One session: the connection, the host's part if this is the host, and the thread between them and the game.</summary>
    public class Session : IDisposable
    {
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
        public readonly Server Server; public readonly Client Client; public readonly List<Bot> Bots = new List<Bot>(); readonly Bridge _b; readonly Thread _t; volatile bool _stop; volatile FromGame _g; string _kind = ""; double _on = -1e9; uint _key; bool _first = true;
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
            if (Client.Error != "") return Client.Error; if (Client.Lost) return "The connection is gone. Trying again"; var l = Client.Now(); if (l.Phase != Phase.Lobby) return ""; if (Server == null) return "Waiting for the host to start"; var w = Server.Waiting(); if (w != "") return w; if (l.Players.Count < 2) return "Waiting for other players"; return "Everybody is here. F9 starts the race";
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
        public void Dispose() { _stop = true; _t.Join(500); foreach (var x in Bots) x.Dispose(); Client.Dispose(); if (Server != null) Server.Dispose(); _b.Clear(); }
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
        /// <summary>This PC's addresses. A virtual network such as Tailscale is among them. The ones with a way out come first.</summary>
        public static List<string> Addresses()
        {
            return NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback).OrderByDescending(n => n.GetIPProperties().GatewayAddresses.Count > 0)
                .SelectMany(n => n.GetIPProperties().UnicastAddresses).Select(a => a.Address).Where(a => a.AddressFamily == AddressFamily.InterNetwork && !a.ToString().StartsWith("169.254")).Select(a => a.ToString()).Distinct().ToList();
        }
    }

    public static class InGame
    {
        static string _dir; static Bridge _b; static volatile Session _s; static string _said = "", _last = "", _invite = "", _found = "", _at = ""; static int _bots; static bool _public; static bool _connecting, _started;
        public static void Start(string net)
        {
            if (_started) return; _started = true; _dir = Path.GetFullPath(Path.Combine(net, "..", "link")); Directory.CreateDirectory(_dir); foreach (var f in new[] { "cmd.txt", "cmd.tmp", "ui.txt" }) File.Delete(Path.Combine(_dir, f));
            _b = new Bridge(_dir); AppDomain.CurrentDomain.ProcessExit += (o, e) => { var s = _s; if (s != null) { s.Client.Goodbye(); if (s.Server != null) s.Server.Goodbye(); } }; Safe.Thread(Run);
        }
        public static void Stop() { End(); _b.Dispose(); _started = false; }
        static void Run()
        {
            double next = 0;
            while (_started)
            {
                try
                {
                    var f = Path.Combine(_dir, "cmd.txt"); if (File.Exists(f)) { var l = File.ReadAllLines(f, Encoding.UTF8); File.Delete(f); foreach (var x in l) Do(x.Split('|')); next = 0; }
                    var s = _s; if (s != null && s.Client.Error != "") { var e = s.Client.Error; End(); _said = e; }
                    if (Clock.Ms > next) { next = Clock.Ms + 200; Show(); }
                }
                catch (Exception) { } // a file in use, or anything else: next time
                Thread.Sleep(40);
            }
        }
        static void End() { var s = _s; _s = null; _bots = 0; _public = false; if (s != null) s.Dispose(); }
        static void Do(string[] a)
        {
            Func<int, string> at = i => a.Length > i ? a[i] : ""; int n; int.TryParse(at(1), out n); var v = _s == null ? null : _s.Server; if (a[0] != "note" && a[0] != "stage") _said = "";
            switch (a[0])
            {
                case "host": if (_s == null) Host(at(1)); break;
                case "join": if (_s == null) Join(at(2) != "" ? at(2) : Clip(null), at(1)); break;
                case "leave": End(); break;
                case "look": { string code; List<string> at_; int port; _found = Invitation.Read(Clip(null), out code, out at_, out port) ? string.Join(",", at_) + (port == Wire.Port ? "" : ":" + port) + "|" + code : ""; } break; // an invitation in the clipboard fills in the join page
                case "public": if (v != null) { _public = n == 1; if (_public && (v.Public == "" || v.Public == "?")) v.AskPublic(); } break;
                case "order": if (v != null) v.Order = Math.Max(0, Math.Min(2, n)); break;
                case "up": if (v != null) v.Up(n); break;
                case "place": { int to; if (v != null && int.TryParse(at(2), out to)) v.Place(n, to); } break;
                case "stage": if (v != null) v.Pick(at(1)); break;
                case "copy": if (v != null) { Clip(_public && v.Public.Contains(".") ? _invite.Replace("ACR W2W " + v.Code + " ", "ACR W2W " + v.Code + " " + v.Public + ",") : _invite); _said = "The invitation is copied. Paste it into a message to the others"; } break;
                case "auto": if (v != null) v.Auto = n == 1; break;
                case "gap": if (v != null) v.Gap = Math.Max(0, Math.Min(120, n)); break;
                case "bots": if (v != null) { for (int i = 0; i < 100 && !_s.Client.Connected; i++) Thread.Sleep(10); /* the host has the first seat */ _bots = Math.Max(0, Math.Min(3, n)); _s.SetBots(_bots, at(2) == "bad" || at(2) == "echo" || at(2) == "echobad" ? at(2) : ""); } break;
                case "start": if (v != null) { var w = v.Waiting(); if (w != "") _said = w; else v.Start(); } break;
            }
        }
        static void Host(string name)
        {
            for (int port = Wire.Port; port < Wire.Port + 10; port++) try
                {
                    var v = new Server(port, Wire.Code()); _at = string.Join(",", Invitation.Addresses().Take(4)) + (v.Port == Wire.Port ? "" : ":" + v.Port); _invite = Invitation.Make(v.Code, v.Port, Invitation.Addresses()); _s = new Session(_b, v, new Client(new IPEndPoint(IPAddress.Loopback, v.Port), v.Code, Text.Name(name))); return;
                }
                catch (SocketException) { }
            _said = "No free port for the race. Is another program hosting one?";
        }
        static void Join(string invitation, string name)
        {
            string code; List<string> hosts; int port; if (!Invitation.Read(invitation, out code, out hosts, out port)) { _said = "That isn't right yet. The IP address looks like 192.168.1.20, the code is 5 letters or digits. The host sees both on this page"; return; }
            _connecting = true; try
            {
                Show(); foreach (var h in hosts)
                {
                    IPAddress ip; if (!IPAddress.TryParse(h, out ip)) try { ip = Dns.GetHostAddresses(h).FirstOrDefault(x => x.AddressFamily == AddressFamily.InterNetwork); } catch (SocketException) { } if (ip == null) continue;
                    var c = new Client(new IPEndPoint(ip, port), code, Text.Name(name)); var end = Clock.Ms + 2500; while (Clock.Ms < end && !c.Connected && c.Error == "") Thread.Sleep(20);
                    if (c.Connected) { _s = new Session(_b, null, c); return; } var e = c.Error; c.Dispose(); if (e != "") { _said = e; return; }
                }
                _said = "No answer from the host. Is their race still open? Over the internet you both need the same virtual network, or an open port";
            }
            finally { _connecting = false; }
        }
        /// <summary>The clipboard: puts s there, or with null gives what is there. It only works from a thread of its own.</summary>
        static string Clip(string s)
        {
            string r = ""; var t = new Thread(() => { try { if (s != null) System.Windows.Forms.Clipboard.SetText(s); else r = System.Windows.Forms.Clipboard.GetText(); } catch (Exception) { } }) { IsBackground = true }; t.SetApartmentState(ApartmentState.STA); t.Start(); t.Join(2000); return r;
        }
        static string One(string s) { return s.Replace("|", " ").Replace("\r", "").Replace("\n", " "); }
        static void Show()
        {
            var t = new StringBuilder(); var s = _s; t.Append("state|" + (_connecting ? "connecting" : s == null ? "off" : s.Server != null ? "host" : "guest") + "\nsaid|" + One(_said) + "\n" + (_found == "" ? "" : "found|" + _found + "\n"));
            if (s != null)
            {
                var l = s.Client.Now(); var v = s.Server; t.Append("note|" + One(l.Phase == Phase.Lobby || s.Client.Lost ? s.Note() : l.Phase == Phase.Results ? "Finished" : "A race is on") + "\n"); if (v != null) t.Append("code|" + v.Code + "\nat|" + _at + "\nauto|" + (v.Auto ? 1 : 0) + "\ngap|" + (int)v.Gap + "\norder|" + v.Order + "\npub|" + (_public ? v.Public : "") + "\nport|" + v.Port + "\nbots|" + _bots + "\n");
                foreach (var p in l.Players.OrderBy(p => p.Slot)) t.Append("p|" + One(p.Name) + "|" + (int)(Math.Round(p.Ping / 5) * 5) + "|" + (p.OnStage ? One(p.Stage) : "") + "|" + (p.Id == s.Client.Id ? 1 : 0) + "|" + p.Id + "\n"); if (l.Stage != "") t.Append("stage|" + l.Stage + "\n");
            }
            t.Append("end\n"); var x = t.ToString(); if (x == _last) return; File.WriteAllText(Path.Combine(_dir, "ui.txt"), x, new UTF8Encoding(false)); _last = x;
        }
    }
}

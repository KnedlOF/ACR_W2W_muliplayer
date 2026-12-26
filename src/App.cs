using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Threading;
using System.Windows.Forms;

[assembly: System.Reflection.AssemblyTitle("ACR W2W")]
[assembly: System.Reflection.AssemblyVersion("0.1.0.0")]

namespace W2W
{
    /// <summary>One session: the connection, the host's part if this is the host, and the thread between them and the game.</summary>
    public class Session : IDisposable
    {
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
        [System.Runtime.InteropServices.DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
        public readonly Server Server; public readonly Client Client; public readonly List<Bot> Bots = new List<Bot>(); readonly Bridge _b; readonly Thread _t; volatile bool _stop; volatile FromGame _g; uint _key; bool _first = true; public volatile string Trouble = "";
        public Bridge Bridge { get { return _b; } } public FromGame Game { get { return _b.GameThere ? _g : null; } }
        public Session(Bridge b, bool host, IPEndPoint at, string code, string name)
        {
            _b = b; if (host) { Server = new Server(at.Port, code); at = new IPEndPoint(IPAddress.Loopback, Server.Port); } Client = new Client(at, code, name); _t = new Thread(Run) { IsBackground = true, Priority = ThreadPriority.AboveNormal }; _t.Start();
        }
        public void SetBots(int n, Line line) { while (Bots.Count > n) { Bots[Bots.Count - 1].Dispose(); Bots.RemoveAt(Bots.Count - 1); } while (Bots.Count < n) Bots.Add(new Bot(new IPEndPoint(IPAddress.Loopback, Server.Port), Server.Code, Bots.Count, line, () => Game, _b.Road)); }
        public string Note()
        {
            if (Client.Error != "") return Client.Error; var l = Client.Now(); if (l.Phase != Phase.Lobby) return ""; if (Server == null) return "Waiting for the host to start"; var w = Server.Waiting(); if (w != "") return w; if (Client.Now().Players.Count < 2) return "Waiting for other players"; return "Everybody is here. F9 starts the race";
        }
        void Run()
        {
            timeBeginPeriod(1); double next = 0, note = 0; var says = "";
            while (!_stop)
            {
                try
                {
                    var g = _b.Read(); var l = Client.Now();
                    if (g != null) { _g = g; Client.Tell(g.Car, g.Stage, g.OnStage, g.Race, g.Finish); if (g.OnStage) Client.Move(g.S); if (_first) { _first = false; _key = g.BeginKey; } else if (g.BeginKey != _key) { _key = g.BeginKey; if (Server != null) Client.Begin(); } }
                    else if (!_b.GameThere) Client.Tell("", "", false, l.Race, -1);
                    if (Clock.Ms > note) { note = Clock.Ms + 250; says = Note(); } if (Clock.Ms > next) { next = Clock.Ms + 7; _b.Write(Client, Server != null, says); }
                }
                catch (IOException e) { Trouble = e.Message; }
                Thread.Sleep(2);
            }
            timeEndPeriod(1);
        }
        public void Dispose() { _stop = true; _t.Join(500); foreach (var x in Bots) x.Dispose(); Client.Dispose(); if (Server != null) Server.Dispose(); }
    }

    public class Main : Form
    {
        static readonly Color Back = Color.FromArgb(22, 23, 27), Panel_ = Color.FromArgb(33, 35, 41), Fore = Color.FromArgb(235, 235, 235), Dim = Color.FromArgb(160, 163, 172), Red = Color.FromArgb(214, 30, 36);
        readonly string _home = AppDomain.CurrentDomain.BaseDirectory, _set; readonly Bridge _b; Session _s; readonly System.Windows.Forms.Timer _t = new System.Windows.Forms.Timer { Interval = 250 };
        readonly TextBox _name, _addr, _code, _port; readonly Button _host, _join, _leave, _start, _put, _copy; readonly Label _state, _list, _where; readonly NumericUpDown _gap, _bots; readonly CheckBox _auto, _bad; readonly Panel _before, _during;
        public Main(string[] args)
        {
            Text = "ACR W2W 0.1 - wheel to wheel"; Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); BackColor = Back; ForeColor = Fore; Font = new Font("Segoe UI", 10); ClientSize = new Size(620, 500); FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false; StartPosition = FormStartPosition.CenterScreen; AutoScaleMode = AutoScaleMode.Dpi;
            _set = Path.Combine(_home, "settings.txt"); _b = new Bridge(Path.Combine(_home, "link")); var set = File.Exists(_set) ? File.ReadAllLines(_set) : new string[0]; Func<int, string, string> had = (i, d) => set.Length > i ? set[i] : d;
            Add(this, new Label { Text = "WHEEL TO WHEEL", Font = new Font("Segoe UI", 18, FontStyle.Bold), AutoSize = true }, 20, 14); Add(this, new Label { Text = "Up to 4 cars on one stage. One of you hosts.", ForeColor = Dim, AutoSize = true }, 23, 50);
            _put = Btn(this, "Put in the game", 430, 22, 170, false); _put.Click += (o, e) => { var at = Install.FindGame(); if (Install.InGame(at, _home)) { Say(Install.Remove(at)); return; } var bad = Install.Put(Install.FindGame(), _home, _b.Dir); if (bad != "") Say(bad); else Say("Done. Now start the game from Steam."); };
            _before = new Panel { BackColor = Back }; Add(this, _before, 0, 84, 620, 260); Lab(_before, "Your name", 20, 8); _name = Box(_before, had(0, ""), 20, 32, 240); 
            var h = new Panel { BackColor = Panel_ }; Add(_before, h, 20, 76, 280, 176); Add(h, new Label { Text = "Host", Font = new Font("Segoe UI", 13, FontStyle.Bold), AutoSize = true }, 14, 10); Add(h, new Label { Text = "The race runs on your computer. You\nget a code to give to the others.", ForeColor = Dim, AutoSize = true }, 15, 40); Lab(h, "Port (UDP)", 15, 92); _port = Box(h, had(1, Wire.Port.ToString()), 105, 88, 80); _host = Btn(h, "Host a race", 15, 128, 250, true);
            var j = new Panel { BackColor = Panel_ }; Add(_before, j, 320, 76, 280, 176); Add(j, new Label { Text = "Join", Font = new Font("Segoe UI", 13, FontStyle.Bold), AutoSize = true }, 14, 10); Lab(j, "Host's address", 15, 48); _addr = Box(j, had(2, ""), 125, 44, 140); Lab(j, "Code", 15, 88); _code = Box(j, "", 125, 84, 140); _join = Btn(j, "Join", 15, 128, 250, true);
            _during = new Panel { BackColor = Back, Visible = false }; Add(this, _during, 0, 84, 620, 330); _where = new Label { ForeColor = Fore }; Add(_during, _where, 20, 4, 440, 62); _copy = Btn(_during, "Copy invitation", 460, 6, 140, false); _copy.Click += (o, e) => { try { Clipboard.SetText(Invite()); } catch (System.Runtime.InteropServices.ExternalException) { } };
            _list = new Label { BackColor = Panel_, Font = new Font("Consolas", 11), Padding = new Padding(12, 10, 0, 0) }; Add(_during, _list, 20, 72, 580, 128);
            _start = Btn(_during, "Start the race (F9 in the game)", 20, 212, 280, true); _start.Click += (o, e) => { if (_s == null || _s.Server == null) return; var w = _s.Server.Waiting(); if (w != "") Say(w); else _s.Server.Start(); }; _leave = Btn(_during, "Leave", 460, 212, 140, false); _leave.Click += (o, e) => End();
            _auto = new CheckBox { Text = "Start by itself when everybody is on the stage", AutoSize = true, Checked = true }; Add(_during, _auto, 22, 254); Lab(_during, "Seconds between cars (0: all together)", 20, 282); _gap = new NumericUpDown { Maximum = 120, BackColor = Panel_, ForeColor = Fore }; Add(_during, _gap, 290, 280, 60);
            Lab(_during, "Test drivers", 380, 256); _bots = new NumericUpDown { Maximum = 3, BackColor = Panel_, ForeColor = Fore }; Add(_during, _bots, 480, 254, 50); _bad = new CheckBox { Text = "over a bad connection", AutoSize = true }; Add(_during, _bad, 382, 282);
            _state = new Label { ForeColor = Dim }; Add(this, _state, 20, 424, 580, 66);
            _host.Click += (o, e) => Begin(true); _join.Click += (o, e) => Begin(false); _gap.ValueChanged += (o, e) => Rules(); _auto.CheckedChanged += (o, e) => Rules(); _bots.ValueChanged += (o, e) => Bots(); _bad.CheckedChanged += (o, e) => { if (_s != null) _s.SetBots(0, null); Bots(); };
            _t.Tick += (o, e) => Tick_(); _t.Start(); Tick_(); FormClosed += (o, e) => { End(); _b.Dispose(); };
            // for trying things out: "ACR W2W.exe" --host [test drivers] [bad]
            if (args.Length > 0 && args[0] == "--host") Shown += (o, e) => { Begin(true); int n; if (_s != null && args.Length > 1 && int.TryParse(args[1], out n)) { _bad.Checked = args.Contains("bad"); _bots.Value = Math.Max(0, Math.Min(3, n)); } };
        }
        static void Add(Control p, Control c, int x, int y, int w = 0, int h = 0) { c.Location = new Point(x, y); if (w > 0) c.Width = w; if (h > 0) c.Height = h; p.Controls.Add(c); }
        static void Lab(Control p, string s, int x, int y) { Add(p, new Label { Text = s, AutoSize = true, ForeColor = Dim }, x, y); }
        static TextBox Box(Control p, string s, int x, int y, int w) { var t = new TextBox { Text = s, BackColor = Color.FromArgb(46, 48, 56), ForeColor = Fore, BorderStyle = BorderStyle.FixedSingle }; Add(p, t, x, y, w); return t; }
        static Button Btn(Control p, string s, int x, int y, int w, bool main) { var b = new Button { Text = s, FlatStyle = FlatStyle.Flat, BackColor = main ? Red : Color.FromArgb(52, 55, 64), ForeColor = Color.White, Cursor = Cursors.Hand }; b.FlatAppearance.BorderSize = 0; Add(p, b, x, y, w, 34); return b; }
        void Say(string s) { MessageBox.Show(this, s, "ACR W2W"); }
        /// <summary>This PC's addresses. A virtual network such as Tailscale is among them.</summary>
        static List<string> Addresses() { return NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback).SelectMany(n => n.GetIPProperties().UnicastAddresses.Select(a => new { n.Name, a.Address })).Where(a => a.Address.AddressFamily == AddressFamily.InterNetwork && !a.Address.ToString().StartsWith("169.254")).Select(a => a.Address + " (" + a.Name + ")").Distinct().ToList(); }
        string Invite() { return _s == null || _s.Server == null ? "" : "ACR W2W race. Code: " + _s.Server.Code + ", port " + _s.Server.Port + ", address: "; }
        void Begin(bool host)
        {
            var name = W2W.Text.Name(_name.Text); int port; if (!int.TryParse(_port.Text, out port) || port < 1024 || port > 65535) { Say("The port is a number from 1024 to 65535."); return; } IPEndPoint at;
            if (host) at = new IPEndPoint(IPAddress.Any, port);
            else
            {
                var a = _addr.Text.Trim().Split(':'); int p = Wire.Port; if (a[0] == "" || (a.Length > 1 && !int.TryParse(a[1], out p)) || p < 1 || p > 65535) { Say("Type the host's address, like 192.168.1.20 or 192.168.1.20:27960."); return; }
                IPAddress ip; if (!IPAddress.TryParse(a[0], out ip)) try { ip = Dns.GetHostAddresses(a[0]).FirstOrDefault(x => x.AddressFamily == AddressFamily.InterNetwork); } catch (SocketException) { } if (ip == null) { Say("I can't find " + a[0] + "."); return; } at = new IPEndPoint(ip, p);
            }
            try { _s = new Session(_b, host, at, host ? Wire.Code() : _code.Text.Trim(), name); } catch (SocketException) { Say("Port " + port + " is in use by another program. Pick another one."); return; }
            try { File.WriteAllLines(_set, new[] { _name.Text, _port.Text, _addr.Text }); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            foreach (Control c in new Control[] { _start, _auto, _gap, _bots, _bad, _copy }) c.Enabled = host; _bots.Value = 0; Rules(); _before.Visible = false; _during.Visible = true; Tick_();
        }
        void Rules() { if (_s != null && _s.Server != null) { _s.Server.Gap = (float)_gap.Value; _s.Server.Auto = _auto.Checked; } }
        void Bots() { if (_s != null && _s.Server != null) _s.SetBots((int)_bots.Value, _bad.Checked ? new Line { Delay = 55, Jitter = 25, Loss = 0.03 } : new Line { Delay = 12, Jitter = 5, Loss = 0.002 }); }
        void End() { if (_s != null) { _s.Dispose(); _s = null; } _during.Visible = false; _before.Visible = true; }
        void Tick_()
        {
            if (_s == null) _b.Read(); // a session reads it by itself, all the time
            var game = Install.FindGame(); bool put = Install.InGame(game, _home); _put.Text = put ? "Take out of the game" : "Put in the game"; var state = game == null ? "I can't find Assetto Corsa Rally in your Steam libraries." : !put ? "First press Put in the game, with the game closed." : _b.GameThere ? "The game is connected." : Install.Running ? "The game runs, but the mod in it doesn't answer." + (Install.SteamHeld() ? " Close Steam and open it from its own shortcut, then start the game again." : "") : "Start the game from Steam. Then Racing > Free Practice, and pick the same stage as the host.";
            if (_s != null)
            {
                if (_s.Client.Error != "") { var e = _s.Client.Error; End(); Say(e); return; }
                var l = _s.Client.Now(); _where.Text = _s.Server != null ? "Code: " + _s.Server.Code + "     Port: " + _s.Server.Port + " UDP\nYour addresses: " + string.Join(", ", Addresses().Take(3)) : _s.Client.Connected ? "Connected to the host" : "Connecting...";
                _list.Text = string.Join("\n", l.Players.OrderBy(p => p.Finish < 0 ? double.MaxValue : p.Finish).Select(p => string.Format("{0,-22} {1,5:0} ms  {2}", p.Name, p.Ping, p.Finish >= 0 ? TimeSpan.FromMilliseconds(p.Finish).ToString(@"m\:ss\.fff") : p.OnStage ? p.Stage : "in the menu")));
                state = new[] { "Waiting. " + _s.Note(), "On the grid.", "Racing.", "Finished." }[(int)l.Phase] + "\n" + state; if (_s.Trouble != "") state += "\n" + _s.Trouble;
            }
            if (_state.Text != state) _state.Text = state;
        }
    }
    public static class Program
    {
        [STAThread]
        public static void Main(string[] a)
        {
            bool only; using (var m = new Mutex(true, "AcrW2WApp", out only))
            {
                if (!only) { MessageBox.Show("ACR W2W is already open.", "ACR W2W"); return; }
                Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false); Application.Run(new Main(a));
            }
        }
    }
}

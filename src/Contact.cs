// How the test drivers' cars are hit: the same sums as game/ACR W2W/Scripts/contact.lua (and motion.lua) has for the players' cars, with the same numbers. Change both together.
// Centimetres, degrees and seconds; a car drives along its Y. See contact.lua for the why.
using System;
using System.Collections.Generic;

namespace W2W
{
    public class Body { public double X, Y, Yaw, Vx, Vy, W /* rad/s */, Hx = 88, Hy = 217, M = 1150; }

    public class Contact
    {
        public const double Bounce = 0.15, Rub = 0.4, Apart = 100, Pull = 3, Back = 250, Out = 600, High = 110, Round = 0.8, CutX = 28, CutY = 36, Big = 120, Least = 60, Skew = 0.02, Wait = 0.25; public static bool Turn = false; // must be the same as TURN in contact.lua
        static double Rad(double d) { return d * Math.PI / 180; }
        static double Clamp(double v, double a, double b) { return v < a ? a : v > b ? b : v; }
        static double Reach(Body b, double a) { a = Math.Abs(a); var s = Math.Sqrt(Math.Max(0, 1 - a * a)); return Math.Max(a * b.Hx + s * (b.Hy - CutY), a * (b.Hx - CutX) + s * b.Hy); }
        static readonly double[,] Axes = { { 1, 0 }, { 0, 1 }, { 0.789, 0.614 }, { -0.789, 0.614 } }, Corner = { { 1, 1, 0, 1 }, { 1, 1, 1, 0 }, { -1, 1, 1, 0 }, { -1, 1, 0, 1 }, { -1, -1, 0, 1 }, { -1, -1, 1, 0 }, { 1, -1, 1, 0 }, { 1, -1, 0, 1 } };
        /// <summary>How deep two cars are in each other (0 or less: not at all), and the way from A to B.</summary>
        public static double[] Meet(Body A, Body B)
        {
            double dx = B.X - A.X, dy = B.Y - A.Y, ca = Math.Cos(Rad(A.Yaw)), sa = Math.Sin(Rad(A.Yaw)), cb = Math.Cos(Rad(B.Yaw)), sb = Math.Sin(Rad(B.Yaw)), best = 1e9, deep = 1e9, nx = 0, ny = 0; double[] X = new double[8], Y = new double[8], T = new double[8];
            for (int i = 0; i < 8; i++)
            {
                double c = i < 4 ? ca : cb, s = i < 4 ? sa : sb, ax = Axes[i % 4, 0] * c - Axes[i % 4, 1] * s, ay = Axes[i % 4, 0] * s + Axes[i % 4, 1] * c, d = dx * ax + dy * ay; if (d < 0) { ax = -ax; ay = -ay; d = -d; }
                var over = Reach(A, ax * ca + ay * sa) + Reach(B, ax * cb + ay * sb) - d; if (over <= 0) { if (deep > 0 || over < deep) { deep = over; nx = ax; ny = ay; } }
                else if (deep > 0) { X[i] = ax; Y[i] = ay; T[i] = over / (200 + Math.Max(0, (A.Vx - B.Vx) * ax + (A.Vy - B.Vy) * ay)); best = Math.Min(best, T[i]); }
            }
            if (deep <= 0) return new[] { deep, nx, ny }; nx = ny = 0; for (int i = 0; i < 8; i++) { var w = 1 - (T[i] - best) / (best * 0.25 + 0.012); if (w > 0) { nx += X[i] * w; ny += Y[i] * w; } }
            var l = Math.Sqrt(nx * nx + ny * ny); if (l < 0.01) { nx = 1; ny = 0; l = 1; } nx /= l; ny /= l; return new[] { Reach(A, nx * ca + ny * sa) + Reach(B, nx * cb + ny * sb) - dx * nx - dy * ny, nx, ny };
        }
        /// <summary>The middle of what two outlines share, B moved by sx, sy; null when they share nothing.</summary>
        public static double[] Spot(Body A, Body B, double sx, double sy)
        {
            var p = new List<double[]>(); double c = Math.Cos(Rad(A.Yaw)), s = Math.Sin(Rad(A.Yaw)), bx = B.X - A.X + sx, by = B.Y - A.Y + sy; for (int i = 0; i < 8; i++) { double x = Corner[i, 0] * (A.Hx - Corner[i, 2] * CutX), y = Corner[i, 1] * (A.Hy - Corner[i, 3] * CutY); p.Add(new[] { x * c - y * s, x * s + y * c }); }
            c = Math.Cos(Rad(B.Yaw)); s = Math.Sin(Rad(B.Yaw));
            for (int i = 0; i < 8; i++)
            {
                int k = i % 4, f = i < 4 ? 1 : -1; double ax = f * (Axes[k, 0] * c - Axes[k, 1] * s), ay = f * (Axes[k, 0] * s + Axes[k, 1] * c), h = Reach(B, ax * c + ay * s) + bx * ax + by * ay; var q = new List<double[]>();
                for (int j = 0; j < p.Count; j++) { var a = p[(j + p.Count - 1) % p.Count]; var b = p[j]; double d1 = a[0] * ax + a[1] * ay - h, d2 = b[0] * ax + b[1] * ay - h; if ((d1 <= 0) != (d2 <= 0)) { var t = d1 / (d1 - d2); q.Add(new[] { a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t }); } if (d2 <= 0) q.Add(b); }
                p = q; if (p.Count == 0) return null;
            }
            double area = 0, gx = 0, gy = 0; for (int j = 0; j < p.Count; j++) { var a = p[j]; var b = p[(j + 1) % p.Count]; var w = a[0] * b[1] - b[0] * a[1]; area += w; gx += (a[0] + b[0]) * w; gy += (a[1] + b[1]) * w; }
            if (Math.Abs(area) < 1) { gx = gy = 0; foreach (var a in p) { gx += a[0]; gy += a[1]; } return new[] { A.X + gx / p.Count, A.Y + gy / p.Count }; } return new[] { A.X + gx / (3 * area), A.Y + gy / (3 * area) };
        }
        static double Lazy(Body b) { return Turn ? 12 / (b.M * Round * 4 * (b.Hx * b.Hx + b.Hy * b.Hy)) : 0; }
        /// <summary>One hit: the change of speed and turning for A and for B; null when they part already.</summary>
        public static double[] Hit(Body A, Body B, double x, double y, double nx, double ny, double apart)
        {
            double ax = x - A.X, ay = y - A.Y, bx = x - B.X, by = y - B.Y, ia = Lazy(A), ib = Lazy(B), ma = 1 / A.M, mb = 1 / B.M, rx = B.Vx - B.W * by - A.Vx + A.W * ay, ry = B.Vy + B.W * bx - A.Vy - A.W * ax, vn = rx * nx + ry * ny, want = Math.Max(vn < -100 ? -Bounce * vn : 0, apart); if (vn >= want) return null;
            double an = ax * ny - ay * nx, bn = bx * ny - by * nx, j = (want - vn) / (ma + mb + an * an * ia + bn * bn * ib), tx = -ny, ty = nx, vt = rx * tx + ry * ty; vt = vt > 0 ? Math.Max(0, vt - 40) : Math.Min(0, vt + 40);
            double at = ax * ty - ay * tx, bt = bx * ty - by * tx, f = Clamp(-vt / (ma + mb + at * at * ia + bt * bt * ib), -Rub * j, Rub * j), jx = nx * j + tx * f, jy = ny * j + ty * f; return new[] { -jx * ma, -jy * ma, -(ax * jy - ay * jx) * ia, jx * mb, jy * mb, (bx * jy - by * jx) * ib };
        }

        class Pair { public State Last; public bool Known, Ghost = true; public double At = -9, Jumped = -9, SideX, SideY, Fast; public List<double[]> Kicks = new List<double[]>(); public double[] Jolt; }
        readonly Dictionary<int, Pair> _pairs = new Dictionary<int, Pair>(); double _calm = -9;
        /// <summary>This car was just put somewhere: nobody is hit until it is clear of everybody.</summary>
        public void Calm(double now) { _calm = now; }
        static void Felt(Pair p, State s) // see motion.lua
        {
            double d = s.T / 1000 - p.Last.T / 1000; if (d <= 0 || d > 0.3) return; double x = s.Vx - p.Last.Vx - p.Last.Ax * d, y = s.Vy - p.Last.Vy - p.Last.Ay * d, far = Math.Sqrt(x * x + y * y); if (far < Least || far < 4000 * d) return;
            for (int i = 0; i < p.Kicks.Count; i++) { var k = p.Kicks[i]; var size = k[1] * k[1] + k[2] * k[2]; if (size > Least * Least && x * k[1] + y * k[2] > 0.35 * size) { p.Kicks.RemoveAt(i); return; } }
            if (p.Jolt != null && s.T / 1000 - p.Jolt[0] < 0.06) { p.Jolt[1] += x; p.Jolt[2] += y; p.Jolt[3] += s.YawRate - p.Last.YawRate; } else p.Jolt = new[] { s.T / 1000, x, y, s.YawRate - p.Last.YawRate };
        }
        /// <summary>One look at everybody else. Changes the speed and the turning of `a`; true when it was hit or pushed. `now` in seconds, in the clock of State.T.</summary>
        public bool Step(Body a, double z, Dictionary<int, State> cars, double now, double dt)
        {
            bool any = false, calm = now - _calm < 0.6; List<int> gone = null; foreach (var id in _pairs.Keys) if (!cars.ContainsKey(id)) (gone = gone ?? new List<int>()).Add(id); if (gone != null) foreach (var id in gone) _pairs.Remove(id);
            foreach (var one in cars)
            {
                Pair p; var s = one.Value; if (!_pairs.TryGetValue(one.Key, out p)) _pairs[one.Key] = p = new Pair();
                if (!p.Known || p.Last.Seq != s.Seq) { if (p.Known) { Felt(p, s); double t = (s.T - p.Last.T) / 1000; if (t > 3 || Math.Abs(s.X - p.Last.X - s.Vx * t) + Math.Abs(s.Y - p.Last.Y - s.Vy * t) > 450) p.Jumped = now; } else p.Jumped = now; p.Kicks.RemoveAll(k => s.T / 1000 > k[0] + (k[1] * k[1] + k[2] * k[2] > Big * Big ? Wait : Skew)); p.Last = s; p.Known = true; }
                double age = now - s.T / 1000, d = Clamp(age, -0.1, 0.3), even = Clamp(age - 0.3, 0, 0.2); var b = new Body { X = s.X + s.Vx * d + s.Ax * d * d / 2 + (s.Vx + s.Ax * d) * even, Y = s.Y + s.Vy * d + s.Ay * d * d / 2 + (s.Vy + s.Ay * d) * even, Yaw = s.Yaw + s.YawRate * d, Vx = s.Vx + s.Ax * d, Vy = s.Vy + s.Ay * d, W = Rad(Clamp(s.YawRate, -400, 400)) };
                foreach (var k in p.Kicks) { var e = Clamp(now - k[0], 0, 0.4); b.X += k[1] * e; b.Y += k[2] * e; b.Yaw += k[3] * e; b.Vx += k[1]; b.Vy += k[2]; b.W += Rad(k[3]); }
                var left = Math.Exp(-dt / 0.2); var far = Math.Sqrt(p.SideX * p.SideX + p.SideY * p.SideY); if (far * (1 - left) > Back * dt) left = 1 - Back * dt / far; p.SideX *= left; p.SideY *= left; if (p.Jolt != null && now - p.Jolt[0] > 0.3) p.Jolt = null;
                if (!(Math.Abs(b.X - a.X) + Math.Abs(b.Y - a.Y) < 900 && Math.Abs(s.Z - z) < High && Math.Abs(b.Vx) < 12000 && Math.Abs(b.Vy) < 12000)) { p.SideX = p.SideY = 0; if (age < 0.6 && !calm && now - p.Jumped >= 0.6) p.Ghost = false; continue; }
                p.Fast = Math.Max(Math.Sqrt((a.Vx - b.Vx) * (a.Vx - b.Vx) + (a.Vy - b.Vy) * (a.Vy - b.Vy)) + 150 * Math.Abs(a.W - b.W), p.Fast * Math.Exp(-dt / 0.5));
                b.X += p.SideX; b.Y += p.SideY; bool quiet = calm || age >= 0.6 || now - p.Jumped < 0.6; var m = Meet(a, b); double deep = m[0], nx = m[1], ny = m[2]; if (quiet) p.Ghost = true; if (p.Ghost) { if (deep < -5 && !quiet) p.Ghost = false; else continue; }
                bool first = now - p.At > 0.3, struck = p.Jolt != null && first && p.Jolt[1] * nx + p.Jolt[2] * ny > 0; if (deep <= 0 && !(struck && deep > -80)) continue;
                if (first && deep > 100 + Math.Max(0, (a.Vx - b.Vx) * nx + (a.Vy - b.Vy) * ny) * dt * 2) { p.Ghost = true; continue; }
                if (struck) { b.Vx -= p.Jolt[1]; b.Vy -= p.Jolt[2]; b.W -= Rad(p.Jolt[3]); p.Jolt = null; } double sx = 0, sy = 0; if (deep > 0) { var step = Math.Min(deep, (p.Fast * 1.5 + Out) * dt); p.SideX += nx * step; p.SideY += ny * step; } else { sx = -nx * (2 - deep); sy = -ny * (2 - deep); }
                var at = Spot(a, b, sx, sy) ?? new[] { a.X + nx * 80, a.Y + ny * 80 }; var off = Math.Sqrt(p.SideX * p.SideX + p.SideY * p.SideY); var h = Hit(a, b, at[0], at[1], nx, ny, !struck && off > 3 ? Math.Min(Apart, off * Pull) : 0); if (deep > 0 || h != null) p.At = now; if (h == null) continue;
                if (!(Math.Sqrt(h[0] * h[0] + h[1] * h[1]) <= 4000)) continue; a.Vx += h[0]; a.Vy += h[1]; a.W += h[2]; any = true; if (!struck && p.Kicks.Count < 24) p.Kicks.Add(new[] { now, h[3], h[4], h[5] * 180 / Math.PI });
            }
            return any;
        }
    }
}

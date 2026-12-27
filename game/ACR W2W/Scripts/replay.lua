-- The other cars in the game's own replay. The game's recorder knows nothing of them, so where they were is kept here, twenty times a second,
-- against the clock of the game's recorder. While the replay plays, that clock says where to put them: pausing, rewinding and jumping need nothing extra.
-- About 30 bytes a moment: a quarter of an hour of three cars is under 2 MB.
local M = require("motion")
local R = { RATE = 0.045, PER = 100, KEEP = 240 } -- seconds between moments; moments in a piece; pieces kept for one car (20 minutes)
local FORM = "<ffffi2i2i2i2I2BBB"; local SIZE = string.packsize(FORM)
local tape, last_t = {}, -1 -- by player id: { car, name, slot, done = { { from, to, moments } }, open = { moment, ... }, hurt = { { time, damage } } }
local mgr, mgr_next, was, checked, cars, fresh, hide = nil, 0, false, nil, nil, 0, nil
local function ok(o) return o ~= nil and o:IsValid() end
local function turn(a) return (a + 180) % 360 - 180 end
local function round(v, least, most) return math.floor(math.max(least, math.min(most, v)) + 0.5) end
local function manager(now)
    if ok(mgr) then return mgr end; mgr = nil; if now < mgr_next and mgr_next - now < 5 then return end; mgr_next = now + 2
    for _, o in ipairs(FindAllOf("ReplayManager") or {}) do if ok(o) and o:GetFullName():find("PersistentLevel") then mgr = o; return o end end
end
local function seal(c) local n = #c.open; if n == 0 then return end; c.done[#c.done + 1] = { c.from, c.to, table.concat(c.open), n }; c.open = {}; if #c.done > R.KEEP then table.remove(c.done, 1) end end
local function cut(t) -- the game began its recording again, or from an earlier point: what came after that is gone
    for id, c in pairs(tape) do seal(c); while #c.done > 0 and c.done[#c.done][1] > t do c.done[#c.done] = nil end
        local d = c.done[#c.done]; if d and d[2] > t then local n = d[4]; while n > 1 and string.unpack("<f", d[3], (n - 1) * SIZE + 1) > t do n = n - 1 end; d[3] = d[3]:sub(1, n * SIZE); d[4] = n; d[2] = string.unpack("<f", d[3], (n - 1) * SIZE + 1) end
        while #c.hurt > 0 and c.hurt[#c.hurt][1] > t do c.hurt[#c.hurt] = nil end; if not d then tape[id] = nil end end
end
function R.clear() tape = {}; last_t = -1; mgr = nil; was = false; cars = nil end -- another stage

local next_at = 0
function R.record(others, now) -- every picture, after the cars were placed
    if now < next_at and next_at - now < 1 then return end; next_at = now + R.RATE; local m = manager(now); if not m then return end
    local t = m:GetTime(); if m:GetMaxTime() - t > 0.1 then return end -- not recording: in its menu after a replay
    if t < last_t - 0.001 then cut(t) elseif t - last_t < 0.01 then return end; last_t = t
    for id, o in pairs(others) do local p = o.motion.shown; if p and o.pivot and not o.gone then
            local c = tape[id]; if c and c.car ~= o.car then c = nil end; if not c then c = { car = o.car, done = {}, open = {}, hurt = {} }; tape[id] = c end; c.name = o.name; c.slot = o.slot
            local z, pitch, roll = p.z, p.pitch, p.roll; if o.state.flags % 2 == 1 and o.sane and o.body then z, pitch, roll = o.body[1], o.body[2], o.body[3] end
            if o.damage and o.damage ~= c.last_hurt then c.last_hurt = o.damage; c.hurt[#c.hurt + 1] = { t, o.damage }; if #c.hurt > 400 then table.remove(c.hurt, 1) end end
            if #c.open == 0 then c.from = t end; c.to = t
            c.open[#c.open + 1] = string.pack(FORM, t, p.x, p.y, z, round(turn(pitch) * 180, -32767, 32767), round(turn(p.yaw) * 180, -32767, 32767), round(turn(roll) * 180, -32767, 32767), round(p.steer * 100, -32767, 32767), round(p.rpm, 0, 65535), round(p.gas * 255, 0, 255), round(p.brake * 255, 0, 255), round(p.lamps, 0, 255))
            if #c.open >= R.PER then seal(c) end end end
end

local function moment(d, i) local s = {}; s.t, s.x, s.y, s.z, s.pitch, s.yaw, s.roll, s.steer, s.rpm, s.gas, s.brake, s.lamps = string.unpack(FORM, d[3], (i - 1) * SIZE + 1); s.pitch = s.pitch / 180; s.yaw = s.yaw / 180; s.roll = s.roll / 180; s.steer = s.steer / 100; s.gas = s.gas / 255; s.brake = s.brake / 255; return s end
local function find(c, t) -- the car at that time, between the two moments around it; nil when it was not there
    local done = c.done; local a, b = 1, #done; if b == 0 or t < done[1][1] - 0.15 or t > done[b][2] + 0.5 then return end
    while a < b do local h = (a + b) // 2; if done[h][2] >= t then b = h else a = h + 1 end end; local d = done[a] -- the first piece that ends after t
    if t <= d[1] then local e = done[a - 1]; if e then local p, q = moment(e, e[4]), moment(d, 1); if q.t - p.t < 0.5 then return p, q end end; if d[1] - t < 0.15 then return moment(d, 1) end; return end
    local i, j = 1, d[4]; while i < j do local h = (i + j) // 2; if string.unpack("<f", d[3], (h - 1) * SIZE + 1) >= t then j = h else i = h + 1 end end
    if i == 1 then return moment(d, 1) end; local p, q = moment(d, i - 1), moment(d, i); if t > q.t then return q end; if q.t - p.t > 0.5 then return end; return p, q
end
local function pose(c, t, speed)
    local p, q = find(c, t); if not p then return end; p.vx, p.vy, p.vz, p.ax, p.ay, p.yr = 0, 0, 0, 0, 0, 0; if not q then return p end; local dt = q.t - p.t; if dt <= 0 then return p end; local k = math.max(0, math.min(1, (t - p.t) / dt))
    if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 + (q.z - p.z) ^ 2 > 1500 ^ 2 then if k > 0.5 then q.vx, q.vy, q.vz, q.ax, q.ay, q.yr = 0, 0, 0, 0, 0, 0; return q end; return p end -- put back on the road: no flight in between
    p.vx = (q.x - p.x) / dt * speed; p.vy = (q.y - p.y) / dt * speed; p.vz = (q.z - p.z) / dt * speed
    for _, n in ipairs({ "x", "y", "z", "steer", "rpm", "gas" }) do p[n] = p[n] + (q[n] - p[n]) * k end; for _, n in ipairs({ "pitch", "yaw", "roll" }) do p[n] = p[n] + turn(q[n] - p[n]) * k end; return p
end

local function finish() -- the replay is left: the cars wait unseen, until main.lua goes on with where the network has everybody
    was = false; for _, o in pairs(cars or {}) do if o.taped then o.taped = nil; o.motion = M.new(); o.quiet = nil; o.damage = nil; o.solid = nil; if hide then pcall(hide, o, true) end end end; cars = nil
end
function R.playing(now) -- is the replay on, and do we have cars for it?
    if checked == now then return was end; checked = now; local m = manager(now); local on = m ~= nil and next(tape) ~= nil and m:IsPlaying(true)
    if on and not was then was = true; for _, c in pairs(tape) do seal(c) end; fresh = 0 elseif was and not on then finish() end; return was
end
local function wheels(o, p, dt) -- the body with the physics lies somewhere else during a replay, so the wheels are turned here
    local a = math.rad(p.yaw + 90); o.spin = ((o.spin or 0) - (p.vx * math.cos(a) + p.vy * math.sin(a)) * dt / 32) % (4 * math.pi); local sx, cx = math.sin(o.spin / 2), math.cos(o.spin / 2); local h = math.rad(p.steer) / 2; local sh, ch = math.sin(h), math.cos(h)
    for _, w in ipairs(o.wheels) do if w[5] and ok(w[1]) then local x, y, z, q = sx, 0, 0, cx; if w[4] then x, y, z, q = ch * sx, sh * sx, sh * cx, ch * cx end; if w[3] then x, y, z, q = y, -x, q, -z end
        w[1]:K2_SetRelativeTransform({ Translation = w[5], Rotation = { X = x, Y = y, Z = z, W = q }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false, {}, true) end end
end
function R.any() return next(tape) ~= nil end -- main.lua keeps the cars (unseen) as long as they may be wanted for a replay: making one during a replay is asking for a crash
-- hands: the functions of main.lua that place and hide a car: dress(c, now, turn, frame), away(c, gone), hurt(c, damage). The hidden bodies are left alone: moving them during a replay crashed the game.
function R.step(others, now, dt, pc, hands)
    local m = manager(now); if not m then return end; cars = others; hide = hands.away; fresh = fresh + 1; dt = math.min(dt, 0.1); local t, still = m:GetTime(), m:IsPaused(); local speed = still and 0 or m:GetTimeMultiplier() * (m:IsRewindMode() and -1 or 1); local eye = pc.PlayerCameraManager:GetCameraLocation()
    for id, c in pairs(tape) do
        local o = others[id]; if o and o.car ~= c.car then o = nil end; local s = pose(c, t, speed)
        if o and ok(o.actor) and o.pivot then if not o.taped then o.taped = true; o.motion = M.new(); o.damage = nil end; o.name = c.name; o.slot = c.slot; o.heard = now
            if not s then hands.away(o, true); o.solid = nil else
                s.t = now; s.seq = fresh; o.state = s; s.flags = 0; o.motion.last = s; local p = M.at(o.motion, now)
                hands.away(o, false); if not o.solid then o.solid = true; o.actor:SetActorEnableCollision(false) end -- the game replays the cones by itself
                o.p = p; o.sane = false; o.ahead = true; o.pos = { X = p.x, Y = p.y, Z = p.z }; local far = math.sqrt((p.x - eye.X) ^ 2 + (p.y - eye.Y) ^ 2 + (p.z - eye.Z) ^ 2); o.far = far < 30000 and math.min(far, 1100) or far; hands.dress(o, now, fresh, fresh); if far < 15000 then wheels(o, p, dt) end -- a camera beside the road looks at them through a long lens
                local quiet = still or math.abs(speed) > 2 or speed < 0; if o.sound and quiet ~= o.quiet then o.quiet = quiet; for _, x in ipairs(o.sound) do if ok(x) then x:SetVolume(quiet and 0 or 0.6) end end end
                local hurt; for i = #c.hurt, 1, -1 do if c.hurt[i][1] <= t then hurt = c.hurt[i][2]; break end end; if hands.hurt and hurt and hurt ~= o.damage then o.damage = hurt; hands.hurt(o, hurt) end end end end
    for id, o in pairs(others) do if not tape[id] or tape[id].car ~= o.car then hands.away(o, true) end end
end
function R.size() local n, b = 0, 0; for _, c in pairs(tape) do n = n + #c.open; for _, d in ipairs(c.done) do n = n + d[4]; b = b + #d[3] end end; return n, b end
return R

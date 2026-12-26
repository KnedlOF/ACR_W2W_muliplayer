-- ACR W2W, the part inside Assetto Corsa Rally: shows the other players' cars on your stage and runs the start.
-- The network runs in the library in the net folder, inside the game too; both talk through small files in the link folder. No game file is changed.
-- It only does something in Free Practice, offline, while you are in a race of the Wheel to Wheel page: nothing it does can reach the game's own leaderboards or lobbies.
local U = require("UEHelpers"); local M = require("motion")
local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ""
local function log(s) print("[ACR W2W] " .. tostring(s) .. "\n") end
local link = here .. "../link/"
do local door, e = package.loadlib((here .. "../net/W2WDoor.dll"):gsub("/", "\\"), "start"); if not door then log("the net folder is missing or blocked: " .. tostring(e)); return end; door() end

local G, K, KM = StaticFindObject("/Script/Engine.Default__GameplayStatics"), StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"), StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
local function ok(o) return o ~= nil and o:IsValid() end
local pc -- the player's controller: looking it up costs a third of a millisecond, so that is done ten times a second and not for every use
local said = {}
local function try(what, f) local good, e = pcall(f); if not good then e = what .. ": " .. tostring(e); if not said[e] then said[e] = true; log(e) end end; return good end
local function live(class) for _, o in ipairs(FindAllOf(class) or {}) do if ok(o) then local n = o:GetFullName(); if not n:find("Default__") and (n:find("Transient") or n:find("PersistentLevel")) then return o end end end end

-- ------------------------------------------------------------------ the two files
local HEAD, CAR = "<I4BBBBBI4dfdc24c96", "<BBBBc24c64dfI4d" .. ("f"):rep(17)
local inn, out, in_seq, in_at, out_seq, app = nil, nil, 0, -100, 0, nil
local function text(s) return s:match("^[^%z]*") end
local function read_app(now)
    if not inn then local f = io.open(link .. "in.bin", "rb"); if not f then return end; f:setvbuf("no"); inn = f end
    inn:seek("set", 0); local b = inn:read(1024); if not b or #b < 1024 then inn:close(); inn = nil; return end
    local seq = string.unpack("<I4", b); if seq == in_seq or string.unpack("<I4", b, 1021) ~= seq then return end; in_seq = seq; if seq == 0 then app = nil; return end; in_at = now
    local a, at, count = { cars = {} }, nil, nil
    _, a.on, a.phase, a.host, a.slot, count, a.race, a.go, a.gap, a.finish, a.name, a.note, at = string.unpack(HEAD, b); a.on = a.on == 1; a.host = a.host == 1; a.name = text(a.name); a.note = text(a.note); a.count = count
    for i = 1, math.min(3, count - 1) do
        local c, s = {}, {}; c.used, c.id, c.slot, s.flags, c.name, c.car, c.finish, c.ping, s.seq, s.t, s.x, s.y, s.z, s.pitch, s.yaw, s.roll, s.vx, s.vy, s.vz, s.ax, s.ay, s.yr, s.steer, s.s, s.rpm, s.gas, s.brake, at = string.unpack(CAR, b, at)
        c.name = text(c.name); c.car = text(c.car); c.state = s; if c.used == 2 or c.used == 1 then a.cars[#a.cars + 1] = c end
    end
    app = a
end
local function z(s, n) s = s:sub(1, n - 1); return s .. ("\0"):rep(n - #s) end
local function tell(now, on, begin, race, finish, stage, car, f)
    if not out then out = io.open(link .. "out.bin", "r+b"); if not out then return end; out:setvbuf("full", 1024) end; out_seq = out_seq % 4000000000 + 1
    local b = string.pack("<I4dBI4I4dc64c64" .. ("f"):rep(17), out_seq, now, on and 1 or 0, begin, race, finish, z(stage, 64), z(car, 64), table.unpack(f)); b = b .. ("\0"):rep(252 - #b) .. string.pack("<I4", out_seq)
    out:seek("set", 0); out:write(b); out:flush()
end
local menu = require("menu")(link, log, try, live)
local ZERO = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

-- ------------------------------------------------------------------ the stage
local road, line, finish_at, stage, spline = {}, 0, 0, "", nil -- a point every 3 m, cm
local function point(s) local i = math.max(1, math.min(#road - 0.01, s / 300 + 1)); local a, b, t = road[i // 1], road[i // 1 + 1], i % 1; return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t end
local function ahead(s, reach) local x1, y1, z1 = point(s - reach); local x2, y2, z2 = point(s + reach); return x2 - x1, y2 - y1, z2 - z1 end
local function read_road(name)
    local a = live("SplinesActor"); if not a then return end; local c = a.CenterSpline
    local function at(o) local l = o:K2_GetActorLocation(); if l.X == 0 and l.Y == 0 then return nil end; return c:GetDistanceAlongSplineAtSplineInputKey(c:FindInputKeyClosestToWorldLocation(l)) end
    local first, last, most = nil, nil, 0; for _, o in ipairs(FindAllOf("RaceSector") or {}) do if ok(o) and o:GetFullName():find("PersistentLevel") then local d = at(o); if not d then return end; if o.Index == 0 then first = d elseif o.Index > most then most = o.Index; last = d end end end
    if not first or not last or last <= first then return end; road = {}; local t = { string.format("%s %.1f %.1f", name, first, last) }
    for d = 0, c:GetSplineLength(), 300 do local p = c:GetLocationAtDistanceAlongSpline(d, 1); road[#road + 1] = { p.X, p.Y, p.Z }; t[#t + 1] = string.format("%.1f %.1f %.1f", p.X, p.Y, p.Z) end
    line, finish_at, stage = first, last, name; local f = io.open(link .. "road.txt", "w"); if f then f:write(table.concat(t, "\n") .. "\nend\n"); f:close() end; log(string.format("stage %s: %d points, %.1f km from start to finish", name, #road, (last - first) / 100000))
end
local at_i
local function along(l) -- how far along the road, cm
    local function near(from, to) local best, at = 1e18, 1; for i = math.max(1, from), math.min(#road, to) do local q = road[i]; local d = (q[1] - l.X) ^ 2 + (q[2] - l.Y) ^ 2 + (q[3] - l.Z) ^ 2; if d < best then best = d; at = i end end; return at, best end
    local at, far; if at_i then at, far = near(at_i - 12, at_i + 12) end; if not at or far > 4000 ^ 2 then at = near(1, #road) end; at_i = at
    local s = (at - 1) * 300; local x, y = ahead(s, 300); local n = math.sqrt(x * x + y * y); local q = road[at]; if n == 0 then return s end; return s + ((l.X - q[1]) * x + (l.Y - q[2]) * y) / n
end

-- ------------------------------------------------------------------ the other cars
local CARS = {}; for n in ([[AlfaRomeoGiuliaGTA1300Junior/AlfaRomeoGiuliaGTAJunior1300 AlpineA110/AlpineA110 AudiQuattroGr4/AudiQuattroGr4 CitroenXsaraWRC/CitroenXsaraWRC Fiat124Abarth/Fiat124Abarth Fiat131Abarth/Fiat131Abarth
    HyundaiI20NRally2/HyundaiI20NRally2 LanciaDeltaHFIntegraleEvo/LanciaDeltaHFIntegraleEvo LanciaDeltaS4Evo2GroupS/LanciaDeltaS4Evo2GroupS LanciaDeltaS4GroupB/LanciaDeltaS4GroupB LanciaFulviaCoupeHF/LanciaFulviaCoupeHF LanciaRally037Evo2/LanciaRally037Evo2
    LanciaStratosHF/LanciaStratosHF MiniCooperS1275/MiniCooperS1275 Peugeot206WRC/Peugeot206WRC Peugeot208Rally4/Peugeot208Rally4 Peugeot306IIMaxi/Peugeot306IIMaxi SkodaFabiaRSRally2/SkodaFabiaRSRally2 SubaruImprezaS3/SubaruImprezaS3 VWPoloGTIR5/VWPoloGTIR5]]):gmatch("%S+") do CARS[n] = true end
local WHEELS = { "LF", "RF", "LR", "RR" }
-- The game's own rally cars with the game's own physics: engine, suspension and tyres on the ground, dust, leaves, mud, contact. What the game doesn't
-- allow is a second driver at the pedals. So the car rolls in neutral and is pushed to where the other player is, only by its speed. Its tyres
-- keep it pointing where it goes; the angle of a slide, the turned front wheels and the sound of the engine are put on top.
local UNSEEN = { "SplineTracker", "Respawn", "CarInputController", "VRChaseCameraSpringArmFar", "VRChaseCameraSpringArmNear", "GaugeCockpit", "CockpitLighting" } -- of no use in somebody else's car
local FINE = { "CarFX", "VehicleFXMaskZone", "FrontWindshieldComponent", "RearWindShieldComponent", "LeftSideWindShieldComponent", "RightSideWindShieldComponent", "Wipers" } -- can't be seen from far away
local CREW = { "Driver", "CoDriver", "Pacenotes", "DriverAnimations", "CoDriverAnimations" } -- once they sit they stay as they are; and all that hangs on them
local PULL, PUSH, LOST, ROOM, KNOCK = 7, 900, 700, 460, 200 -- per second; cm/s; further off than this it is put there; a car's length; cm/s lost at once
local Snd = StaticFindObject("/Script/FMODStudio.Default__FMODBlueprintStatics"); local NONE = FName("None"); local RPM, LOAD = FName("rpmEngine"), FName("loadEngine")
local others = {} -- by player id
local function turn(a) return (a + 180) % 360 - 180 end
local function remove(c) if ok(c.actor) then pcall(function() c.actor:K2_DestroyActor() end) end; c.actor = nil; c.sound = nil; c.pivot = nil; c.pos = nil end
local function clear() local any = next(others); for _, c in pairs(others) do remove(c) end; others = {}; if any then pcall(function() StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):CollectGarbage() end) end end -- otherwise the removed cars stay in memory
local function ticks(a, list, on) for _, k in ipairs(list) do pcall(function() if ok(a[k]) then a[k]:SetComponentTickEnabled(on) end end) end end
local function spot(p, up) local q = KM:Conv_RotatorToQuaternion({ Pitch = p.pitch, Yaw = p.yaw, Roll = p.roll }); return { Translation = { X = p.x, Y = p.y, Z = p.z + up }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } } end
local function room(c, p, mine, reach) -- two solid cars in one place would be thrown through the air
    local function near(x, y, z) return ((p.x or p.X) - x) ^ 2 + ((p.y or p.Y) - y) ^ 2 + ((p.z or p.Z) - z) ^ 2 < (reach or ROOM) ^ 2 end; if near(mine.X, mine.Y, mine.Z) then return false end
    for _, o in pairs(others) do if o ~= c and ok(o.actor) then local l = o.actor:K2_GetActorLocation(); if near(l.X, l.Y, l.Z) then return false end end end; return true
end
local function spawn(c, p)
    local name = CARS[c.car] and c.car or "CitroenXsaraWRC/CitroenXsaraWRC"; if name ~= c.car then log("no such car here: " .. c.car) end -- a car mod only they have
    local dir, n = name:match("^(.-)/(.+)$"); local path = "/Game/Data/Vehicles/" .. dir .. "/BC_" .. n .. ".BC_" .. n .. "_C"; local class = StaticFindObject(path); if not ok(class) then LoadAsset(path); class = StaticFindObject(path) end; if not ok(class) then c.failed = true; log("can't load " .. path); return end
    local t = spot(p, c.state.flags % 2 == 1 and 30 or 3); local a = G:BeginDeferredActorSpawnFromClass(U.GetWorld(), class, t, 1, nil, 0); if not ok(a) then c.failed = true; return end
    a.bInitializePhysics = true; a.AutoPossessAI = 0; a.AutoPossessPlayer = 0; G:FinishSpawningActor(a, t, 0); a:SetActorEnableCollision(false); ticks(a, UNSEEN, false) -- the physics has its own collisions
    c.actor = a; c.age = 0; c.fine = true; c.off = 0; c.steer = 0; c.wrong = 0; log("car of " .. c.name .. ": " .. n)
end
local function settle(c) -- a few pictures later: everything that can be seen goes on one hinge, so that it can be turned on its wheels
    local a = c.actor; local pivot = a.Cameras; local leave = { Cameras = true, Mass = true, BoxOverlapComponent = true, FuelTank = true, RidePickupPointF = true, RidePickupPointR = true, SuspensionsMesh = true, ShadowPlane = true }; local root = a:K2_GetRootComponent():GetFName():ToString()
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SceneComponent"))) do
        local o = e.get and e:get() or e; local n = o:GetFName():ToString(); local up = o.AttachParent; if ok(up) and up:GetFName():ToString() == root and not leave[n] and not n:find("Niagara") then o:K2_AttachToComponent(pivot, NONE, 0, 0, 0, false) end
    end
    c.panels = {}; for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"))) do
        local o = e.get and e:get() or e; local n = o:GetFName():ToString(); if n:find("_Component$") or n == "DeformableCollider" then c.panels[#c.panels + 1] = o; o:SetComponentTickInterval(0.05) elseif n:lower():find("driver$") then o:SetComponentTickEnabled(false) end -- damage shows just as well 20 times a second
    end
    ticks(a, CREW, false)
    c.wheels = {}; for i, w in ipairs(WHEELS) do local rim = a["RimMesh_" .. w]; if ok(rim) then
            rim:K2_AttachToComponent(pivot, NONE, 1, 1, 1, false); for _, k in ipairs({ "TyreMesh_", "RimBlur_", "TyreBlur_", "Disc_" }) do pcall(function() if ok(a[k .. w]) then a[k .. w]:K2_AttachToComponent(rim, NONE, 1, 1, 1, false) end end) end
            c.wheels[#c.wheels + 1] = { rim, i - 1, i % 2 == 0, i < 3 } end end
    c.arms = { a.SuspensionsMesh }; for _, w in ipairs(WHEELS) do if ok(a["Caliper_" .. w]) then c.arms[#c.arms + 1] = a["Caliper_" .. w] end end; c.pivot = pivot
end
-- the engine: the game lets it idle, so its sound is stopped and the same engine is played with the revs and the pedal of the player who drives it
local function silence(c) -- another car here may have the same engine: it is the one that turns as fast as ours
    local a = c.actor; local mine = pc.Pawn:GetRPMS(); local rpm = a:GetRPMS(); if rpm < 100 or math.abs(mine - rpm) < 3 then return end; local all = true
    for _, k in ipairs({ "EngineEvent", "ExhaustEvent" }) do local e = a.CarAudio[k]; if ok(e) then local done = false
            for _, x in ipairs(Snd:FindEventInstances(a, e)) do x = x.get and x:get() or x; local u, f = {}, {}; Snd:EventInstanceGetParameterValue(x, RPM, u, f); if math.abs((u.UserValue or 0) - rpm) < 3 then Snd:EventInstanceStop(x, false); done = true end end; all = all and done end end
    c.muted = all
end
local LOUD = 0.6 -- three more engines at full volume are more than the mix can take
local function sound(c, p, far, dt) -- the news comes in steps; an engine glides
    c.rpm = c.rpm and c.rpm + (p.rpm - c.rpm) * math.min(1, dt * 14) or p.rpm; c.load = c.load and c.load + (p.gas - c.load) * math.min(1, dt * 8) or 0
    if far > 40000 then return end; local a = c.actor
    if not c.sound then c.sound = {}; for _, k in ipairs({ "EngineEvent", "ExhaustEvent" }) do local e = a.CarAudio[k]; if ok(e) then c.sound[#c.sound + 1] = Snd:PlayEventAttached(e, c.pivot, NONE, { X = 0, Y = k == "EngineEvent" and 120 or -190, Z = 50 }, 0, true, true, true); c.sound[#c.sound]:SetVolume(LOUD) end end end
    for _, s in ipairs(c.sound) do if ok(s) then s:SetParameter(RPM, math.max(600, c.rpm)); s:SetParameter(LOAD, c.load) end end
end
local function show(c, p, dt, mine) -- all cars are pushed first and dressed afterwards: each change between the two makes the game wait for its physics
    c.p = nil;     if not c.actor then if c.failed or not room(c, p, mine) then return end; spawn(c, p); if not c.actor then return end end; local a = c.actor; if not ok(a) then remove(c); return end
    c.age = c.age + 2; if c.age < 8 then return end; if c.age == 60 then try("hinge", function() settle(c) end) end
    local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation(); local ex, ey, ez = p.x - l.X, p.y - l.Y, p.z - l.Z; local dx, dy, dz = l.X - mine.X, l.Y - mine.Y, l.Z - mine.Z; local far = math.sqrt(dx * dx + dy * dy + dz * dz); c.pos = l; c.far = far
    local loose = c.state.flags % 2 == 1; local off = turn(p.yaw - r.Yaw)
    -- lost: far away from where it should be, on its roof, or spun round by a knock
    local tilt = loose and math.max(math.abs(r.Pitch), math.abs(r.Roll)) - 30 or math.max(math.abs(turn(p.pitch - r.Pitch)), math.abs(turn(p.roll - r.Roll))); local bad = ex * ex + ey * ey > LOST ^ 2 or math.abs(ez) > (loose and 400 or 150) or tilt > 25 or math.abs(off) > 50
    c.wrong = bad and not c.free and c.wrong + dt or 0; if c.wrong > 0.25 and room(c, p, mine) then c.wrong = 0; c.said = nil; if loose then p.pitch = 0; p.roll = 0 end; c.off = 0; c.hung = nil; if c.pivot then c.pivot:K2_SetRelativeRotation({ Pitch = 0, Yaw = 0, Roll = 0 }, false, {}, true) end; a:SetPhysicsTransform(spot(p, loose and 30 or 3), true); a:SetVelocityCMS({ X = p.vx, Y = p.vy, Z = 0 }); return end
    local px, py = ex * PULL, ey * PULL; local push = math.sqrt(px * px + py * py); if push > PUSH then px = px * PUSH / push; py = py * PUSH / push end
    c.p = p; c.turned = off; local v = a:GetVelocityCMS()
    -- a knock from another car: a pushed car would shove like a train, so for a moment the game alone decides where both go
    if c.said and (v.X - c.said[1]) ^ 2 + (v.Y - c.said[2]) ^ 2 > KNOCK ^ 2 and not room(c, l, mine, 700) then c.free = 0.5 end
    if c.free then c.said = nil; c.free = c.free - dt; if c.free <= 0 then c.free = nil end; return end
    local vx, vy = p.vx + px, p.vy + py; a:SetVelocityCMS({ X = vx, Y = vy, Z = v.Z }); c.said = { vx, vy }
end
local function dress(c, now, turn_of, frame) -- close by every picture, further away and behind you less often
        local p, a, far, off = c.p, c.actor, c.far, c.turned; if not p or not ok(a) then return end
    local every = far < 1200 and 1 or far < (c.ahead and 4000 or 2000) and 2 or far < 12000 and 6 or 12; if turn_of % every ~= (every > 1 and 1 or 0) then return end; local dt = math.min(0.2, now - (c.dressed or now)); c.dressed = now
    local fine = far < (c.fine and 7000 or 6000); if fine ~= c.fine then c.fine = fine; ticks(a, FINE, fine); for _, o in ipairs(c.panels or {}) do if ok(o) then o:SetComponentTickEnabled(fine) end end end
    if c.pivot then
        local k = math.min(1, dt * 15); c.off = turn(c.off + turn(off - c.off) * k); c.steer = c.steer + (p.steer - c.steer) * k; if math.abs(turn(c.off - (c.hung or 999))) > 0.15 then c.hung = c.off; c.pivot:K2_SetRelativeRotation({ Pitch = 0, Yaw = c.off, Roll = 0 }, false, {}, true) end
        if far < 12000 then for _, w in ipairs(c.wheels) do
            local t = a:GetLocalWheelTransform(w[2]); local q, z = t.Rotation, t.Translation; local x, y, s, o = q.X, q.Y, q.Z, q.W
            if w[4] then local h = math.rad(c.steer) / 2; local sh, ch = math.sin(h), math.cos(h); x, y, s, o = ch * x - sh * y, ch * y + sh * x, ch * s + sh * o, ch * o - sh * s end -- turned by the steering
            if w[3] then x, y, s, o = y, -x, o, -s end -- the wheels on the right are the same ones the other way round
            w[1]:K2_SetRelativeTransform({ Translation = { X = z.X, Y = z.Y, Z = z.Z }, Rotation = { X = x, Y = y, Z = s, W = o }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false, {}, true)
        end end
        local arms = math.abs(c.off) < 4; if arms ~= c.shown then c.shown = arms; for _, o in ipairs(c.arms) do o:SetVisibility(arms, false) end end
    end
    if c.pivot then if not c.muted and frame % 30 < 2 then try("silence", function() silence(c) end) end; try("sound", function() sound(c, p, far, dt) end) end
end

-- ------------------------------------------------------------------ on the screen
local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"
local WHITE, DARK, RED, GREY, GREEN, AMBER = { 1, 1, 1 }, { 0.01, 0.01, 0.015 }, { 0.72, 0.01, 0.01 }, { 0.5, 0.5, 0.5 }, { 0.05, 0.7, 0.1 }, { 1, 0.4, 0.02 }; local COLOUR = { { 1, 0.3, 0.02 }, { 0.05, 0.45, 1 }, { 0.1, 0.75, 0.15 }, { 0.9, 0.75, 0.02 } }
local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end
local function make(class, outer) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer) end
local hud
local function build_hud()
    local w = make("UserWidget", U.GetGameInstance()); w.WidgetTree = make("WidgetTree", w); local tree = w.WidgetTree; local page = make("CanvasPanel", tree); tree.RootWidget = page; local font = StaticFindObject(FONT); local h = { w = w, text = {}, was = {}, slot = {}, box = {} }
    local function place(x, y, wide, high, child, ax, ay) local s = page:AddChildToCanvas(child); s:SetAnchors({ Minimum = { X = ax, Y = ay or 0 }, Maximum = { X = ax, Y = ay or 0 } }); s:SetPosition({ X = x, Y = y }); s:SetSize({ X = wide, Y = high }); return s end
    local function box(name, x, y, wide, high, c, a, ax, ay) local b = make("Border", tree); b:SetBrushColor(rgb(c, a)); h.box[name] = b; h.slot["b" .. name] = place(x, y, wide, high, b, ax, ay) end
    local function text(name, x, y, wide, size, c, just, ax, ay) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just); t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); h.text[name] = t; h.slot[name] = place(x, y, wide, size * 2, t, ax, ay) end
    for i = 1, 3 do box("tag" .. i, 0, -200, 150, 26, DARK, 0.6, 0); text("tag" .. i, 0, -200, 150, 13, WHITE, 1, 0) end
    box("panel", -360, 165, 320, 40, DARK, 0.72, 1); box("bar", -360, 165, 320, 4, RED, 1, 1); text("title", -346, 171, 180, 17, WHITE, 0, 1); text("clock", -186, 171, 134, 17, WHITE, 2, 1)
    for i = 1, 4 do box("dot" .. i, -346, 218 + (i - 1) * 32, 5, 22, COLOUR[i], 1, 1); text("name" .. i, -332, 212 + (i - 1) * 32, 180, 16, WHITE, 0, 1); text("gap" .. i, -166, 212 + (i - 1) * 32, 114, 16, WHITE, 2, 1) end
    text("big", -400, 190, 800, 90, WHITE, 1, 0.5); text("under", -400, 350, 800, 20, WHITE, 1, 0.5); w:AddToViewport(-1); w:SetVisibility(3); h.vis = 3; h.next = 0; return h
end
local function put(name, s, c) local k = s .. (c and table.concat(c, ",") or ""); if hud.was[name] == k then return end; hud.was[name] = k; hud.text[name]:SetText(FText(s)); if c then hud.text[name]:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }) end end
local function seen(o, name, on) local k = "v" .. name; if hud.was[k] ~= on then hud.was[k] = on; o:SetVisibility(on and 3 or 1) end end
local function clock(s) return string.format("%d:%04.1f", s // 60, s % 60) end

-- ------------------------------------------------------------------ the race
local LEAD, GAP, race, my_go, done, mark, hold, begin, wants = 1200, 900, nil, 0, -1, 0, nil, 0, false -- the grid: first car 12 m before the line, 9 m between cars, left and right in turn (Bridge.cs has the same)
RegisterKeyBind(Key.F9, function() wants = true end)
local function to_grid(pawn)
    local s = math.max(500, line - LEAD - app.slot * GAP); local side = app.slot % 2 == 0 and -90 or 90; local x, y, z = point(s); local dx, dy, dz = ahead(s, 200); local n = math.sqrt(dx * dx + dy * dy)
    x = x - dy / n * side; y = y + dx / n * side; local rot = KM:MakeRotFromYZ({ X = dx, Y = dy, Z = dz }, { X = 0, Y = 0, Z = 1 }); local q = KM:Conv_RotatorToQuaternion(rot) -- the game builds its cars sideways: they drive along their Y
    for _, c in pairs(others) do if ok(c.actor) then local l = c.actor:K2_GetActorLocation(); if (l.X - x) ^ 2 + (l.Y - y) ^ 2 < 700 ^ 2 then remove(c) end end end -- nobody may stand there
    pawn:SetPhysicsTransform({ Translation = { X = x, Y = y, Z = z + 15 }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } }, true); at_i = nil; hold = { x, y, app.game + 0.5 }; log("race " .. app.race .. ": grid place " .. app.slot + 1)
end
local function run_race(pawn, now, l, pushing)
    app.game = now
    if race ~= app.race then race = app.race; done = -1; mark = 0; hold = nil; my_go = app.go + app.slot * app.gap; if app.phase == 1 and now < my_go - 1 then to_grid(pawn) end end
    if app.phase == 1 or app.phase == 2 then my_go = app.go + app.slot * app.gap end
    if hold then
        if now >= my_go or app.phase == 0 then hold = nil elseif pushing then local v = pawn:GetVelocityCMS(); pawn:SetVelocityCMS({ X = 0, Y = 0, Z = math.min(0, v.Z) }); if now > hold[3] and (l.X - hold[1]) ^ 2 + (l.Y - hold[2]) ^ 2 > 300 ^ 2 then to_grid(pawn) end end
    end
end
local me = {}
local function sample(pawn, now, paused)
    local l, r, v = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation(), pawn:GetVelocityCMS(); local n = { x = l.X, y = l.Y, z = l.Z, pitch = r.Pitch, yaw = r.Yaw, roll = r.Roll, vx = v.X, vy = v.Y, vz = v.Z, t = now, ax = 0, ay = 0, yr = 0 }
    if paused then n.vx, n.vy, n.vz = 0, 0, 0 end; local o = me.n
    if o and not paused then
        local dt = now - o.t; if dt < 0.002 then return l end
        if dt < 0.2 and math.abs(n.x - o.x) + math.abs(n.y - o.y) < 1000 then local k = math.min(1, dt * 20); local function soft(was, is, most) is = math.max(-most, math.min(most, is)); return was + (is - was) * k end
            n.ax = soft(o.ax, (n.vx - o.vx) / dt, 2500); n.ay = soft(o.ay, (n.vy - o.vy) / dt, 2500); n.yr = soft(o.yr, ((n.yaw - o.yaw + 180) % 360 - 180) / dt, 300) end
    end
    me.n = n; me.s = along(l); return l
end
local function passed(now) -- the finish only counts after the whole road, tenth by tenth
    if done >= 0 or not race or hold or now < my_go or app.phase == 0 then return end; local part = (finish_at - line) / 10; while mark < 10 and me.s >= line + part * mark and me.s < line + part * (mark + 1.5) do mark = mark + 1 end
    if mark >= 10 and me.s >= finish_at then done = (now - my_go) * 1000; log("finished in " .. clock(done / 1000)) end
end

local function panel(now)
    local rows = { { name = app.name, s = me.s, slot = app.slot, fin = app.finish >= 0 and app.finish or done, me = true } }; for _, c in ipairs(app.cars) do rows[#rows + 1] = { name = c.name, s = c.used == 2 and c.state.s or nil, slot = c.slot, fin = c.finish } end
    table.sort(rows, function(a, b) if (a.fin >= 0) ~= (b.fin >= 0) then return a.fin >= 0 end; if a.fin >= 0 and a.fin ~= b.fin then return a.fin < b.fin end; if (a.s or -1) ~= (b.s or -1) and not hold then return (a.s or -1) > (b.s or -1) end; return a.slot < b.slot end)
    if hud.count ~= #rows then hud.count = #rows; hud.slot.bpanel:SetSize({ X = 320, Y = 52 + #rows * 32 }) end
    local wait = my_go - now; local running = app.phase == 1 or app.phase == 2; put("title", app.phase == 3 and "RESULTS" or running and "WHEEL TO WHEEL" or "WARM-UP", WHITE); put("clock", done >= 0 and clock(done / 1000) or running and wait <= 0 and clock(-wait) or "", done >= 0 and GREEN or WHITE)
    for i = 1, 4 do local r = rows[i]; seen(hud.box["dot" .. i], "dot" .. i, r ~= nil); if r then
            local d = r.s and (r.s - me.s) / 100; local g = r.fin >= 0 and clock(r.fin / 1000) or r.me and "you" or not d and "not here" or string.format("%+d m", math.floor(d + 0.5)); put("name" .. i, i .. "  " .. r.name, r.me and AMBER or WHITE); put("gap" .. i, g, r.s and WHITE or GREY)
            if hud.was["c" .. i] ~= r.slot then hud.was["c" .. i] = r.slot; hud.box["dot" .. i]:SetBrushColor(rgb(COLOUR[r.slot + 1] or GREY)) end
        else put("name" .. i, ""); put("gap" .. i, "") end end
    if running and wait > 0 then put("big", wait <= 5 and tostring(math.ceil(wait)) or "", wait <= 3 and RED or WHITE); put("under", wait > 5 and "Start your engine. Go in " .. math.ceil(wait) .. " seconds" or "")
    elseif running and wait > -1.5 then put("big", "GO", GREEN); put("under", "")
    else put("big", ""); put("under", app.phase == 0 and app.note or app.phase == 3 and (app.host and "Press F9 for another race" or "The host can start another race") or "") end
end
local function tags() -- a name over each car
    local scale = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"):GetViewportScale(pc); local n = 0
    for _, c in pairs(others) do if n < 3 then n = n + 1; local at = {}; local on = c.pos and c.actor and c.far < 25000 and pc:ProjectWorldLocationToScreen({ X = c.pos.X, Y = c.pos.Y, Z = c.pos.Z + 190 }, at, false) and at.X ~= nil
            seen(hud.box["tag" .. n], "tb" .. n, on); seen(hud.text["tag" .. n], "tt" .. n, on); if on then put("tag" .. n, c.name .. "  " .. math.floor(c.far / 100) .. " m", COLOUR[c.slot + 1] or WHITE); local x, y = at.X / scale - 75, at.Y / scale - 26; hud.slot["btag" .. n]:SetPosition({ X = x, Y = y }); hud.slot["tag" .. n]:SetPosition({ X = x, Y = y }) end end end
    for i = n + 1, 3 do seen(hud.box["tag" .. i], "tb" .. i, false); seen(hud.text["tag" .. i], "tt" .. i, false) end
end
local function draw(now, pawn)
    local paused = G:IsGamePaused(pc); local vis = paused and 1 or 3; if hud.vis ~= vis then hud.vis = vis; hud.w:SetVisibility(vis) end; if paused then return end
    if now >= hud.next or now < hud.next - 1 then hud.next = now + 0.1; panel(now) end
    tags()
end

-- ------------------------------------------------------------------ every picture
local world, frame, active, slow, car, last, last_tell = "", 0, false, 0, "", 0, 0
local turns, pushed, in_menu = 0, nil, false
local cost, count = 0, 0
local function leave() if active then active = false; log(string.format("off. It took %.2f ms per picture", cost / math.max(1, count) * 1000)); cost = 0; count = 0 end; clear(); if hud then pcall(function() if ok(hud.w) then hud.w:RemoveFromParent() end end); hud = nil end; hold = nil; race = nil; me = {}; at_i = nil end
local WATCH, turn, found = { "BC_RaceEventFreePractice_C", "FSM_PlayerDrivingClient_C", "PlayerStartSequenceManager", "PlayerRacePenaltyComponent" }, 0, {} -- going through the game's objects takes time: one kind each time, in turn
local function look(w, now) -- now and then: are we in a race of ours?
    local name = w:GetFName():ToString(); if name ~= world then world = name; others = {}; hud = nil; road = {}; stage = ""; found = {}; leave(); in_menu = menu.world(name) end
    local want = app and app.on and now - in_at < 3 and not name:find("^MainMenu") and K:IsStandalone(w); if want then turn = turn % #WATCH + 1; found[WATCH[turn]] = live(WATCH[turn]) or false; want = found[WATCH[1]] and found[WATCH[2]] end if not want then if active then leave() end; return end
    local pawn = pc.Pawn; local kind = ok(pawn) and pawn:GetClass():GetFullName():match("/Game/Data/Vehicles/([^%.]+)%.") or nil; if not kind then if active then leave() end; return end
    local dir, n = kind:match("^([^/]+)/BC_(.+)$"); car = dir and dir .. "/" .. n or ""
    if #road < 100 then local g = live("BC_RaceGameState_C"); local id = g and g.TravelTrackId:ToString(); if id and id:find("^[%w_]+$") and id ~= "None" then read_road(id) end; if #road < 100 then return end end
    local m = turn == 3 and found[WATCH[3]]; if m and m:IsInProgress() then m:AbortSequence(); log("the game's own start is skipped") end
    local p = turn == 4 and found[WATCH[4]]; if p and #p.RacePenaltyPolicies > 0 then p.RacePenaltyPolicies:Empty(); p:ServerResetRacePenaltyPlayerData() end
    if not hud then hud = build_hud() end; if not active then active = true; log("on: " .. stage .. " in " .. car) end
end
local function step()
    frame = frame + 1; if not ok(pc) then pc = U.GetPlayerController(); if not ok(pc) then return end end; local now = G:GetRealTimeSeconds(pc); local dt = math.min(0.1, now - last); if dt < 0 then in_at = now; me = {} elseif dt == 0 then return end; last = now
    try("app", function() read_app(now) end); if now >= slow or now < slow - 1 then slow = now + (in_menu and 0.1 or 0.25); if not try("look", function() pc = U.GetPlayerController(); local w = U.GetWorld(); if ok(pc) and ok(w) then look(w, now) end end) then return end end
    if in_menu then try("menu", function() menu.step(frame) end) end
    if not ok(pc) then return end
    if not active or not app then wants = false; if now - last_tell > 0.1 or now < last_tell then last_tell = now; try("tell", function() tell(now, false, begin, 0, -1, "", "", ZERO) end) end; return end
    local pawn = pc.Pawn; if not ok(pawn) then return end; local paused = G:IsGamePaused(pc); local l = sample(pawn, now, paused); if not me.s then return end
    if wants then wants = false; if app.host then begin = begin + 1 end end
    turns = turns + 1; local pushing = turns % 2 == 0 or dt > 0.028 -- every change to a car makes the game wait for its physics: all of them together, every other picture
    try("race", function() run_race(pawn, now, l, pushing); passed(now) end)
    if now - last_tell >= 0.0155 or now < last_tell then last_tell = now; local n = me.n; local steer = 0; pcall(function() local q = pawn:GetLocalWheelTransform(0).Rotation; local x, y = 1 - 2 * (q.Y * q.Y + q.Z * q.Z), 2 * (q.X * q.Y + q.W * q.Z); if x < 0 then x, y = -x, -y end; steer = math.deg(math.atan(y, x)) end) -- where the front wheel's axle really points
        local pedals = pawn:GetControlsStatus(); try("tell", function() tell(now, true, begin, race or 0, done, stage, car, { n.x, n.y, n.z, n.pitch, n.yaw, n.roll, n.vx, n.vy, n.vz, n.ax, n.ay, n.yr, steer, me.s, pawn:GetRPMS(), pedals.gas, pedals.Brake }) end) end
    try("cars", function()
        if pushing then local dt = math.min(0.2, now - (pushed or now)); pushed = now; local here_now = {}; for _, c in ipairs(app.cars) do if c.used == 2 then
                here_now[c.id] = true; local o = others[c.id]; if o and o.car ~= c.car then remove(o); o = nil end; if not o then o = { id = c.id, car = c.car, motion = M.new(), wheels = {} }; others[c.id] = o end
                o.name = c.name; o.slot = c.slot; o.state = c.state; M.push(o.motion, c.state, now); local p = M.at(o.motion, now); if p then show(o, p, dt, l) else here_now[c.id] = nil end end end
        for id, o in pairs(others) do if not here_now[id] then remove(o); others[id] = nil end end end
        if turns % 6 == 0 then local r = pc.PlayerCameraManager:GetCameraRotation(); local x, y = math.cos(math.rad(r.Yaw)), math.sin(math.rad(r.Yaw)); for _, o in pairs(others) do o.ahead = o.pos and (o.pos.X - l.X) * x + (o.pos.Y - l.Y) * y > 0 end end
        for _, o in pairs(others) do dress(o, now, turns, frame) end
    end)
    try("screen", function() if hud and ok(hud.w) then draw(now, pawn) end end)
end
if LoopInGameThreadAfterFrames then LoopInGameThreadAfterFrames(1, function() local t = os.clock(); try("step", step); if active then cost = cost + os.clock() - t; count = count + 1 end end); log("ready, once per picture, through " .. link)
else local busy = false; LoopAsync(8, function() if busy then return false end; busy = true; ExecuteInGameThread(function() try("step", step); busy = false end); return false end); log("ready through " .. link) end

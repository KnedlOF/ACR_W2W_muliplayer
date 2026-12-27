-- ACR W2W, the part inside Assetto Corsa Rally: shows the other players' cars on your stage and runs the start.
-- The network runs in the library in the net folder, inside the game too; both talk through small files in the link folder. No game file is changed.
-- It only does something in Free Practice, offline, while you are in a race of the Wheel to Wheel page: nothing it does can reach the game's own leaderboards or lobbies.
local U = require("UEHelpers"); local M = require("motion"); local N, F = require("notes"), require("finish"); local tape, scars = require("replay"), require("damage")
local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ""
local function log(s) print("[ACR W2W] " .. tostring(s) .. "\n") end
local link = here .. "../link/"
do local door, e = package.loadlib((here .. "../net/W2WDoor.dll"):gsub("/", "\\"), "start"); if not door then log("the net folder is missing or blocked: " .. tostring(e)); return end; door() end

local G, K, KM = StaticFindObject("/Script/Engine.Default__GameplayStatics"), StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"), StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
local function ok(o) return o and o:IsValid() or false end
local pc -- the player's controller: looking it up costs a third of a millisecond, so that is done ten times a second and not for every use
local said = {}
local function try(what, f) local good, e = pcall(f); if not good then e = what .. ": " .. tostring(e); if not said[e] then said[e] = true; log(e) end end; return good end
local function live(class) for _, o in ipairs(FindAllOf(class) or {}) do if ok(o) then local n = o:GetFullName(); if not n:find("Default__") and (n:find("Transient") or n:find("PersistentLevel")) then return o end end end end

-- ------------------------------------------------------------------ the two files
local HEAD, CAR = "<I4BBBBBI4dfdc24c96" .. ("f"):rep(6), "<BBBBc24c64dfI4d" .. ("f"):rep(24) .. "c32B" -- the last six numbers: the time at the end of each sector; then the damage, and whether they stand at the marshal
local inn, out, in_seq, in_at, out_seq, app = nil, nil, 0, -100, 0, nil
local function text(s) return s:match("^[^%z]*") end
local function read_app(now)
    if not inn then local f = io.open(link .. "in.bin", "rb"); if not f then return end; f:setvbuf("no"); inn = f end
    inn:seek("set", 0); local b = inn:read(1280); if not b or #b < 1280 then inn:close(); inn = nil; return end
    local seq = string.unpack("<I4", b); if seq == in_seq or string.unpack("<I4", b, 1277) ~= seq then return end; in_seq = seq; if seq == 0 then app = nil; return end; in_at = now
    local a, at, count = { cars = {}, splits = {} }, nil, nil; local x = a.splits
    _, a.on, a.phase, a.host, a.slot, count, a.race, a.go, a.gap, a.finish, a.name, a.note, x[1], x[2], x[3], x[4], x[5], x[6], at = string.unpack(HEAD, b); a.on = a.on == 1; a.host = a.host == 1; a.name = text(a.name); a.note = text(a.note); a.count = count
    for i = 1, math.min(3, count - 1) do
        local x = {}; local c, s = { splits = x }, {}; c.used, c.id, c.slot, s.flags, c.name, c.car, c.finish, c.ping, s.seq, s.t, s.x, s.y, s.z, s.pitch, s.yaw, s.roll, s.vx, s.vy, s.vz, s.ax, s.ay, s.yr, s.steer, s.s, s.rpm, s.gas, s.brake, s.lamps, x[1], x[2], x[3], x[4], x[5], x[6], c.damage, c.home, at = string.unpack(CAR, b, at); c.home = c.home == 1
        c.name = text(c.name); c.car = text(c.car); c.state = s; if c.used == 2 or c.used == 1 then a.cars[#a.cars + 1] = c end
    end
    app = a
end
local function z(s, n) s = s:sub(1, n - 1); return s .. ("\0"):rep(n - #s) end
local function tell(now, on, begin, race, finish, stage, car, f, damage, home)
    if not out then out = io.open(link .. "out.bin", "r+b"); if not out then return end; out:setvbuf("full", 1024) end; out_seq = out_seq % 4000000000 + 1
    local b = string.pack("<I4dBI4I4dc64c64" .. ("f"):rep(24), out_seq, now, on and 1 or 0, begin, race, finish, z(stage, 64), z(car, 64), table.unpack(f)); b = b .. (damage or ("\0"):rep(32)) .. string.char(home and 1 or 0); b = b .. ("\0"):rep(348 - #b) .. string.pack("<I4", out_seq)
    out:seek("set", 0); out:write(b); out:flush()
end
local menu = require("menu")(link, log, try, live)
local ZERO = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, -1, -1, -1, -1, -1 }

-- ------------------------------------------------------------------ the stage
local road, line, finish_at, stage, spline, marks = {}, 0, 0, "", nil, {} -- a point every 3 m, cm
local function point(s) local i = math.max(1, math.min(#road - 0.01, s / 300 + 1)); local a, b, t = road[i // 1], road[i // 1 + 1], i % 1; return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t end
local function ahead(s, reach) local x1, y1, z1 = point(s - reach); local x2, y2, z2 = point(s + reach); return x2 - x1, y2 - y1, z2 - z1 end
local function read_road(name)
    local a = live("SplinesActor"); if not a then return end; local c = a.CenterSpline
    local function at(o) local l = o:K2_GetActorLocation(); if l.X == 0 and l.Y == 0 then return nil end; return c:GetDistanceAlongSplineAtSplineInputKey(c:FindInputKeyClosestToWorldLocation(l)) end
    local first, last, most = nil, nil, 0; local at_mark = {}; for _, o in ipairs(FindAllOf("RaceSector") or {}) do if ok(o) and o:GetFullName():find("PersistentLevel") then local d = at(o); if not d then return end; at_mark[o.Index + 1] = d; if o.Index == 0 then first = d elseif o.Index > most then most = o.Index; last = d end end end
    if not first or not last or last <= first then return end; road = {}; local t = { string.format("%s %.1f %.1f", name, first, last) }; for i = 2, #at_mark do t[1] = t[1] .. string.format(" %.1f", at_mark[i]) end
    for d = 0, c:GetSplineLength(), 300 do local p = c:GetLocationAtDistanceAlongSpline(d, 1); road[#road + 1] = { p.X, p.Y, p.Z }; t[#t + 1] = string.format("%.1f %.1f %.1f", p.X, p.Y, p.Z) end
    line, finish_at, stage, marks = first, last, name, at_mark; F.stage(at, last, c:GetSplineLength()); local f = io.open(link .. "road.txt", "w"); if f then f:write(table.concat(t, "\n") .. "\nend\n"); f:close() end; log(string.format("stage %s: %d points, %.1f km from start to finish", name, #road, (last - first) / 100000))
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
local FINE = { "CarFX", "VehicleFXMaskZone", "FrontWindshieldComponent", "RearWindShieldComponent", "LeftSideWindShieldComponent", "RightSideWindShieldComponent", "Wipers", "SuspensionsMesh" } -- can't be seen from far away
local CREW = { "Driver", "CoDriver", "Pacenotes", "DriverAnimations", "CoDriverAnimations" } -- once they sit they stay as they are; and all that hangs on them
local PULL, PUSH, LOST, ROOM = 7, 900, 1000, 460 -- per second; cm/s; further off than this it is put there; a car's length
local Snd = StaticFindObject("/Script/FMODStudio.Default__FMODBlueprintStatics"); local NONE = FName("None"); local RPM, LOAD = FName("rpmEngine"), FName("loadEngine")
local others, me = {}, {} -- by player id; you
local function turn(a) return (a + 180) % 360 - 180 end
-- No car is ever destroyed while the stage is there. The game numbers its cars, gives a destroyed car's number to the next one, and still finds the old car under it: that crashed the game. So a car nobody needs waits unseen for the next player with the same car.
local quiet, spare = 0, 0 -- no car is made before this moment; and a number for cars that wait
local function forget(c) c.actor = nil; c.sound = nil; c.pivot = nil; c.pos = nil end
local function ticks(a, list, on) for _, k in ipairs(list) do pcall(function() if ok(a[k]) then a[k]:SetComponentTickEnabled(on) end end) end end
local function spot(p, up) local q = KM:Conv_RotatorToQuaternion({ Pitch = p.pitch, Yaw = p.yaw, Roll = p.roll }); return { Translation = { X = p.x, Y = p.y, Z = p.z + up }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } } end
local function room(c, p, mine, reach) -- two solid cars in one place would be thrown through the air
    local function near(x, y, z) return ((p.x or p.X) - x) ^ 2 + ((p.y or p.Y) - y) ^ 2 + ((p.z or p.Z) - z) ^ 2 < (reach or ROOM) ^ 2 end; if near(mine.X, mine.Y, mine.Z) then return false end
    for _, o in pairs(others) do if o ~= c and ok(o.actor) then local l = o.actor:K2_GetActorLocation(); if near(l.X, l.Y, l.Z) then return false end end end; return true
end
-- The car keeps an empty part where its shape was. With nothing there the game crashed when the car touched something or came to a marshal's tape: it asks that part whose shape it is.
local function empty_shape(a) local m = a.p_mesh_colliders_manager; if not ok(m) then return end; local new = StaticConstructObject(m:GetClass(), a); m:K2_DestroyComponent(a); a.p_mesh_colliders_manager = new end
-- The game's marshal tape looks into every car that comes near, for the very part that is taken out of these cars in `show`: that crashed the game. So tape must never notice them.
local function unseen_by_tape(a) for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.PrimitiveComponent"))) do local o = e.get and e:get() or e; if o:IsValid() then o:SetGenerateOverlapEvents(false) end end end
local function spawn(c, p, mine)
    local name = CARS[c.car] and c.car or "CitroenXsaraWRC/CitroenXsaraWRC"; if name ~= c.car then log("no such car here: " .. c.car) end -- a car mod only they have
    local dir, n = name:match("^(.-)/(.+)$"); local path = "/Game/Data/Vehicles/" .. dir .. "/BC_" .. n .. ".BC_" .. n .. "_C"; local class = StaticFindObject(path); if not ok(class) then LoadAsset(path); class = StaticFindObject(path) end; if not ok(class) then c.failed = 20; log("can't load " .. path); return end
    local free = room(c, p, mine); local t = spot(free and p or { x = p.x + 700, y = p.y + 260 * (c.slot or 1), z = p.z, pitch = 0, roll = 0, yaw = p.yaw }, free and (c.state.flags % 2 == 1 and 30 or 3) or 800); local a = G:BeginDeferredActorSpawnFromClass(U.GetWorld(), class, t, 1, nil, 0); if not ok(a) then c.failed = 5; return end
    -- not solid for the game's car physics: that threw cars into the air at the lightest touch. Contact is done in `touch`
    try("shape", function() a.p_box_colliders_manager.BoxCollidersParameters:Empty() end) -- the other half goes in `show`: the game needs it while the car is made
    a.bInitializePhysics = true; a.AutoPossessAI = 0; a.AutoPossessPlayer = 0; G:FinishSpawningActor(a, t, 0); a:SetActorEnableCollision(false); a:SetActorHiddenInGame(true); ticks(a, UNSEEN, false) -- the physics has its own collisions
    unseen_by_tape(a)
    c.actor = a; c.age = 0; c.fine = true; c.off = 0; c.steer = 0; c.wrong = 0; log("car of " .. c.name .. ": " .. n)
end
-- lamps: the glass of a car's lights has a switch for each kind
local LAMPS = { "Lights_FL_Component", "Lights_FR_Component", "Lights_RL_Component", "Lights_RR_Component", "Boot_Component" }
local LOW, HIGH, BRAKE, BACK = FName("CarLights_LowBeamIntensity"), FName("CarLights_HighBeamIntensity"), FName("CarLights_BrakeIntensity"), FName("CarLights_ReverseIntensity")
local function lamps_of(a, part)
    local t, o = {}, a[part]; if not ok(o) then return t end
    for i = 0, o:GetNumMaterials() - 1 do local m = o:GetMaterial(i); if ok(m) and m:GetFName():ToString():find("Light") and m:GetClass():GetFName():ToString() == "MaterialInstanceDynamic" then t[#t + 1] = m end end; return t
end
local own = { value = 0 }
local function my_lamps(pawn, now) -- what the others should see on my car
    if now < (own.next or 0) and now > (own.next or 0) - 1 then return own.value end; own.next = now + 0.2; local id = pawn:GetFullName()
    if own.id ~= id or not ok(own.glass) then own.id = id; own.glass = lamps_of(pawn, "Lights_FL_Component")[1]; if not own.glass then return 0 end end
    own.value = (own.glass:K2_GetScalarParameterValue(LOW) > 0.01 and 1 or 0) + (own.glass:K2_GetScalarParameterValue(HIGH) > 0.01 and 2 or 0) + (pawn:GetGear():ToString() == "R" and 4 or 0); return own.value
end
local function glow(c, p, now)
    local a = c.actor; local on = math.floor(p.lamps + 0.5); local stop, back = p.brake > 0.04, on & 4 > 0
    if stop ~= c.stop then c.stop = stop; for _, m in ipairs(c.lamps) do m:SetScalarParameterValue(BRAKE, stop and 1 or 0) end end
    if back ~= c.back then c.back = back; for _, m in ipairs(c.lamps) do m:SetScalarParameterValue(BACK, back and 1 or 0) end end
    local m = c.lamps[1]; if m and now > (c.lit or 0) then c.lit = now + 0.7; local have = (m:K2_GetScalarParameterValue(LOW) > 0.01 and 1 or 0) + (m:K2_GetScalarParameterValue(HIGH) > 0.01 and 2 or 0)
        if have ~= on & 3 and (c.tries or 0) < 6 then c.tries = (c.tries or 0) + 1; a.CarLights:ServerCycleLights(false, false) elseif have == on & 3 then c.tries = 0 end end -- the switch goes round: off, low, high
    -- lifting off at high revs: flames from the exhaust, two or three in a row
    if (c.pedal or 0) > 0.6 and p.gas < 0.25 and p.rpm > 4200 then c.pops = math.random(1, 3); c.pop = now; c.pedal = 0 elseif p.gas > 0.25 then c.pedal = p.gas end
    if c.pops and now >= c.pop then c.pops = c.pops > 1 and c.pops - 1 or nil; c.pop = now + 0.09 + math.random() * 0.12
        local pipes = a.ExhaustParticles.BackfireParticleComponents; for i = 1, #pipes do local b = pipes[i]; if ok(b) then if not c.fire then local fire = StaticFindObject("/Game/Effects/Vehicles/Exhaust/NS_ExhaustBackfire.NS_ExhaustBackfire"); if ok(fire) then b:SetAsset(fire, true) end end; b:Activate(true) end end; c.fire = true end
end
local function settle(c) -- a few pictures later: everything that can be seen goes on one hinge, so that it can be turned on its wheels
    local a = c.actor; local pivot = a.Cameras; local leave = { Cameras = true, Mass = true, BoxOverlapComponent = true, FuelTank = true, RidePickupPointF = true, RidePickupPointR = true }; local root = a:K2_GetRootComponent():GetFName():ToString()
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SceneComponent"))) do
        local o = e.get and e:get() or e; local n = o:GetFName():ToString(); local up = o.AttachParent; if ok(up) and up:GetFName():ToString() == root and not leave[n] and not n:find("Niagara") then o:K2_AttachToComponent(pivot, NONE, 0, 0, 0, false) end
    end
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"))) do
        local o = e.get and e:get() or e; local n = o:GetFName():ToString(); if n:find("_Component$") or n == "DeformableCollider" or n == "InternalMesh" then o:SetComponentTickEnabled(false) elseif n:lower():find("driver$") then o:SetComponentTickEnabled(false) end
    end
    -- No damage on this side: a knock here broke doors and bonnets off a car that is whole for its driver, and what hung loose was dragged along.
    local d = a.CarDamage; d.DamageCollisionsMultiplier = 0; d.DamageWearMultiplier = 0; d.DamageMechanicalFailuresMultiplier = 0; a.CarDeformer.ImpulseScale = 0; ticks(a, { "CarDestruction", "CarDeformer" }, false); a.CarDestruction:ResetConstrainedComponents()
    -- the car may touch loose things, the same as your own: cones, signs and poles
    unseen_by_tape(a); a:SetActorEnableCollision(true)
    ticks(a, CREW, false); for _, k in ipairs({ "EyebrowsDriver", "EyebrowsCoDriver" }) do pcall(function() if ok(a[k]) then a[k]:SetVisibility(false, false); a[k]:SetComponentTickEnabled(false) end end) end -- hair by hair, half a millisecond, under a helmet
    c.wheels = {}; for i, w in ipairs(WHEELS) do local rim = a["RimMesh_" .. w]; if ok(rim) then
            rim:K2_AttachToComponent(pivot, NONE, 1, 1, 1, false); for _, k in ipairs({ "TyreMesh_", "RimBlur_", "TyreBlur_", "Disc_" }) do pcall(function() if ok(a[k .. w]) then a[k .. w]:K2_AttachToComponent(rim, NONE, 1, 1, 1, false) end end) end
            c.wheels[#c.wheels + 1] = { rim, i - 1, i % 2 == 0, i < 3 } end end
    -- the game moves these with its hidden body, not with the one you see: a caliper ended up floating beside a door
    for _, w in ipairs(WHEELS) do local o = a["Caliper_" .. w]; if ok(o) then o:SetVisibility(false, true) end end; c.arms = a.SuspensionsMesh; c.shown = true
    c.pivot = pivot; c.lamps = {}; a.CarLights.bAutomaticLightsEnabled = false; for _, k in ipairs(LAMPS) do for _, m in ipairs(lamps_of(a, k)) do c.lamps[#c.lamps + 1] = m end end
    pivot:SetAbsolute(true, true, false); a:SetActorHiddenInGame(false)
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
-- Two cars, each three circles along its length. How deep they are in each other, and which way the other one is from you.
local function touch(x, y, z, yaw)
    local n = me.n; if math.abs(z - n.z) > 170 then return end; local a, b = math.rad(yaw + 90), math.rad(n.yaw + 90); local ac, as, bc, bs = math.cos(a), math.sin(a), math.cos(b), math.sin(b); local deep, nx, ny = 0, nil, nil
    for i = -1, 1 do for j = -1, 1 do local dx, dy = x + ac * 122 * i - n.x - bc * 122 * j, y + as * 122 * i - n.y - bs * 122 * j; local d = math.sqrt(dx * dx + dy * dy); if 196 - d > deep and d > 1 then deep = 196 - d; nx = dx / d; ny = dy / d end end end
    if nx then return deep, nx, ny end
end
-- A body nobody steers comes to lie in a bank or on its side, and the game's physics counts thousands of touches there, until everything stands still. So a car that waits is up in the air, where it touches nothing, and is lifted again before it is down.
local nests = 0
local function lift(c, now)
    if not ok(c.actor) or now - (c.high or -99) < 10 and now >= (c.high or 0) then return end; if not c.nest then nests = nests + 1; c.nest = nests end; if not c.high then local l = c.actor:K2_GetActorLocation(); c.over = { x = l.X, y = l.Y, z = l.Z + 200000 + c.nest * 2000, pitch = 0, roll = 0, yaw = 0 } end
    c.high = now; c.actor:SetPhysicsTransform(spot(c.over, 0), true); c.actor:SetVelocityCMS({ X = 0, Y = 0, Z = 0 })
end
local function lift_all(now) for _, c in pairs(others) do if c.gone then c.gone_at = c.gone_at or now; if now - c.gone_at > 2 or now < c.gone_at then lift(c, now) end else c.gone_at = nil end end end
local function blocked(c, p, now, mine, reach) -- is another body there? Then this one waits above
    if room(c, p, mine, reach) then c.stuck = nil; return false end; c.stuck = c.stuck or now; if now - c.stuck > 0.4 or now < c.stuck then lift(c, now) end; return true
end
local function laps(c, l, yaw, mine) -- does this body stand in another one? Each is three circles, as in `touch`
    local function into(o, turned) local gx, gy = o.X - l.X, o.Y - l.Y; if gx * gx + gy * gy > 440 ^ 2 or math.abs(o.Z - l.Z) > 170 then return false end
        local a, b = math.rad(yaw + 90), math.rad(turned + 90); local ac, as, bc, bs = math.cos(a) * 122, math.sin(a) * 122, math.cos(b) * 122, math.sin(b) * 122
        for i = -1, 1 do for j = -1, 1 do if (gx + bc * j - ac * i) ^ 2 + (gy + bs * j - as * i) ^ 2 < 185 ^ 2 then return true end end end; return false end
    if into(mine, me.n.yaw) then return true end; for _, o in pairs(others) do if o ~= c and not o.high and ok(o.actor) and into(o.actor:K2_GetActorLocation(), o.actor:K2_GetActorRotation().Yaw) then return true end end; return false
end
local function away(c, on) -- a player who is gone for a moment: their car waits unseen, instead of being made anew
    if c.gone == on or not ok(c.actor) then return end; c.gone = on; if c.pivot then c.actor:SetActorHiddenInGame(on); c.actor:SetActorEnableCollision(not on) end; for _, s in ipairs(c.sound or {}) do if ok(s) then s:SetVolume(on and 0 or LOUD) end end; if on then c.p = nil; c.pos = nil; c.near = nil end
end
local function left_over(c) -- a car whose player is gone goes to the next one with the same car
    local here, mine = {}, nil; for _, x in ipairs(app.cars) do here[x.id] = true end; for id, o in pairs(others) do if not here[id] and o.car == c.car and ok(o.actor) and o.pivot then mine = id end end
    if mine then local o = others[mine]; others[mine] = nil; o.motion = M.new(); o.damage = nil; o.scarred = nil; o.idle = nil; o.lost = 0; o.wrong = 1; o.wait = 0.2; o.stuck = nil; o.taped = nil; return o end
end
-- The car you see stands exactly where its driver has it (see `dress`). Under it, unseen, rolls the body with the game's physics: for the wheels, the dust and the tracks. It may slip, tip over or get lost without anybody noticing.
local function show(c, p, dt, mine, now) -- every other picture: where they are. It only reads, nothing here makes the game wait
    c.p = nil; if c.failed then c.failed = c.failed - dt; if c.failed > 0 then return end; c.failed = nil end
    if c.actor and not ok(c.actor) then forget(c) end; if not c.actor then if now < quiet and quiet - now < 5 then return end; quiet = now + 1; spawn(c, p, mine); if not c.actor then return end end; local a = c.actor
    c.age = c.age + 2; if c.age < 8 then return end; if not c.soft then c.soft = true; unseen_by_tape(a); try("shape", function() empty_shape(a) end) end; if c.age == 40 then try("hinge", function() settle(c) end) end; away(c, false)
    local dx, dy, dz = p.x - mine.X, p.y - mine.Y, p.z - mine.Z; local far = math.sqrt(dx * dx + dy * dy + dz * dz); c.pos = { X = p.x, Y = p.y, Z = p.z }; c.far = far
    if c.idle then c.sane = false; c.body = nil else local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation(); local loose = c.state.flags % 2 == 1; c.body = loose and { l.Z, r.Pitch, r.Roll } or nil -- does it stand on its wheels, and where it should?
        c.sane = c.age > 60 and (p.x - l.X) ^ 2 + (p.y - l.Y) ^ 2 < 400 ^ 2 and math.abs(p.z - l.Z) < 120 and (loose and math.max(math.abs(r.Pitch), math.abs(r.Roll)) - 10 or math.max(math.abs(turn(p.pitch - r.Pitch)), math.abs(turn(p.roll - r.Roll)))) < 20 end
    c.p = p; c.near = far < 700 and { p.x, p.y, p.z, p.yaw, p.vx, p.vy } or nil
end
-- Every push makes the game wait for its physics, 5 ms and more: done every other picture that was the stutter with others around. So all bodies are pushed in one go, a few times a second, and roll on by themselves in between. A car that stands where it should isn't touched.
local function strayed(c, since, now, mine) -- has it rolled away from where it should be? Looking costs nothing
    local a, p = c.actor, c.p; if not p or not ok(a) then return false end; if c.far > (c.idle and 11000 or 13000) then c.idle = c.idle or now; return now - c.idle > 1.5 or now < c.idle end; if c.idle then c.idle = nil; c.wrong = 1; c.wait = 0.2; return true end; if c.far > 6000 and since < 0.25 then return false end; -- far away its body only has to be somewhere near: it is put there now and then
    if since > 0.5 then return true end; if c.high then return now - c.high > 1.5 or now < c.high end; if c.deep then return true end; if since > 0.12 and laps(c, a:K2_GetActorLocation(), a:K2_GetActorRotation().Yaw, mine) then c.deep = now; return true end
    local l, v = a:K2_GetActorLocation(), a:GetVelocityCMS(); return (p.x - l.X) ^ 2 + (p.y - l.Y) ^ 2 > 80 ^ 2 or (p.vx - v.X) ^ 2 + (p.vy - v.Y) ^ 2 > 200 ^ 2 or math.abs(p.z - l.Z) > 200
end
-- Two bodies in the very same place: the game's physics never finished sorting them out, and the game stood still. So a body never goes where another one is; the car you see does.
local function follow(c, dt, now, mine)
    local a, p = c.actor, c.p; if not p or not ok(a) then return end; local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation(); local ex, ey, ez = p.x - l.X, p.y - l.Y, p.z - l.Z
    local loose = c.state.flags % 2 == 1; local off = turn(p.yaw - r.Yaw); local v2 = p.vx * p.vx + p.vy * p.vy; local moving = v2 > 300 ^ 2
    local tilt = loose and math.max(math.abs(r.Pitch), math.abs(r.Roll)) - 30 or math.max(math.abs(turn(p.pitch - r.Pitch)), math.abs(turn(p.roll - r.Roll))); if c.idle then if now - c.idle > 1.5 or now < c.idle then c.idle = now; if blocked(c, p, now, mine, 300) then return end; c.high = nil; a:SetPhysicsTransform(spot(p, 3), true); a:SetVelocityCMS({ X = 0, Y = 0, Z = 0 }) end; return end; 
    if c.deep then if not laps(c, l, r.Yaw, mine) then c.deep = nil elseif now - c.deep > 0.3 or now < c.deep then c.deep = nil; c.wrong = 0; lift(c, now); return end end; if c.high and now - c.high < 1.5 and now >= c.high then return end
    local bad = ex * ex + ey * ey > LOST ^ 2 or math.abs(ez) > (loose and 400 or 200) or tilt > 25 or moving and math.abs(off) > 65
    c.wrong = bad and c.wrong + dt or 0; c.calm = bad and 0 or (c.calm or 0) + dt; if c.calm > 4 then c.wait = 0.2 end
    if c.wrong > (c.wait or 0.2) then if blocked(c, p, now, mine, 400) then return end; c.high = nil; c.wrong = 0; c.wait = math.min(4, (c.wait or 0.2) * 2); c.lost = (c.lost or 0) + 1 -- again and again: less and less often
        if c.lost <= 5 or c.lost % 50 == 0 then log(string.format("%s: body put back, time %d: %.1f m off, height %.1f m, tilt %.0f, turned %.0f, %.0f m from you", c.name, c.lost, math.sqrt(ex * ex + ey * ey) / 100, ez / 100, tilt, off, c.far / 100)) end
        local q = loose and { x = p.x, y = p.y, z = p.z, pitch = 0, roll = 0, yaw = p.yaw } or p; a:SetPhysicsTransform(spot(q, loose and 30 or 3), true); a:SetVelocityCMS({ X = p.vx, Y = p.vy, Z = 0 }); return end
    if v2 < 30 ^ 2 and ex * ex + ey * ey < 60 ^ 2 then local v = a:GetVelocityCMS(); if v.X * v.X + v.Y * v.Y < 30 ^ 2 then return end end
    if c.high or not room(c, p, mine, 150) then return end
    local pull = math.min(PULL, 0.8 / math.max(dt, 0.01)); local px, py = ex * pull, ey * pull; local push = math.sqrt(px * px + py * py); if push > PUSH then px = px * PUSH / push; py = py * PUSH / push end; a:SetVelocityCMS({ X = p.vx + px, Y = p.vy + py, Z = a:GetVelocityCMS().Z })
end
local function dress(c, now, turn_of, frame) -- close by every picture, further away and behind you less often
    local a, far = c.actor, c.far; if not c.p or not c.pivot or not ok(a) then return end
    turn_of = turn_of + c.id; local near = far < 1200 and 2 or far < (c.ahead and 4000 or 1500) and 3 or far < 12000 and 6 or 12; -- the wheels: they cost more than all the rest, and turn too fast to be followed
    local move = far < (c.ahead and 20000 or 1500) and 1 or far < 20000 and 2 or 4; local wheels = turn_of % near == 1; if turn_of % move ~= 0 and not wheels then return end
    local p = M.at(c.motion, now); if not p then return end; if c.state.flags % 2 == 1 and c.sane and c.body then p.z = c.body[1]; p.pitch = c.body[2]; p.roll = c.body[3] end -- a test driver only knows the road, not how the car sits on it
    c.pivot:K2_SetWorldLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = p.pitch, Yaw = p.yaw, Roll = p.roll }, false, {}, true); if not wheels then return end
    local dt = math.min(0.2, now - (c.dressed or now)); c.dressed = now; local fine = far < (c.fine and 7000 or 6000); if fine ~= c.fine then c.fine = fine; ticks(a, FINE, fine) end
    c.steer = c.steer + (p.steer - c.steer) * math.min(1, dt * 15)
    if far < 12000 then for _, w in ipairs(c.wheels) do
        local t = a:GetLocalWheelTransform(w[2]); local q, z = t.Rotation, t.Translation; local x, y, s, o = q.X, q.Y, q.Z, q.W
        if c.sane then local e = w[6]; if not e then e = { z.X, z.Y, z.Z, 0 }; w[6] = e end; e[4] = math.min(200, e[4] + 1); local k = 1 / e[4]; e[1] = e[1] + (z.X - e[1]) * k; e[2] = e[2] + (z.Y - e[2]) * k; e[3] = e[3] + (z.Z - e[3]) * k -- where this wheel mostly sits: it can't be far from there, whatever the hidden body does
            w[5] = { X = math.max(e[1] - 5, math.min(e[1] + 5, z.X)), Y = math.max(e[2] - 5, math.min(e[2] + 5, z.Y)), Z = math.max(e[3] - 14, math.min(e[3] + 14, z.Z)) }
        elseif w[6] then w[5] = { X = w[6][1], Y = w[6][2], Z = w[6][3] } elseif not w[5] then w[5] = { X = z.X, Y = z.Y, Z = z.Z } end
        if w[4] then local h = math.rad(c.steer) / 2; local sh, ch = math.sin(h), math.cos(h); x, y, s, o = ch * x - sh * y, ch * y + sh * x, ch * s + sh * o, ch * o - sh * s end -- turned by the steering
        if w[3] then x, y, s, o = y, -x, o, -s end -- the wheels on the right are the same ones the other way round
        w[1]:K2_SetRelativeTransform({ Translation = w[5], Rotation = { X = x, Y = y, Z = s, W = o }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false, {}, true)
    end end
    if not c.muted and frame % 30 < 2 then try("silence", function() silence(c) end) end; try("sound", function() sound(c, p, far, dt) end)
    if far < 30000 then try("lamps", function() glow(c, p, now) end) end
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
    local function text(name, x, y, wide, size, c, just, ax, ay) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just); if name == "under" or name == "big" then t:SetShadowOffset({ X = 1.5, Y = 1.5 }); t:SetShadowColorAndOpacity(rgb(DARK, 0.9)) end; t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); h.text[name] = t; h.slot[name] = place(x, y, wide, size * 2, t, ax, ay) end
    for i = 1, 3 do box("tag" .. i, 0, -200, 150, 26, DARK, 0.6, 0); text("tag" .. i, 0, -200, 150, 13, WHITE, 1, 0) end
    box("panel", -440, 165, 400, 40, DARK, 0.72, 1); box("bar", -440, 165, 400, 4, RED, 1, 1); text("title", -426, 171, 180, 17, WHITE, 0, 1); text("clock", -186, 171, 134, 17, WHITE, 2, 1)
    for i = 1, 4 do box("dot" .. i, -426, 218 + (i - 1) * 32, 5, 22, COLOUR[i], 1, 1); text("name" .. i, -412, 212 + (i - 1) * 32, 170, 16, WHITE, 0, 1); text("part" .. i, -246, 214 + (i - 1) * 32, 104, 14, GREY, 2, 1); text("gap" .. i, -136, 212 + (i - 1) * 32, 84, 16, WHITE, 2, 1) end
    text("big", -400, 190, 800, 90, WHITE, 1, 0.5); text("under", -400, 350, 800, 20, WHITE, 1, 0.5); w:AddToViewport(-1); w:SetVisibility(3); h.vis = 3; h.next = 0; return h
end
local function put(name, s, c) local k = s .. (c and table.concat(c, ",") or ""); if hud.was[name] == k then return end; hud.was[name] = k; hud.text[name]:SetText(FText(s)); if c then hud.text[name]:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }) end end
local function seen(o, name, on) local k = "v" .. name; if hud.was[k] ~= on then hud.was[k] = on; o:SetVisibility(on and 3 or 1) end end
local function clock(s) return string.format("%d:%04.1f", s // 60, s % 60) end

-- ------------------------------------------------------------------ the race
local LEAD, GAP, race, my_go, done, mark, hold, begin, wants = 1200, 900, nil, 0, -1, 0, nil, 0, false -- the grid: first car 12 m before the line, 9 m between cars, left and right in turn (Bridge.cs has the same)
RegisterKeyBind(Key.F9, function() wants = true end)
-- The game's own start is skipped, and then its race may never count as running: no clock, no distance, no co-driver. So that is told to it here.
local told, told_by
local splits = {} -- the time at the end of each sector, in seconds since GO
local function part(t, k) if not t[k] or t[k] <= 0 then return nil end; if k == 1 then return t[1] end; return t[k - 1] and t[k - 1] > 0 and t[k] - t[k - 1] or nil end -- the time of one sector alone
local function lap(s) return s >= 60 and string.format("%d:%04.1f", s // 60, s % 60) or string.format("%.1f", s) end
local function chime(name) pcall(function() local e = StaticFindObject("/Game/Events/Ui/Race/" .. name .. "." .. name); if ok(e) then Snd:PlayEvent2D(pc, e, true) end end) end
local flash, flash_until, flash_colour = "", 0, WHITE
local function game_clock(now)
    local d = pc.PlayerRaceSectorsTracker.RaceStateData; if not ok(d) then return end; if d.Phase >= 1 and d.Phase <= 5 then d.Phase = 6; d:OnRep_RacePhase() end
    if d.Phase ~= 6 then return end; local run = race and app.phase ~= 0 and now >= my_go and race or false; if told == run and not run then return end
    local g = told and ok(told_by) and told_by or live("BC_RaceGameState_C"); told_by = g; if run and g and told == run then local t = done >= 0 and done / 1000 or now - my_go; local still = done >= 0 and 0 or 1; local off = d.RaceStartTime - (g:GetServerWorldTimeSeconds() - t); if math.abs(d.RaceTime - t) > 0.05 * still then d.RaceTime = t end; if done >= 0 then d.RaceStartTime = g:GetServerWorldTimeSeconds() - t; return end; if math.abs(off) < 0.15 then return end end; told = run -- the game's clock falls behind a little at every hitch
    d.RaceTime = run and now - my_go or 0; if g then d.RaceStartTime = g:GetServerWorldTimeSeconds() - d.RaceTime end; d.bRaceTimeValid = run and true or false; d:OnRep_RaceTime(); d:OnRep_RaceTimeValid()
end
-- The big clock of the game never goes back: in a second race it went on from the time of the first. So its digits are drawn here, in the same place and letters.
local digits
local function big_clock(now)
    if not digits or not ok(digits.w) then if digits and now < digits.next and digits.next - now < 5 then return end; digits = { next = now + 2 }; local w = live("WB_RaceInfo_C"); if not w or not w:GetFullName():find("Transient") then return end
        local old = w.SessionTimer_Lable; local box = old:GetParent(); if not ok(box) then return end; local t = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), w.WidgetTree); t.Font.FontObject = old.Font.FontObject; t.Font.Size = old.Font.Size; t:SetJustification(1); box:SetContent(t); digits = { w = w, box = box, old = old, text = t, next = 0 } end
    local s = done >= 0 and done / 1000 or race and app.phase ~= 0 and math.max(0, now - my_go) or 0; local ms = math.floor(s * 1000); if ms ~= digits.ms then digits.ms = ms; digits.text:SetText(FText(string.format("%02d:%02d:%03d", ms // 60000, ms // 1000 % 60, ms % 1000))) end
end
local function clock_back() local d = digits; digits = nil; if d and ok(d.w) and ok(d.box) then d.box:SetContent(d.old) end end
local bar, bar_next = nil, 0
local function distance(now) -- the game's bar with the kilometres: it waits for the game's own start, which is skipped here
    if now < bar_next and bar_next - now < 5 then return end; bar_next = now + 0.25
    if not bar or not ok(bar.w) then local w = live("WB_RaceSectorProgress_C"); if not w then bar_next = now + 2; return end; bar = { w = w, km = "", part = {} } end
    local s = race and app.phase ~= 0 and now >= my_go and me.s or 0; local km = string.format("%.1f", math.max(0, math.min(finish_at, s) - line) / 100000); if km ~= bar.km then bar.km = km; bar.w.YourKmText:SetText(FText(km)) end
    local box = bar.w.SectorsBox; for i = 1, math.min(#marks - 1, box:GetChildrenCount()) do local part = math.max(0, math.min(1, (s - marks[i]) / math.max(1, marks[i + 1] - marks[i]))); part = math.floor(part * 200) / 200; if bar.part[i] ~= part then bar.part[i] = part; box:GetChildAt(i - 1).RaceSectorProgressBar:SetPercent(part) end end
end
-- The start is held by the game's own lock of its starts: the wheels stand still, the engine may rev. The numbers are the game's own too.
local locked, counting, counted = false, false, false -- counted: the game shows the numbers and GO itself in this race
local function lock(on)
    if on == locked then return end; locked = on; local c = pc.PlayerRaceControls; if not ok(c) then return end; if not on then c:ServerLockCar(false); return end
    local auto, clutch = true, false; pcall(function() local a = live("RaceParticipantDataComponent").DrivingAids; auto = a.Transmission == 1; clutch = not a.bAutomaticClutch end); c:ServerSetCarEngineStarted(true); c:ServerLockOnSemaphore(auto, clutch)
end
local function count_down(wait) if counting or not ok(live("WB_SemaphoreTimer_C")) then return end; counting = true; counted = true; pc.Timers:ServerStartTimer(FName("Semaphore"), wait) end
local function count_off() if counting then counting = false; pcall(function() pc.Timers:ServerStopTimer(FName("Semaphore")) end) end end
local function to_grid(pawn)
    local s = math.max(500, line - LEAD - app.slot * GAP); local side = app.slot % 2 == 0 and -90 or 90; local x, y, z = point(s); local dx, dy, dz = ahead(s, 200); local n = math.sqrt(dx * dx + dy * dy)
    x = x - dy / n * side; y = y + dx / n * side; local rot = KM:MakeRotFromYZ({ X = dx, Y = dy, Z = dz }, { X = 0, Y = 0, Z = 1 }); local q = KM:Conv_RotatorToQuaternion(rot) -- the game builds its cars sideways: they drive along their Y
    pawn:SetPhysicsTransform({ Translation = { X = x, Y = y, Z = z + 15 }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } }, true); at_i = nil; me.safe = nil; locked = nil; lock(false); hold = { x, y, app.game + 0.7 }; N.back(app.game); log("race " .. app.race .. ": grid place " .. app.slot + 1)
end
local function gentle(pawn, dt) -- your half of a contact: a firm push away, never a blow
    if hold then return end; local px, py = 0, 0
    for _, c in pairs(others) do local o = c.near; if o then local deep, nx, ny = touch(o[1], o[2], o[3], o[4]); if deep then local more = math.min(300, deep * 6) - ((o[5] - me.n.vx) * nx + (o[6] - me.n.vy) * ny); if more > 0 then more = math.min(3500 * dt, more * 0.5); px = px - nx * more; py = py - ny * more end end end end
    if px ~= 0 or py ~= 0 then local v = pawn:GetVelocityCMS(); pawn:SetVelocityCMS({ X = v.X + px, Y = v.Y + py, Z = v.Z }) end
end
local function run_race(pawn, now, l, pushing)
    app.game = now
    if race ~= app.race then race = app.race; F.reset(); counted = false; done = -1; mark = 0; hold = nil; splits = {}; flash = ""; count_off(); lock(false); my_go = app.go + app.slot * app.gap; told = nil; if app.phase == 1 and now < my_go - 1 then to_grid(pawn) end end
    if app.phase == 1 or app.phase == 2 then my_go = app.go + app.slot * app.gap end
    if hold then
        if now >= my_go or app.phase == 0 then hold = nil; lock(false); if app.phase == 0 then count_off() end
        elseif (l.X - hold[1]) ^ 2 + (l.Y - hold[2]) ^ 2 > 300 ^ 2 and now > hold[3] then to_grid(pawn)
        elseif now > hold[3] then lock(true); if my_go - now <= 5 then count_down(my_go - now) end
        elseif pushing then local v = pawn:GetVelocityCMS(); pawn:SetVelocityCMS({ X = 0, Y = 0, Z = math.min(0, v.Z) }) end -- until the car has come down on its wheels
    elseif now >= my_go then counting = false end
end
local function sample(pawn, now, paused)
    local l, r, v = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation(), pawn:GetVelocityCMS(); local n = { x = l.X, y = l.Y, z = l.Z, pitch = r.Pitch, yaw = r.Yaw, roll = r.Roll, vx = v.X, vy = v.Y, vz = v.Z, t = now, ax = 0, ay = 0, yr = 0 }
    if paused then n.vx, n.vy, n.vz = 0, 0, 0 end; local o = me.n
    if o and not paused then
        local dt = now - o.t; if dt < 0.002 then return l end
        if dt < 0.2 and math.abs(n.x - o.x) + math.abs(n.y - o.y) < 1000 then local k = math.min(1, dt * 20); local function soft(was, is, most) is = math.max(-most, math.min(most, is)); return was + (is - was) * k end
            n.ax = soft(o.ax, (n.vx - o.vx) / dt, 2500); n.ay = soft(o.ay, (n.vy - o.vy) / dt, 2500); n.yr = soft(o.yr, ((n.yaw - o.yaw + 180) % 360 - 180) / dt, 300) end
    end
    me.n = n; me.s = along(l); if #road > 1 then local x, y, z = point(me.s); if (x - l.X) ^ 2 + (y - l.Y) ^ 2 < 1200 ^ 2 and math.abs(z - l.Z) < 500 then me.safe = me.s end end; return l
end
local function passed(now) -- the finish only counts after the whole road, tenth by tenth
    if done >= 0 or not race or hold or now < my_go or app.phase == 0 then return end; local tenth = (finish_at - line) / 10; while mark < 10 and me.s >= line + tenth * mark and me.s < line + tenth * (mark + 1.5) do mark = mark + 1 end
    for k = 1, math.min(6, #marks - 1) do if not splits[k] and me.s >= marks[k + 1] and me.s < marks[k + 1] + 6000 then
            local fast = math.sqrt(me.n.vx ^ 2 + me.n.vy ^ 2); splits[k] = now - my_go - (fast > 300 and (me.s - marks[k + 1]) / fast or 0); local best; for _, c in ipairs(app.cars) do local t = c.splits[k]; if t > 0 and (not best or t < best[1]) then best = { t, c.name } end end; local own_part = part(splits, k)
            flash = "Sector " .. k .. "   " .. (own_part and lap(own_part) or lap(splits[k])) .. (best and string.format("   %+.1f s to %s", splits[k] - best[1], best[2]) or ""); flash_colour = best and best[1] < splits[k] and AMBER or GREEN; flash_until = now + 5; if k < #marks - 1 then chime("FME_UiNotificationSector") end end end
    if mark >= 10 and me.s >= finish_at then local fast = math.sqrt(me.n.vx ^ 2 + me.n.vy ^ 2); done = (now - my_go - (fast > 300 and (me.s - finish_at) / fast or 0)) * 1000; chime("FME_UiNotificationFinalGate"); log("finished in " .. clock(done / 1000)) end
end

-- Back on the road: the game's own key for it, held down. The game only listens to it in a race it has started itself, so it is read here; on a wheel or pad it is the button you set there.
local keys, keys_at, held, back_at = {}, -100, nil, 0
local function respawn(pawn, now)
    if now - keys_at > 3 or now < keys_at then keys_at = now; keys = {}; local s = live("AcrEnhancedInputSubsystem"); if s then local k = s:QueryKeysMappedToAction(pc.BC_RespawnRaceComponent.RespawnInputAction); for i = 1, #k do local x = k[i]; x = x.get and x:get() or x; keys[#keys + 1] = FName(x.KeyName:ToString()) end end end
    local down = false; for _, k in ipairs(keys) do down = down or pc:IsInputKeyDown({ KeyName = k }) end
    if not down or hold or now < back_at then held = nil; return end; held = held or now; if now - held < 1.2 then return end; held = nil; back_at = now + 2; N.back(now)
    local s = math.max(300, math.min((#road - 2) * 300, me.safe or me.s)); local x, y, z, dx, dy, dz
    for i = 0, 6 do local at = math.max(300, s - i * 600); x, y, z = point(at); dx, dy, dz = ahead(at, 200); local free = true; for _, o in pairs(others) do if o.pos and (o.pos.X - x) ^ 2 + (o.pos.Y - y) ^ 2 < 600 ^ 2 then free = false end end; if free then break end end
    local q = KM:Conv_RotatorToQuaternion(KM:MakeRotFromYZ({ X = dx, Y = dy, Z = dz }, { X = 0, Y = 0, Z = 1 })); at_i = nil
    pc.BC_RespawnRaceComponent:RespawnToTransform({ Translation = { X = x, Y = y, Z = z + 15 }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } }, true, false); log(string.format("back on the road at %.2f km", (s - line) / 100000))
end

local function standing() -- all players, best first
    local rows = { { name = app.name, s = me.s, slot = app.slot, fin = app.finish >= 0 and app.finish or done, me = true, splits = splits, car = me.car } }; for _, c in ipairs(app.cars) do rows[#rows + 1] = { name = c.name, s = c.used == 2 and c.state.s or nil, slot = c.slot, fin = c.finish, splits = c.splits, car = c.car } end
    table.sort(rows, function(a, b) if (a.fin >= 0) ~= (b.fin >= 0) then return a.fin >= 0 end; if a.fin >= 0 and a.fin ~= b.fin then return a.fin < b.fin end; if (a.s or -1) ~= (b.s or -1) and not hold then return (a.s or -1) > (b.s or -1) end; return a.slot < b.slot end); return rows
end
local function panel(now)
    local rows = standing()
    if hud.count ~= #rows then hud.count = #rows; hud.slot.bpanel:SetSize({ X = 400, Y = 52 + #rows * 32 }) end
    local wait = my_go - now; local running = app.phase == 1 or app.phase == 2; put("title", app.phase == 3 and "RESULTS" or running and "PLAYERS" or "WARM-UP", WHITE); put("clock", done >= 0 and clock(done / 1000) or running and wait <= 0 and clock(-wait) or "", done >= 0 and GREEN or WHITE)
    for i = 1, 4 do local r = rows[i]; seen(hud.box["dot" .. i], "dot" .. i, r ~= nil); if r then
            local d = r.s and (r.s - me.s) / 100; local g = r.fin >= 0 and clock(r.fin / 1000) or r.me and "you" or not d and "not here" or string.format("%+d m", math.floor(d + 0.5)); put("name" .. i, i .. "  " .. r.name, r.me and AMBER or WHITE); local last, k; for j = 1, 6 do local t = part(r.splits, j); if t then last = t; k = j end end; put("part" .. i, app.phase ~= 0 and last and "S" .. k .. "  " .. lap(last) or ""); put("gap" .. i, g, r.s and WHITE or GREY)
            if hud.was["c" .. i] ~= r.slot then hud.was["c" .. i] = r.slot; hud.box["dot" .. i]:SetBrushColor(rgb(COLOUR[r.slot + 1] or GREY)) end
        else put("name" .. i, ""); put("part" .. i, ""); put("gap" .. i, "") end end
    
    if running and wait > 0 then put("big", wait <= 5 and not counted and tostring(math.ceil(wait)) or "", wait <= 3 and RED or WHITE); put("under", wait > 5 and "Get ready. Start in " .. math.ceil(wait) or "", WHITE)
    elseif running and wait > -1.5 then put("big", counted and "" or "GO", GREEN); put("under", "")
    elseif held then put("big", ""); put("under", "Hold to get back on the road", WHITE)
    elseif now < flash_until and flash ~= "" then put("big", ""); put("under", flash, flash_colour)
    elseif done >= 0 and me.to_go then put("big", ""); put("under", "Drive on to the marshal and stop there   " .. me.to_go .. " m", WHITE)
    else put("big", ""); put("under", app.phase == 0 and app.note or app.phase == 3 and (app.host and "Press F9 for another race" or "The host can start another race") or "", WHITE) end
end
local function tags() -- a name over each car
    local scale = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"):GetViewportScale(pc); local n = 0
    for _, c in pairs(others) do if n < 3 then n = n + 1; local at = {}; local on = c.pos and c.actor and c.far < 25000 and pc:ProjectWorldLocationToScreen({ X = c.pos.X, Y = c.pos.Y, Z = c.pos.Z + 190 }, at, false) and at.X ~= nil
            seen(hud.box["tag" .. n], "tb" .. n, on); seen(hud.text["tag" .. n], "tt" .. n, on); if on then put("tag" .. n, c.name .. "  " .. math.floor(c.far / 100) .. " m", COLOUR[c.slot + 1] or WHITE); local x, y = at.X / scale - 75, at.Y / scale - 26; hud.slot["btag" .. n]:SetPosition({ X = x, Y = y }); hud.slot["tag" .. n]:SetPosition({ X = x, Y = y }) end end end
    for i = n + 1, 3 do seen(hud.box["tag" .. i], "tb" .. i, false); seen(hud.text["tag" .. i], "tt" .. i, false) end
end
local function draw(now, pawn)
    local paused = G:IsGamePaused(pc); local sheet = not paused and (app.phase == 3 or F.home); local vis = (paused or sheet) and 1 or 3; if hud.vis ~= vis then hud.vis = vis; hud.w:SetVisibility(vis) end; if not sheet then F.hide() end; if paused then return end
    if sheet then if now >= hud.next or now < hud.next - 1 then hud.next = now + 0.2; F.show(pc, standing(), math.min(6, #marks - 1), stage, app.phase == 3 and (app.host and "Press F9 for another race" or "The host can start another race") or "Waiting for the others") end; return end
    if now >= hud.next or now < hud.next - 1 then hud.next = now + 0.1; panel(now) end
    tags()
end

-- ------------------------------------------------------------------ every picture
local HANDS = { dress = dress, away = away, hurt = scars.show }
local world, frame, active, slow, car, last, last_tell = "", 0, false, 0, "", 0, 0
local turns, pushed, bodies, in_menu = 0, nil, nil, false
local cost, count = 0, 0
local parked, pose -- pose: what the others were last told about my car. parked: since when the cars wait unseen: a restart takes the race away for a moment, and making all cars anew just then crashed the game
local function leave(keep) pcall(N.stop); pcall(F.close); if not keep then F.reset() end; pcall(count_off); pcall(clock_back); pcall(function() if locked then lock(false) end end); locked = false; if active then active = false; log(string.format("off. It took %.2f ms per picture", cost / math.max(1, count) * 1000)); cost = 0; count = 0 end; if keep then parked = parked or last; for _, o in pairs(others) do pcall(away, o, true) end else parked = nil; for _, o in pairs(others) do pcall(away, o, true) end end; if hud then pcall(function() if ok(hud.w) then hud.w:RemoveFromParent() end end); hud = nil end; if keep then return end; hold = nil; race = nil; me = {}; at_i = nil; told = nil end
local WATCH, turn, found = { "BC_RaceEventFreePractice_C", "FSM_PlayerDrivingClient_C", "PlayerStartSequenceManager", "PlayerRacePenaltyComponent" }, 0, {}; local missed = {} -- going through the game's objects takes time: one kind each time, in turn
local function look(w, now) -- now and then: are we in a race of ours?
    local name = w:GetFName():ToString(); if name ~= world then world = name; others = {}; parked = nil; hud = nil; tape.clear(); road = {}; stage = ""; found = {}; leave(); in_menu = menu.world(name) end
    local want = app and app.on and now - in_at < 3 and not name:find("^MainMenu") and K:IsStandalone(w); if want then turn = turn % #WATCH + 1; local k = WATCH[turn]; local o = live(k); if o or missed[k] then found[k] = o or false end; missed[k] = not o; want = found[WATCH[1]] and found[WATCH[2]] end; -- missing once can be chance, twice is true
    if not want then if active then leave(app and app.on) elseif parked and not tape.playing(now) and (not (app and app.on) or now - parked > 40 and not G:IsGamePaused(pc) or now < parked) then leave() end; return end
    local pawn = pc.Pawn; local kind = ok(pawn) and pawn:GetClass():GetFullName():match("/Game/Data/Vehicles/([^%.]+)%.") or nil; if not kind then if active then leave(true) end; return end
    local dir, n = kind:match("^([^/]+)/BC_(.+)$"); car = dir and dir .. "/" .. n or ""
    if #road < 100 then local g = live("BC_RaceGameState_C"); local id = g and g.TravelTrackId:ToString(); if id and id:find("^[%w_]+$") and id ~= "None" then read_road(id) end; if #road < 100 then return end end
    local m = turn == 3 and found[WATCH[3]]; if ok(m) and m:IsInProgress() then m:AbortSequence(); log("the game's own start is skipped") end
    local p = turn == 4 and found[WATCH[4]]; if ok(p) and #p.RacePenaltyPolicies > 0 then p.RacePenaltyPolicies:Empty(); p:ServerResetRacePenaltyPlayerData() end
    if not hud then hud = build_hud() end; if not active then active = true; parked = nil; quiet = math.max(quiet, now + 1); for _, o in ipairs(FindAllOf("RaceEventRaceSettingsFreePracticeComponent") or {}) do if ok(o) and not o:GetFullName():find("Default__") then o:SetShouldSaveToLocalLeaderboard(false); o:SetTimeUploadAllowed(false) end end; log("on: " .. stage .. " in " .. car) end
end
local function step()
    frame = frame + 1; if not ok(pc) then pc = U.GetPlayerController(); if not ok(pc) then return end end; local now = G:GetRealTimeSeconds(pc); local dt = math.min(0.1, now - last); if dt < 0 then in_at = now; me = {} elseif dt == 0 then return end; last = now
    try("app", function() read_app(now) end); if now >= slow or now < slow - 1 then slow = now + (in_menu and 0.1 or 0.25); if not try("look", function() pc = U.GetPlayerController(); local w = U.GetWorld(); if ok(pc) and ok(w) then look(w, now) end end) then return end end
    if in_menu then try("menu", function() menu.step(frame) end) end
    if not ok(pc) then return end
    if frame % 10 == 0 and not parked and not tape.playing(now) and not G:IsGamePaused(pc) then try("waiting cars", function() lift_all(now) end) end
    if not active or not app then wants = false; if now - last_tell > 0.1 or now < last_tell then last_tell = now; try("tell", function()
        if parked and G:IsGamePaused(pc) then parked = now end; if parked and pose and app and now >= parked and now - parked < 40 then tell(now, true, begin, race or 0, done, stage, car, pose[1], pose[2], pose[3]) else tell(now, false, begin, 0, -1, "", "", ZERO) end end) end; if tape.playing(now) then if parked then parked = now end; try("replay", function() tape.step(others, now, dt, pc, HANDS) end) end; return end -- in the pause menu, a replay and a restart, and until the game is back from it: the car stands there for the others, and the race is still ours
    local pawn = pc.Pawn; if not ok(pawn) then return end; local paused = G:IsGamePaused(pc); local l = sample(pawn, now, paused); if not me.s then return end
    if wants then wants = false; if app.host then begin = begin + 1 end end
    try("big clock", function() big_clock(now) end)
    if frame % 5 == 0 then try("game clock", function() game_clock(now) end); try("distance", function() distance(now) end) end; try("notes", function() N.step(pc, now, frame % 5 == 1) end)
    turns = turns + 1; local pushing = turns % 2 == 0
    try("race", function() run_race(pawn, now, l, pushing); passed(now); me.car = car; local _; _, me.to_go = F.step(done, me.s, math.sqrt(me.n.vx ^ 2 + me.n.vy ^ 2), now) end)
    if now - last_tell >= 0.0155 or now < last_tell then last_tell = now; local n = me.n; local steer = 0; pcall(function() local q = pawn:GetLocalWheelTransform(0).Rotation; local x, y = 1 - 2 * (q.Y * q.Y + q.Z * q.Z), 2 * (q.X * q.Y + q.W * q.Z); if x < 0 then x, y = -x, -y end; steer = math.deg(math.atan(y, x)) end) -- where the front wheel's axle really points
        local pedals = pawn:GetControlsStatus(); local lamps = 0; try("my lamps", function() lamps = my_lamps(pawn, now) end); try("tell", function() local f = { n.x, n.y, n.z, n.pitch, n.yaw, n.roll, n.vx, n.vy, n.vz, n.ax, n.ay, n.yr, steer, me.s, pawn:GetRPMS(), pedals.gas, pedals.Brake, lamps, splits[1] or -1, splits[2] or -1, splits[3] or -1, splits[4] or -1, splits[5] or -1, splits[6] or -1 }; tell(now, true, begin, race or 0, done, stage, car, f, scars.read(pawn, now), F.home); for i = 7, 12 do f[i] = 0 end; f[16] = 0; f[17] = 0; pose = { f, scars.read(pawn, now), F.home } end) end
    if frame % 3 == 0 and not paused then try("respawn", function() respawn(pawn, now) end) end
    if pushing then try("contact", function() gentle(pawn, dt) end) end
    try("cars", function()
        if pushing then local dt = math.min(0.2, now - (pushed or now)); pushed = now; local here_now = {}; for _, c in ipairs(app.cars) do if c.used == 2 then
                here_now[c.id] = true; local o = others[c.id]; if o and o.car ~= c.car then spare = spare + 1; others["spare" .. spare] = o; others[c.id] = nil; o = nil end; if not o then o = left_over(c) or { car = c.car, motion = M.new(), wheels = {} }; o.id = c.id; others[c.id] = o end
                o.name = c.name; o.slot = c.slot; o.state = c.state; M.push(o.motion, c.state, now); local p = M.at(o.motion, now); if p then o.heard = now; show(o, p, dt, l, now); if o.pivot and (o.damage ~= c.damage or o.scarred ~= o.actor) then o.damage = c.damage; o.scarred = o.actor; try("damage", function() scars.show(o, c.damage) end) end else here_now[c.id] = nil end end end
        for id, o in pairs(others) do if not here_now[id] then away(o, true) end end end
        local since = now - (bodies or 0); local go = since < 0; if since > 0.12 then for _, o in pairs(others) do go = go or strayed(o, since, now, l) end end; if go then bodies = now; since = math.max(0, math.min(0.6, since)); for _, o in pairs(others) do follow(o, since, now, l) end end
        if turns % 6 == 0 then local r = pc.PlayerCameraManager:GetCameraRotation(); local x, y = math.cos(math.rad(r.Yaw)), math.sin(math.rad(r.Yaw)); for _, o in pairs(others) do o.ahead = o.pos and (o.pos.X - l.X) * x + (o.pos.Y - l.Y) * y > 0 end end
        for _, o in pairs(others) do dress(o, now, turns, frame) end; if not paused then tape.record(others, now) end
    end)
    try("screen", function() if hud and ok(hud.w) then draw(now, pawn) end end)
end
if LoopInGameThreadAfterFrames then LoopInGameThreadAfterFrames(1, function() local t = os.clock(); try("step", step); if active then cost = cost + os.clock() - t; count = count + 1 end end); log("ready, once per picture, through " .. link)
else local busy = false; LoopAsync(8, function() if busy then return false end; busy = true; ExecuteInGameThread(function() try("step", step); busy = false end); return false end); log("ready through " .. link) end

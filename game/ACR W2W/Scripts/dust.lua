-- What the others' wheels throw up: snow, dust, gravel, grass, water, tyre smoke. The game has a table that says which effect belongs to which ground, dry, wet or frozen, and gives every
-- wheel its own. Here it is the same, wheel by wheel: a player's PC says what the game has under each of its wheels, a test driver's wheels look at the ground themselves.
-- How strong it is follows their real wheels, by the same rules the game uses for yours (measured on your own car: speed, wheels that spin, slide or lock).
local D = { FAR = 15000, NEAR = 2500, thin = false } -- cm: as far as there is any; as far as the front wheels have theirs too. thin: without the cloud, to see past them. c.over: the order it is drawn in, see D.order
local function ok(o) return o ~= nil and o:IsValid() end
local lib, class, none = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"), StaticFindObject("/Script/Niagara.NiagaraComponent"), FName("None")
local SPIN, MAIN, SIDE, RADIUS, TYRE, OVER, BRAKE, SIGN, REAR = FName("WheelAngularSpeed"), FName("MainIntensity"), FName("LateralIntensity"), FName("TireRadius"), FName("WSTirePosition"), FName("SpinIntensity"), FName("BrakeIntensity"), FName("SpeedSign"), FName("IsRearWheel")
local WAY = FName("DirectionMultiplier") -- the game's wheels on the right have another one than those on the left, and only with it does the dusty gravel make its big cloud
local CABIN = FName("CockpitSphereCenterWS") -- nothing flies through the car
local ROOM, AHEAD = FName("CockpitSphereRadius"), FName("ComponentToCar")
local SMOKE, SPARKS, SPLASH, WIDTH = FName("Intensity"), FName("Sparks"), FName("SplashIntensity"), FName("TireHalfWidth")
-- The game's effects for wheels, by number: that is how they travel. Tarmac has none while the tyres roll, smoke when they slip.
local KINDS = { "WheelSmoke/NS_WheelSkidSmoke", "WheelWater/NS_WheelWater", "WheelSnow/NS_WheelAsphaltSnow", "WheelGrass/NS_WheelGrass", "WheelGrass/NS_WheelGrass_Wet", "WheelHardFineGravel/NS_WheelHardFineGravelDry", "WheelHardFineGravel/NS_WheelHardFineGravelWet", "WheelSnow/NS_WheelGravelSnow", "WheelSnow/NS_WheelSnow", "WheelDustyGravel/NS_WheelDustyGravelDry", "WheelDustyGravel/NS_WheelDustyGravelWet" } -- the last two: Greece, where the same gravel is dusty. 15 at most
D.MANY = #KINDS; local NUMBER = {}; for i, k in ipairs(KINDS) do NUMBER[k:match("[^/]+$")] = i end; local SNOW = { [3] = true, [8] = true, [9] = true }; local TARMAC, WATER = 1, 2
local COLOURS = { "MinColor", "MaxColor", "SmokeMinColor", "SmokeMaxColor", "DebrisMinColor", "DebrisMaxColor" }
local DEEP, BANK = FName("Particles_IsDeepSnow"), FName("Particles_InSnowbank") -- each wheel for itself: everybody says it of their own car. Yours for all of them made everybody plough through deep snow, in the whole replay even
local GROUND = { "WetnessAttenuation", "FreezeAttenuation", "FreezeIntensity", "WetLevel", "PuddlesDirtPercentage" } -- how the road is where you are
local CLOUD = { CloudTrail = true, SnowCloud = true, SnowCloudTrail = true, DirtSmoke001 = true, WaterCloud = true }
local mine, mine_of, look_at = {}, nil, 0; local types = {} -- types: by number { o = the effect, clouds, paint, road }. The colours are the effect's own; where a stage has others, your own wheels show them
local function clamp(v, a, b) return v < a and a or v > b and b or v end

local function floats(p, n, many) -- a number the game has given an effect
    for i = 1, #p.SortedParameterOffsets do local v = p.SortedParameterOffsets[i]; if v.Name:ToString() == "User." .. n then local from, bytes = v.Offset, p.ParameterData; if from + many * 4 > #bytes then return end; local b = {}; for k = 1, many * 4 do b[k] = string.char(bytes[from + k] & 255) end; return string.unpack("<" .. ("f"):rep(many), table.concat(b)) end end
end
local dusty = false -- this stage has the dusty kind of gravel: the material under the wheels doesn't tell, your own car's effects do
local function like(n) -- an effect this mod doesn't know, as a stage from a mod may bring it: the nearest of the game's own
    local wet = n:find("Wet") or n:find("Mud"); if n:find("Snow") or n:find("Ice") then return 9 elseif n:find("Grass") then return wet and 5 or 4 elseif n:find("Gravel") or n:find("Dirt") or n:find("Sand") or n:find("Dust") or n:find("Mud") then return n:find("Dust") and (wet and 11 or 10) or wet and 7 or 6 elseif n:find("Water") then return 2 elseif n:find("Smoke") or n:find("Skid") then return 1 end; return false
end
local function number(o) local id = o:GetAddress(); local k = types[id]; if k == nil then local n = o:GetFName():ToString(); k = NUMBER[n] or n:find("^NS_Wheel") and like(n) or false; types[id] = k end; if k == 10 or k == 11 then dusty = true end; return k end -- which of the game's effects this is
local function kind_of(i) -- by number: ready to use, or nil when the game hasn't got it here
    local t = types[i]; if t and ok(t.o) then return t end; if t and t.missing and os.clock() < t.missing then return end; local path = "/Game/Effects/Vehicles/" .. KINDS[i] .. "." .. KINDS[i]:match("[^/]+$"); local o = StaticFindObject(path); if not ok(o) then pcall(LoadAsset, path); o = StaticFindObject(path) end; if not ok(o) then types[i] = { missing = os.clock() + 20 }; return end
    t = { o = o, clouds = {}, paint = {}, road = {}, turn = 1 }; for k = 1, #o.EmitterHandles do local h = o.EmitterHandles[k]; local n = h.Name:ToString(); if CLOUD[n] and h.bIsEnabled then t.clouds[#t.clouds + 1] = FName(n) end end; types[i] = t; types[o:GetAddress()] = i; return t
end
local function my_wheels(pawn)
    local id = pawn:GetFullName(); if mine_of == id then return end; mine_of = id; mine = {}; dusty = false; local root = pawn:K2_GetRootComponent():GetFName():ToString()
    for _, e in ipairs(pawn:K2_GetComponentsByClass(class)) do local o = e.get and e:get() or e; local up = o.AttachParent; if ok(up) and up:GetFName():ToString() == root then mine[#mine + 1] = o end end
end
function D.look(pawn, now) -- twice a second, one wheel's effect: the colours of this stage and how wet it is
    if now < look_at and look_at - now < 2 then return end; look_at = now + 0.5; my_wheels(pawn); D.turn = (D.turn or 0) + 1; if not dusty then for _, o in ipairs(mine) do if ok(o) and ok(o.Asset) then number(o.Asset) end end end -- also those that wait for their ground
    for n = 1, #mine do local o = mine[(D.turn + n) % #mine + 1]; if ok(o) and o:IsActive() and ok(o.Asset) then local i = number(o.Asset); local t = i and kind_of(i); if t then
                local p = o.OverrideParameters; if not t.seen then t.seen = true; t.paint = {}; for _, k in ipairs(COLOURS) do local r, g, u, a = floats(p, k, 4); if r then t.paint[#t.paint + 1] = { FName(k), { R = r, G = g, B = u, A = a } } end end end
                t.road = {}; for _, k in ipairs(GROUND) do local v = floats(p, k, 1); if v then t.road[#t.road + 1] = { FName(k), v } end end; t.turn = t.turn + 1; return end end end
end

-- LESS in the replay: your own car's cloud goes too. Its effects are the game's; what is taken away in one stays away until the next stage, where the car has new ones
local cleared, clear_turn = {}, 0
function D.clear(pawn) -- every picture of the replay
    if not D.thin then return end; clear_turn = clear_turn + 1; local all = clear_turn % 30 == 1; if all then mine_of = nil end; my_wheels(pawn) -- now and then all of them again: the game may have made or restarted some
    for i, o in ipairs(mine) do local id = false; if ok(o) and o:IsActive() and ok(o.Asset) then id = o.Asset:GetAddress(); if all or cleared[i] ~= id then local n = number(o.Asset); local t = n and kind_of(n); if t then for _, x in ipairs(t.clouds) do o:SetEmitterEnable(x, false) end end end end; cleared[i] = id end
end

-- What the others need to know of your wheels, ten times a second: which effects each of them has (two at most: smoke and water on a damp road), how strong the smoke and the splashes are,
-- and which are in deep snow (1 2 4 8) or in the bank beside the road (16 32 64 128)
local soft, soft_at, places = 0, 0, {}; local under = ("\0"):rep(8)
local function corner(x, y) return (y > 0 and 0 or 2) + (x > 0 and 1 or 0) end -- front 0 1, rear 2 3
local WANT = { ["User.Particles_IsDeepSnow"] = 1, ["User.Particles_InSnowbank"] = 2, ["User.Intensity"] = 3, ["User.SplashIntensity"] = 4 }
function D.mine(pawn, now) -- the bits for the snow, then 4 bytes: two numbers of effects for each wheel, then 4: how strong each of them is
    if now < soft_at and soft_at - now < 1 then return soft, under end; soft_at = now + 0.1; my_wheels(pawn); local bits, one, two, a, b = 0, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
    for _, o in ipairs(mine) do if ok(o) and o:IsActive() and ok(o.Asset) then local n = number(o.Asset); if n then local id = o.Asset:GetAddress(); local p = o.OverrideParameters; local all = #p.SortedParameterOffsets; local at = places[id]
                if not at or at.all ~= all then at = { all = all }; places[id] = at; for i = 1, all do local v = p.SortedParameterOffsets[i]; local w = WANT[v.Name:ToString()]; if w then at[w] = v.Offset end end end
                local l = o.RelativeLocation; local w = corner(l.X, l.Y); local d = p.ParameterData; for k = 1, 2 do if at[k] and at[k] + 4 <= #d and d[at[k] + 4] & 255 == 63 then bits = bits | 1 << (w + (k - 1) * 4) end end -- 63: the last byte of every number from 0.5 up to 1
                local power = 0; local from = at[n == TARMAC and 3 or 4]; if from and from + 4 <= #d then local v = string.unpack("<f", string.char(d[from + 1] & 255, d[from + 2] & 255, d[from + 3] & 255, d[from + 4] & 255)); if v == v then power = math.floor(math.sqrt(clamp(v, 0, 1)) * 15 + 0.5) end end
                if one[w + 1] == 0 then one[w + 1] = n; a[w + 1] = power elseif two[w + 1] == 0 then two[w + 1] = n; b[w + 1] = power end end end end
    soft = bits; under = string.char(one[1] | two[1] << 4, one[2] | two[2] << 4, one[3] | two[3] << 4, one[4] | two[4] << 4, a[1] | b[1] << 4, a[2] | b[2] << 4, a[3] | b[3] << 4, a[4] | b[4] << 4); return bits, under
end

-- The ground under a wheel of a test driver, by the game's own table (DA_WheelSurfaceParticlesConfig): dry, wet, frozen
local lib_m, world_road = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary"), nil; local state = {}
local function road_is(what, now) -- how wet and how frozen the game says such a road is now
    local s = state[what]; if s and now < s.at and s.at - now < 5 then return s[1], s[2] end; s = { 0, 0, at = now + 2 }; state[what] = s; if not ok(world_road) then world_road = StaticFindObject("/dmrender/Data/Materials/Parameters/MPC_Environment.MPC_Environment") end
    if ok(world_road) and ok(D.world) then s[1] = lib_m:GetScalarParameterValue(D.world, world_road, FName(what .. "Wetness")); s[2] = lib_m:GetScalarParameterValue(D.world, world_road, FName(what .. "Freeze")) end; return s[1], s[2]
end
function D.ground(name, now) -- name of the game's material, such as PM_SurfaceGravelFine: { number, number of the second one }
    local n = name or ""; if n:find("Snow") or n:find("Ice") then return 9 end; if n:find("Grass") then local wet, cold = road_is("HardFineGravel", now); return cold > 0.475 and 3 or wet > 0.25 and 5 or 4 end
    if n:find("Gravel") or n:find("Sand") or n:find("Dirt") or n:find("Mud") then local wet, cold = road_is("HardFineGravel", now); return cold > 0.475 and 8 or wet > 0.25 and (dusty and 11 or 7) or dusty and 10 or 6 end
    local wet, cold = road_is("Tarmac", now); if cold > 0.475 then return 3 end; return TARMAC, wet > 0.4 and WATER or nil
end

-- The game draws a car's snow at 2, after its lamps. Seen from outside theirs comes after your own windows too, or those stand out in the cloud. And it goes by where the car is: the cloud of one that has
-- just driven past the camera still hangs in front of the next one, whose cloud then lay over it as a dark patch. So the depth in the picture counts, and a car behind the camera is the nearest.
function D.order(others, eye, look, mine) -- mine: where your car is, nil in a replay
    local out = not mine or (eye.X - mine.x) ^ 2 + (eye.Y - mine.y) ^ 2 + (eye.Z - mine.z) ^ 2 > 260 ^ 2; local a, list = math.rad(look), {}
    for _, c in pairs(others) do if not out then c.over = 2 elseif c.pos then list[#list + 1] = { c, (c.pos.X - eye.X) * math.cos(a) + (c.pos.Y - eye.Y) * math.sin(a) } end end
    table.sort(list, function(p, q) return p[2] > q[2] end); for i, e in ipairs(list) do e[1].over = 2 + i end
end

function D.stop(c) for _, f in ipairs(c.dust or {}) do if f.on then f.on = false; if ok(f.o) then f.o:Deactivate() end end end end -- what is in the air stays there until it has settled

-- The same rules as the game's for your own car. rim: how fast the tyre's face runs, ahead: how fast the wheel moves over the road, side: how fast the car slides; all cm/s
function D.rules(rim, ahead, side)
    local fast = math.sqrt(ahead * ahead + side * side); local main = clamp((fast * 0.036 - 5) / 45, 0, 1); local over, brake = 0, 0; local a, r = math.abs(ahead), math.abs(rim)
    if r > a and r > 100 then local s = (r - a) / r; over = clamp(s > 0.7 and 1 or 1.4 * s * s, 0, 1) elseif a > 100 then local s = (a - r) / a; brake = clamp(s > 0.7 and 1 or 1.4 * s * s, 0, 1) end
    local s = fast > 50 and side / fast or 0; return main, over, brake, s * math.abs(s)
end

-- Where the effect sits on the car, as the game tells it for yours: with it the flakes know where the body is and go around it. A direction alone is not taken, and they fly through the car.
function D.sits(x, y, z) return { XPlane = { X = 0, Y = -1, Z = 0, W = 0 }, YPlane = { X = 1, Y = 0, Z = 0, W = 0 }, ZPlane = { X = 0, Y = 0, Z = 1, W = 0 }, WPlane = { X = x, Y = y, Z = z, W = 1 } } end
local function hub(f) local l = f.o:K2_GetComponentLocation(); return { X = l.X, Y = l.Y, Z = l.Z + f.r - 1.5 } end -- the middle of the wheel, the effect itself is on the ground

function D.follow(c, p) -- whenever the car moves, near or far: a flake starts where the wheel is now, and so does the big cloud. Left behind, it rose where the car had started
    if not c.dust or c.dust.of ~= c.actor then return end; local far = c.far >= 3000 and { X = p.x, Y = p.y, Z = p.z + 22 }; for _, f in ipairs(c.dust) do if f.on and ok(f.o) then f.o:SetVariablePosition(TYRE, hub(f)); if far then f.o:SetVariablePosition(CABIN, far) end end end -- closer than that D.guard says where the cabin is
end

-- A car's snow goes around its own body, but knows nothing of the others and flew right through the car behind it. The game has a ball no flake gets into, meant for the car's own cabin.
-- It goes to the car that is about to drive into the snow, the nearest one behind; without one it stays at home, and in deep snow too: there the flakes fly so high that they would fill the own cabin.
function D.behind(c, all) -- c, all: { pos = { X, Y, Z }, p = { yaw } }
    local a = math.rad(c.p.yaw); local fx, fy = -math.sin(a), math.cos(a); local best, least = nil, 4000 ^ 2
    for _, o in pairs(all) do if o ~= c and o.pos then local x, y = o.pos.X - c.pos.X, o.pos.Y - c.pos.Y; local far = x * x + y * y; if far < least and x * fx + y * fy < 100 and math.abs(o.pos.Z - c.pos.Z) < 1000 then best = o; least = far end end end
    return best
end
function D.guard(others, mine) -- every picture, once all stand where they belong. mine: where your car is
    local all = { { pos = mine } }; for _, c in pairs(others) do if c.pos and c.p then all[#all + 1] = c end end
    for _, c in ipairs(all) do if c.dust and c.dust.of == c.actor and c.far < 3000 then local soft = c.live and c.live.soft ~= 0; local q = not soft and D.behind(c, all) or nil; local at = (q or c).pos; at = { X = at.X, Y = at.Y, Z = at.Z + (q and 45 or 22) }; local room = (q or soft) and 215 or 145
            for _, f in ipairs(c.dust) do if f.on and ok(f.o) then f.o:SetVariablePosition(CABIN, at); if f.room ~= room then f.room = room; f.o:SetVariableFloat(ROOM, room) end end end end end
end

-- c.dust: one entry for each effect a wheel has had. When the ground under it changes, the old one ends and what it threw up settles by itself, while the next one begins: so does the game
local function start(c, w, n)
    local t = kind_of(n); if not t then return end; local q = w[6]; local o = lib:SpawnSystemAttached(t.o, c.pivot, none, { X = q[1], Y = q[2], Z = q[3] - q[4] }, { Pitch = 0, Yaw = -90, Roll = 0 }, 0, false, false, 0, false); if not ok(o) then return end
    o:SetTranslucencySortDistanceOffset(-500); local f = { o = o, n = n, t = t, on = false, front = w[4], i = w[2] + 1, w = corner(q[1], q[2]), r = q[4] + 2, room = 145 }; c.dust[#c.dust + 1] = f
    for _, x in ipairs(t.paint) do o:SetVariableLinearColor(x[1], x[2]) end; f.painted = t.seen; o:SetVariableFloat(RADIUS, f.r); o:SetVariableFloat(WIDTH, 11); o:SetVariableFloat(SPARKS, 0); o:SetVariableFloat(REAR, f.front and 0 or 1); o:SetVariableFloat(ROOM, 145); o:SetVariableVec3(WAY, { X = 1, Y = q[1] > 0 and 1 or -1, Z = 1 }); o:SetVariableMatrix(AHEAD, D.sits(q[1], q[2], q[3] - q[4])); return f -- sparks: a rim on the road. Left alone it is on
end
function D.trails(c) -- the big cloud behind a car on dusty gravel is as strong as the effect itself moves, from one picture to the next: a car moved only every second picture had none
    if not c.dust then return false end; for _, f in ipairs(c.dust) do if f.on and (f.n == 10 or f.n == 11) then return true end end; return false
end
function D.wanted(c, i, w) -- the effects of wheel i, and how strong: what its own PC says, or what lies under it
    local v = c.live and c.live.under; if v then local k = corner(w[6][1], w[6][2]) + 1; return v[k], v[k + 4], v[k + 8], v[k + 12] end; local g = c.floor and c.floor[i]; if g then return g[1], g[2] or 0 end; return 0, 0
end
function D.under_me() local n = under:byte(1) & 15; return n > 0 and n or TARMAC end -- what your own front wheel drives on, where the ground can't be asked
function D.guess(n, main, over, brake, slide) -- how strong, for a test driver: smoke only from tyres that slip, splashes by the speed
    if n == TARMAC then local slip = math.max(over, brake); local v = slip > 0.15 and 0.3 * slip or math.abs(slide) > 0.12 and 0.5 * math.abs(slide) or 0; return v < 0.03 and 0 or v end; return (n == WATER or n == 5 or n == 7 or n == 11) and main * 0.6 or 0
end
function D.show(c, p, far) -- c.wheels: { part, number, right, front, place }
    local hold = c.pace == 0; if c.dust and c.dust.of == c.actor and (c.dust.hold or false) ~= hold then c.dust.hold = hold; for _, f in ipairs(c.dust) do if ok(f.o) then f.o:SetPaused(hold) end end end; if hold then return end -- the replay is stopped: the snow hangs in the air
    local k = c.pace and 1 / c.pace or 1; local vx, vy = p.vx * k, p.vy * k -- slow motion slows the whole game and the snow with it: how strong it is goes by how fast the car really was
    local fast = math.sqrt(vx * vx + vy * vy); local turning = 0; for i = 1, 4 do turning = math.max(turning, math.abs(c.turns and c.turns[i] or 0) * 32) end
    if far > D.FAR or fast < 120 and turning < 400 then if c.dust then D.stop(c) end; return end
    if c.dust and (c.dust.of ~= c.actor or #c.dust > 0 and not ok(c.dust[1].o)) then c.dust = nil end; if not c.dust then c.dust = { of = c.actor } end
    local a = math.rad(p.yaw); local side, ahead = vx * math.cos(a) + vy * math.sin(a), -vx * math.sin(a) + vy * math.cos(a); local near = far < (c.dust.near and D.NEAR * 1.15 or D.NEAR); c.dust.near = near
    for _, wheel in ipairs(c.wheels) do local q = wheel[6]; if q then local i = wheel[2] + 1; local n1, n2, s1, s2 = D.wanted(c, i, wheel); local w = c.turns and c.turns[i] or ahead / (q[4] + 2); local main, over, brake, slide = D.rules(w * (q[4] + 2), ahead, side);
            if not s1 then s1 = D.guess(n1, main, over, brake, slide); s2 = D.guess(n2, main, over, brake, slide); if n1 == TARMAC and s1 == 0 then n1 = 0 end end; local t = c.thrown or { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }; c.thrown = t; local place = corner(q[1], q[2]) + 1; t[place] = n1; t[place + 4] = n2; t[place + 8] = s1; t[place + 12] = s2 -- for the replay
            if wheel[4] and not near then n1, n2 = 0, 0 end
            for k = 1, 2 do local n = k == 1 and n1 or n2; local power = k == 1 and s1 or s2;
                if n > 0 then local f; for at, x in ipairs(c.dust) do if x.i == i and x.n == n then f = x; if x.thin and not D.thin then if ok(x.o) then x.o:Deactivate() end; table.remove(c.dust, at); f = nil; break end end end; f = f or start(c, wheel, n) -- a cloud once taken away never comes back in the same effect: a new one
                    if f and ok(f.o) then local o, t = f.o, f.t
                        if f.painted ~= t.seen then f.painted = t.seen; for _, x in ipairs(t.paint) do o:SetVariableLinearColor(x[1], x[2]) end end; if f.road ~= t.turn then f.road = t.turn; for _, x in ipairs(t.road) do o:SetVariableFloat(x[1], x[2]) end end
                        if SNOW[n] then local soft = (c.live and c.live.soft or 0) >> f.w & 17; if f.soft ~= soft then f.soft = soft; o:SetVariableFloat(DEEP, soft & 1); o:SetVariableFloat(BANK, soft >> 4) end end
                        if f.on and f.thin ~= D.thin then f.thin = D.thin; if f.thin then for _, x in ipairs(t.clouds) do o:SetEmitterEnable(x, false) end end end; local order = c.over or 2; if f.over ~= order then f.over = order; o:SetTranslucentSortPriority(order) end
                        o:SetVariableFloat(SPIN, w); o:SetVariableFloat(OVER, over); o:SetVariableFloat(BRAKE, brake); o:SetVariableFloat(SIGN, w < 0 and -1 or 1); if n == TARMAC then o:SetVariableFloat(SMOKE, power) else o:SetVariableFloat(MAIN, main); o:SetVariableFloat(SIDE, slide); o:SetVariableFloat(SPLASH, power) end
                        if not f.on then f.on = true; o:SetVariablePosition(TYRE, hub(f)); o:SetVariablePosition(CABIN, { X = p.x, Y = p.y, Z = p.z + 22 }); o:Activate(false); f.thin = D.thin; if f.thin then for _, x in ipairs(t.clouds) do o:SetEmitterEnable(x, false) end end end end end end -- a cloud can only be taken away once the effect runs
            for _, f in ipairs(c.dust) do if f.on and f.i == i and f.n ~= n1 and f.n ~= n2 then f.on = false; if ok(f.o) then f.o:Deactivate() end end end end end
end
return D

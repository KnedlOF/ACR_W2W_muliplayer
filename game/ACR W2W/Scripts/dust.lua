-- What the others' wheels throw up: snow, dust, gravel, leaves. The game has an effect for each kind of ground and gives your own car the right one,
-- so theirs is copied from yours: all of you are on the same stage. It hangs on the car you see and needs no physics.
-- How strong it is follows their real wheels, by the same rules the game uses for yours (measured on your own car: speed, wheels that spin, slide or lock).
local D = { FAR = 15000, NEAR = 2500, thin = false } -- cm: as far as there is any; as far as the front wheels have theirs too. thin: without the cloud, to see past them. c.over: the order it is drawn in, see D.order
local function ok(o) return o ~= nil and o:IsValid() end
local lib, class, none = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"), StaticFindObject("/Script/Niagara.NiagaraComponent"), FName("None")
local SPIN, MAIN, SIDE, RADIUS, TYRE, OVER, BRAKE, SIGN, REAR = FName("WheelAngularSpeed"), FName("MainIntensity"), FName("LateralIntensity"), FName("TireRadius"), FName("WSTirePosition"), FName("SpinIntensity"), FName("BrakeIntensity"), FName("SpeedSign"), FName("IsRearWheel")
local CABIN = FName("CockpitSphereCenterWS") -- nothing flies through the car
local ROOM, AHEAD = FName("CockpitSphereRadius"), FName("ComponentToCar")
local COLOURS = { "MinColor", "MaxColor", "SmokeMinColor", "SmokeMaxColor" }
local DEEP, BANK = FName("Particles_IsDeepSnow"), FName("Particles_InSnowbank") -- each wheel for itself: everybody says it of their own car. Yours for all of them made everybody plough through deep snow, in the whole replay even
local GROUND = { "WetnessAttenuation", "FreezeAttenuation", "FreezeIntensity", "WetLevel", "PuddlesDirtPercentage", "SplashIntensity" } -- how the road is where you are
local CLOUD = { SnowCloud = true, SnowCloudTrail = true, DirtSmoke001 = true, WaterCloud = true }
local mine, mine_of, look_at, kind, paint, road, clouds = {}, nil, 0, nil, {}, {}, {}
local function clamp(v, a, b) return v < a and a or v > b and b or v end

function D.look(pawn, speed, now) -- twice a second, while you drive: which effect do your own wheels have?
    if now < look_at and look_at - now < 2 then return end; look_at = now + 0.5; local id = pawn:GetFullName()
    if mine_of ~= id then mine_of = id; mine = {}; local root = pawn:K2_GetRootComponent():GetFName():ToString()
        for _, e in ipairs(pawn:K2_GetComponentsByClass(class)) do local o = e.get and e:get() or e; local up = o.AttachParent; if ok(up) and up:GetFName():ToString() == root then mine[#mine + 1] = o end end end
    if speed < 500 then return end; local best
    for _, o in ipairs(mine) do if ok(o) and o:IsActive() and ok(o.Asset) and o.Asset:GetFullName():find("/Vehicles/Wheel") then best = o; break end end
    if not best then kind = nil; return end
    local p = best.OverrideParameters; local at, bytes = {}, p.ParameterData; for i = 1, #p.SortedParameterOffsets do local v = p.SortedParameterOffsets[i]; at[v.Name:ToString()] = v.Offset end
    local function floats(n, many) local from = at["User." .. n]; if not from or from + many * 4 > #bytes then return end; local b = {}; for k = 1, many * 4 do b[k] = string.char(bytes[from + k] & 255) end; return string.unpack("<" .. ("f"):rep(many), table.concat(b)) end
    road = {}; for _, n in ipairs(GROUND) do local v = floats(n, 1); if v then road[#road + 1] = { FName(n), v } end end; road.new = (D.turn or 0) + 1; D.turn = road.new
    if kind and ok(kind) and kind:GetAddress() == best.Asset:GetAddress() then return end; kind = best.Asset
    paint = {}; for _, n in ipairs(COLOURS) do local r, g, u, a = floats(n, 4); if r then paint[#paint + 1] = { FName(n), { R = r, G = g, B = u, A = a } } end end
    clouds = {}; for i = 1, #kind.EmitterHandles do local h = kind.EmitterHandles[i]; local n = h.Name:ToString(); if CLOUD[n] and h.bIsEnabled then clouds[#clouds + 1] = FName(n) end end
end

-- Which of your wheels are in deep snow (1 2 4 8) or in the bank beside the road (16 32 64 128), as the game says it of the effect each wheel has right now
local soft, soft_at, places = 0, 0, {}
local function corner(x, y) return (y > 0 and 0 or 2) + (x > 0 and 1 or 0) end
function D.soft(now)
    if now < soft_at and soft_at - now < 1 then return soft end; soft_at = now + 0.1; local bits = 0
    for _, o in ipairs(mine) do if ok(o) and o:IsActive() and ok(o.Asset) then local id = o.Asset:GetAddress(); local p = o.OverrideParameters; local all = #p.SortedParameterOffsets; local at = places[id]
            if not at or at.all ~= all then at = { all = all }; places[id] = at; for i = 1, all do local v = p.SortedParameterOffsets[i]; local n = v.Name:ToString(); if n == "User.Particles_IsDeepSnow" then at[1] = v.Offset elseif n == "User.Particles_InSnowbank" then at[2] = v.Offset end end end
            local l = o.RelativeLocation; local w = corner(l.X, l.Y); local b = p.ParameterData; for k = 1, 2 do if at[k] and at[k] + 4 <= #b and b[at[k] + 4] & 255 == 63 then bits = bits | 1 << (w + (k - 1) * 4) end end end end -- 63: the last byte of every number from 0.5 up to 1
    soft = bits; return bits
end

-- The game draws a car's snow at 2, after its lamps. Seen from outside theirs comes after your own windows too, or those stand out in the cloud. And it goes by where the car is: the cloud of one that has
-- just driven past the camera still hangs in front of the next one, whose cloud then lay over it as a dark patch. So the depth in the picture counts, and a car behind the camera is the nearest.
function D.order(others, eye, look, mine) -- mine: where your car is, nil in a replay
    local out = not mine or (eye.X - mine.x) ^ 2 + (eye.Y - mine.y) ^ 2 + (eye.Z - mine.z) ^ 2 > 260 ^ 2; local a, list = math.rad(look), {}
    for _, c in pairs(others) do if not out then c.over = 2 elseif c.pos then list[#list + 1] = { c, (c.pos.X - eye.X) * math.cos(a) + (c.pos.Y - eye.Y) * math.sin(a) } end end
    table.sort(list, function(p, q) return p[2] > q[2] end); for i, e in ipairs(list) do e[1].over = 2 + i end
end

function D.stop(c) for _, f in ipairs(c.dust or {}) do if f.on then f.on = false; if ok(f.o) then f.o:Deactivate() end end end end

-- The same rules as the game's for your own car. rim: how fast the tyre's face runs, ahead: how fast the wheel moves over the road, side: how fast the car slides; all cm/s
function D.rules(rim, ahead, side)
    local fast = math.sqrt(ahead * ahead + side * side); local main = clamp((fast * 0.036 - 5) / 45, 0, 1); local over, brake = 0, 0; local a, r = math.abs(ahead), math.abs(rim)
    if r > a and r > 100 then local s = (r - a) / r; over = clamp(s > 0.7 and 1 or 1.4 * s * s, 0, 1) elseif a > 100 then local s = (a - r) / a; brake = clamp(s > 0.7 and 1 or 1.4 * s * s, 0, 1) end
    local s = fast > 50 and side / fast or 0; return main, over, brake, s * math.abs(s)
end

-- Where the effect sits on the car, as the game tells it for yours: with it the flakes know where the body is and go around it. A direction alone is not taken, and they fly through the car.
function D.sits(x, y, z) return { XPlane = { X = 0, Y = -1, Z = 0, W = 0 }, YPlane = { X = 1, Y = 0, Z = 0, W = 0 }, ZPlane = { X = 0, Y = 0, Z = 1, W = 0 }, WPlane = { X = x, Y = y, Z = z, W = 1 } } end
local function hub(f) local l = f.o:K2_GetComponentLocation(); return { X = l.X, Y = l.Y, Z = l.Z + f.r - 1.5 } end -- the middle of the wheel, the effect itself is on the ground

function D.follow(c, p) -- every picture close by: a flake starts where the wheel is now
    if not c.dust or c.dust.of ~= c.actor then return end; for _, f in ipairs(c.dust) do if f.on and ok(f.o) then f.o:SetVariablePosition(TYRE, hub(f)) end end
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

function D.show(c, p, far) -- c.wheels: { part, number, right, front, place }
    local hold = c.pace == 0; if c.dust and c.dust.of == c.actor and (c.dust.hold or false) ~= hold then c.dust.hold = hold; for _, f in ipairs(c.dust) do if ok(f.o) then f.o:SetPaused(hold) end end end; if hold then return end -- the replay is stopped: the snow hangs in the air
    local k = c.pace and 1 / c.pace or 1; local vx, vy = p.vx * k, p.vy * k -- slow motion slows the whole game and the snow with it: how strong it is goes by how fast the car really was
    local fast = math.sqrt(vx * vx + vy * vy); local turning = 0; for i = 1, 4 do turning = math.max(turning, math.abs(c.turns and c.turns[i] or 0) * 32) end
    if far > D.FAR or fast < 250 and turning < 400 or not kind or not ok(kind) then if c.dust then D.stop(c) end; return end
    if c.dust and (c.dust.of ~= c.actor or #c.dust > 0 and not ok(c.dust[1].o)) then c.dust = nil end
    if not c.dust then c.dust = { of = c.actor }; for _, w in ipairs(c.wheels) do if w[6] then
                local o = lib:SpawnSystemAttached(kind, c.pivot, none, { X = w[6][1], Y = w[6][2], Z = w[6][3] - w[6][4] }, { Pitch = 0, Yaw = -90, Roll = 0 }, 0, false, false, 0, false); if ok(o) then o:SetTranslucencySortDistanceOffset(-500); c.dust[#c.dust + 1] = { o = o, on = false, front = w[4], i = w[2] + 1, w = corner(w[6][1], w[6][2]), r = w[6][4] + 2, sits = D.sits(w[6][1], w[6][2], w[6][3] - w[6][4]) } end end end end
    local a = math.rad(p.yaw); local side, ahead = vx * math.cos(a) + vy * math.sin(a), -vx * math.sin(a) + vy * math.cos(a); local near = far < (c.dust.near and D.NEAR * 1.15 or D.NEAR); c.dust.near = near
    for _, f in ipairs(c.dust) do local o = f.o; if ok(o) then
            if f.front and not near then if f.on then f.on = false; o:Deactivate() end else
                if f.kind ~= kind:GetAddress() then f.kind = kind:GetAddress(); f.on = false; f.thin = nil; f.road = nil; f.room = 145; f.soft = nil; o:SetAsset(kind, true); for _, x in ipairs(paint) do o:SetVariableLinearColor(x[1], x[2]) end; o:SetVariableFloat(RADIUS, f.r); o:SetVariableFloat(REAR, f.front and 0 or 1); o:SetVariableFloat(ROOM, 145); o:SetVariableMatrix(AHEAD, f.sits) end
                if f.road ~= road.new then f.road = road.new; for _, x in ipairs(road) do o:SetVariableFloat(x[1], x[2]) end end
                local soft = (c.live and c.live.soft or 0) >> f.w & 17; if f.soft ~= soft then f.soft = soft; o:SetVariableFloat(DEEP, soft & 1); o:SetVariableFloat(BANK, soft >> 4) end
                if f.thin ~= D.thin then f.thin = D.thin; for _, n in ipairs(clouds) do o:SetEmitterEnable(n, not D.thin) end end
                local over = c.over or 2; if f.over ~= over then f.over = over; o:SetTranslucentSortPriority(over) end
                local w = c.turns and c.turns[f.i] or ahead / f.r; local main, over, brake, slide = D.rules(w * f.r, ahead, side)
                o:SetVariableFloat(SPIN, w); o:SetVariableFloat(MAIN, main); o:SetVariableFloat(OVER, over); o:SetVariableFloat(BRAKE, brake); o:SetVariableFloat(SIDE, slide); o:SetVariableFloat(SIGN, w < 0 and -1 or 1)
                if not f.on then f.on = true; o:SetVariablePosition(TYRE, hub(f)); o:SetVariablePosition(CABIN, { X = p.x, Y = p.y, Z = p.z + 22 }); o:Activate(true) end end end end
end
return D

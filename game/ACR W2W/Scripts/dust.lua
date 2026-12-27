-- What the others' wheels throw up: snow, dust, gravel, leaves. The game has an effect for each kind of ground and gives your own car the right one,
-- so theirs is copied from yours: all of you are on the same stage. It hangs on the car you see and needs no physics.
-- How strong it is follows their real wheels, by the same rules the game uses for yours (measured on your own car: speed, wheels that spin, slide or lock).
local D = { FAR = 15000, NEAR = 2500, thin = false } -- cm: as far as there is any; as far as the front wheels have theirs too. thin: without the cloud, to see past them
local function ok(o) return o ~= nil and o:IsValid() end
local lib, class, none = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"), StaticFindObject("/Script/Niagara.NiagaraComponent"), FName("None")
local SPIN, MAIN, SIDE, RADIUS, TYRE, OVER, BRAKE, SIGN, REAR = FName("WheelAngularSpeed"), FName("MainIntensity"), FName("LateralIntensity"), FName("TireRadius"), FName("WSTirePosition"), FName("SpinIntensity"), FName("BrakeIntensity"), FName("SpeedSign"), FName("IsRearWheel")
local CABIN = FName("CockpitSphereCenterWS") -- nothing flies through the car
local ROOM, AHEAD = FName("CockpitSphereRadius"), FName("ComponentToCar")
local COLOURS = { "MinColor", "MaxColor", "SmokeMinColor", "SmokeMaxColor" }
local GROUND = { "Particles_IsDeepSnow", "WetnessAttenuation", "FreezeAttenuation", "FreezeIntensity", "WetLevel", "PuddlesDirtPercentage", "SplashIntensity" } -- how the road is where you are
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

function D.stop(c) for _, f in ipairs(c.dust or {}) do if f.on then f.on = false; if ok(f.o) then f.o:Deactivate() end end end end

-- The same rules as the game's for your own car. rim: how fast the tyre's face runs, ahead: how fast the wheel moves over the road, side: how fast the car slides; all cm/s
function D.rules(rim, ahead, side)
    local fast = math.sqrt(ahead * ahead + side * side); local main = clamp((fast * 0.036 - 5) / 45, 0, 1); local over, brake = 0, 0; local a, r = math.abs(ahead), math.abs(rim)
    if r > a and r > 100 then local s = (r - a) / r; over = clamp(s > 0.7 and 1 or 1.4 * s * s, 0, 1) elseif a > 100 then local s = (a - r) / a; brake = clamp(s > 0.7 and 1 or 1.4 * s * s, 0, 1) end
    local s = fast > 50 and side / fast or 0; return main, over, brake, s * math.abs(s)
end

function D.follow(c, p) -- every picture close by: a flake starts where the wheel is now
    if not c.dust or c.dust.of ~= c.actor then return end; local at; for _, f in ipairs(c.dust) do if f.on and ok(f.o) then at = at or { X = p.x, Y = p.y, Z = p.z }; f.o:SetVariablePosition(TYRE, f.o:K2_GetComponentLocation()); f.o:SetVariablePosition(CABIN, at) end end
end

function D.show(c, p, far) -- c.wheels: { part, number, right, front, place }
    local fast = math.sqrt(p.vx * p.vx + p.vy * p.vy); local turning = 0; for i = 1, 4 do turning = math.max(turning, math.abs(c.turns and c.turns[i] or 0) * 32) end
    if far > D.FAR or fast < 250 and turning < 400 or not kind or not ok(kind) then if c.dust then D.stop(c) end; return end
    if c.dust and (c.dust.of ~= c.actor or #c.dust > 0 and not ok(c.dust[1].o)) then c.dust = nil end
    if not c.dust then c.dust = { of = c.actor }; for _, w in ipairs(c.wheels) do if w[6] then
                local o = lib:SpawnSystemAttached(kind, c.pivot, none, { X = w[6][1], Y = w[6][2], Z = w[6][3] - w[6][4] }, { Pitch = 0, Yaw = -90, Roll = 0 }, 0, false, false, 0, false); if ok(o) then c.dust[#c.dust + 1] = { o = o, on = false, front = w[4], i = w[2] + 1, r = w[6][4] + 2 } end end end end
    local a = math.rad(p.yaw); local side, ahead = p.vx * math.cos(a) + p.vy * math.sin(a), -p.vx * math.sin(a) + p.vy * math.cos(a); local near = far < (c.dust.near and D.NEAR * 1.15 or D.NEAR); c.dust.near = near
    for _, f in ipairs(c.dust) do local o = f.o; if ok(o) then
            if f.front and not near then if f.on then f.on = false; o:Deactivate() end else
                if f.kind ~= kind:GetAddress() then f.kind = kind:GetAddress(); f.on = false; f.thin = nil; f.road = nil; o:SetAsset(kind, true); for _, x in ipairs(paint) do o:SetVariableLinearColor(x[1], x[2]) end; o:SetVariableFloat(RADIUS, f.r); o:SetVariableFloat(REAR, f.front and 0 or 1); o:SetVariableFloat(ROOM, 145); o:SetVariableVec3(AHEAD, { X = 0, Y = -1, Z = 0 }) end
                if f.road ~= road.new then f.road = road.new; for _, x in ipairs(road) do o:SetVariableFloat(x[1], x[2]) end end
                if f.thin ~= D.thin then f.thin = D.thin; for _, n in ipairs(clouds) do o:SetEmitterEnable(n, not D.thin) end end
                local w = c.turns and c.turns[f.i] or ahead / f.r; local main, over, brake, slide = D.rules(w * f.r, ahead, side)
                o:SetVariableFloat(SPIN, w); o:SetVariableFloat(MAIN, main); o:SetVariableFloat(OVER, over); o:SetVariableFloat(BRAKE, brake); o:SetVariableFloat(SIDE, slide); o:SetVariableFloat(SIGN, w < 0 and -1 or 1)
                if not f.on then f.on = true; o:SetVariablePosition(TYRE, o:K2_GetComponentLocation()); o:Activate(true) end end end end
end
return D

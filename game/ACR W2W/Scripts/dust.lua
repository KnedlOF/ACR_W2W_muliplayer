-- What the others' wheels throw up: snow, dust, gravel, leaves. The game has an effect for each kind of ground and gives your own car the right one,
-- so theirs is copied from yours: all of you are on the same stage. It hangs on the car you see and needs no physics.
local D = { FAR = 12000 }
local function ok(o) return o ~= nil and o:IsValid() end
local lib, class, none = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary"), StaticFindObject("/Script/Niagara.NiagaraComponent"), FName("None")
local SPIN, MAIN, SIDE, RADIUS, TYRE = FName("WheelAngularSpeed"), FName("MainIntensity"), FName("LateralIntensity"), FName("TireRadius"), FName("WSTirePosition")
local COLOURS = { "MinColor", "MaxColor", "SmokeMinColor", "SmokeMaxColor" }
local mine, mine_of, look_at, kind, paint = {}, nil, 0, nil, {}

function D.look(pawn, speed, now) -- twice a second, while you drive: which effect do your own wheels have?
    if now < look_at and look_at - now < 2 then return end; look_at = now + 0.5; local id = pawn:GetFullName()
    if mine_of ~= id then mine_of = id; mine = {}; local root = pawn:K2_GetRootComponent():GetFName():ToString()
        for _, e in ipairs(pawn:K2_GetComponentsByClass(class)) do local o = e.get and e:get() or e; local up = o.AttachParent; if ok(up) and up:GetFName():ToString() == root then mine[#mine + 1] = o end end end
    if speed < 500 then return end; local best
    for _, o in ipairs(mine) do if ok(o) and o:IsActive() and ok(o.Asset) and o.Asset:GetFullName():find("/Vehicles/Wheel") then best = o; break end end
    if not best then kind = nil; return end; if kind and ok(kind) and kind:GetAddress() == best.Asset:GetAddress() then return end; kind = best.Asset
    paint = {}; local p = best.OverrideParameters; local at, bytes = {}, p.ParameterData; for i = 1, #p.SortedParameterOffsets do local v = p.SortedParameterOffsets[i]; at[v.Name:ToString()] = v.Offset end
    for _, n in ipairs(COLOURS) do local from = at["User." .. n]; if from and from + 16 <= #bytes then local b = {}; for k = 1, 16 do b[k] = string.char(bytes[from + k] & 255) end; local r, g, u, a = string.unpack("<ffff", table.concat(b)); paint[#paint + 1] = { FName(n), { R = r, G = g, B = u, A = a } } end end
end

function D.stop(c) for _, f in ipairs(c.dust or {}) do if f.on then f.on = false; if ok(f.o) then f.o:Deactivate() end end end end

function D.show(c, p, far) -- c.wheels: { part, number, right, front, place }
    local fast = math.sqrt(p.vx * p.vx + p.vy * p.vy); if far > D.FAR or fast < 250 or not kind or not ok(kind) then if c.dust then D.stop(c) end; return end
    if c.dust and (c.dust.of ~= c.actor or #c.dust > 0 and not ok(c.dust[1].o)) then c.dust = nil end
    if not c.dust then c.dust = { of = c.actor }; for _, w in ipairs(c.wheels) do if not w[4] and w[6] then
                local o = lib:SpawnSystemAttached(kind, c.pivot, none, { X = w[6][1], Y = w[6][2], Z = w[6][3] - w[6][4] }, { Pitch = 0, Yaw = 0, Roll = 0 }, 0, false, false, 0, false); if ok(o) then c.dust[#c.dust + 1] = { o = o, on = false } end end end end
    local a = math.rad(p.yaw); local side = (p.vx * math.cos(a) + p.vy * math.sin(a)) / 1000; local spin = fast / 32
    for _, f in ipairs(c.dust) do local o = f.o; if ok(o) then
            if f.kind ~= kind:GetAddress() then f.kind = kind:GetAddress(); f.on = false; o:SetAsset(kind, true); for _, x in ipairs(paint) do o:SetVariableLinearColor(x[1], x[2]) end; o:SetVariableFloat(RADIUS, 32); o:SetVariableFloat(MAIN, 1) end
            o:SetVariableFloat(SPIN, spin); o:SetVariableFloat(SIDE, math.max(-1, math.min(1, side))); o:SetVariablePosition(TYRE, o:K2_GetComponentLocation())
            if not f.on then f.on = true; o:Activate(true) end end end
end
return D

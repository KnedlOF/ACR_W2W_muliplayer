-- The lights of the cars. The glass of a car's lights has a switch for each kind, a number in its material.
-- How bright a brake light is differs from car to car: it is read from your own while you brake, and the others' get the same. The game's own switch (bBrakeLightsOn) is of no use here: it follows the pedal of the hidden body, and is back in the next picture.
local L = { bright = 1 }; local PEDAL = 0.04
local PARTS = { "Lights_FL_Component", "Lights_FR_Component", "Lights_RL_Component", "Lights_RR_Component", "Boot_Component" }
local LOW, HIGH, BRAKE, BACK = FName("CarLights_LowBeamIntensity"), FName("CarLights_HighBeamIntensity"), FName("CarLights_BrakeIntensity"), FName("CarLights_ReverseIntensity")
local function ok(o) return o ~= nil and o:IsValid() end
local function get(m, k) return m:K2_GetScalarParameterValue(k) end
local function glass(a) -- all lights of a car
    local t = {}; for _, part in ipairs(PARTS) do local o = a[part]; if ok(o) then for i = 0, o:GetNumMaterials() - 1 do local m = o:GetMaterial(i); if ok(m) and m:GetFName():ToString():find("Light") and m:GetClass():GetFName():ToString() == "MaterialInstanceDynamic" then t[#t + 1] = m end end end end; return t
end
local function beams(m) return (get(m, LOW) > 0.01 and 1 or 0) + (get(m, HIGH) > 0.01 and 2 or 0) end

-- ---------------------------------------------------------------- your own car
local own = { value = 0 }
function L.mine(pawn, brake, now) -- what the others should see on it: 1 low beam, 2 high beam, 4 reversing
    if now < (own.next or 0) and now > (own.next or 0) - 1 then return own.value end; own.next = now + 0.2; local id = pawn:GetFullName()
    if own.id ~= id or not ok(own.glass and own.glass[1]) then own = { id = id, value = 0, next = now + 0.2, glass = glass(pawn) }; if not own.glass[1] then return 0 end end
    if brake > 0.2 and not own.known then own.down = (own.down or 0) + 1; if own.down > 2 then local top = 0; for _, m in ipairs(own.glass) do if ok(m) then top = math.max(top, get(m, BRAKE)) end end; if top > 0.01 then own.known = true; L.bright = top; print(string.format("[ACR W2W] brake lights: %.2f\n", top)) end end else own.down = nil end
    own.value = beams(own.glass[1]) + (pawn:GetGear():ToString() == "R" and 4 or 0); return own.value
end

-- ---------------------------------------------------------------- the others' cars
local function put(c, k, v) for _, m in ipairs(c.lamps) do if ok(m) then m:SetScalarParameterValue(k, v) end end end
function L.take(c) c.lamps = glass(c.actor); c.stop = nil; c.back = nil; c.sought = nil end
function L.glow(c, p, now)
    local one = c.lamps[#c.lamps]; if not ok(one) and (now > (c.sought or 0) or now < (c.sought or 0) - 6) then L.take(c); c.sought = now + 5; one = c.lamps[#c.lamps] end; if not ok(one) then return end -- the game can give a part new glass
    local a = c.actor; local on = math.floor(p.lamps + 0.5); local stop, back = p.brake > PEDAL and L.bright or 0, on & 4 > 0 and 1 or 0
    if stop ~= c.stop or math.abs(get(one, BRAKE) - stop) > 0.01 then c.stop = stop; put(c, BRAKE, stop) end
    if back ~= c.back or math.abs(get(one, BACK) - back) > 0.01 then c.back = back; put(c, BACK, back) end
    if now > (c.lit or 0) or now < (c.lit or 0) - 2 then c.lit = now + 0.7; local have = beams(c.lamps[1]); if have ~= on & 3 and (c.tries or 0) < 6 then c.tries = (c.tries or 0) + 1; a.CarLights:ServerCycleLights(false, false) elseif have == on & 3 then c.tries = 0 end end -- the switch goes round: off, low, high
end
return L

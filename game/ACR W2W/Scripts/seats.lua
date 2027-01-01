-- Where the wheels sit on every car, cm: to the side, ahead and up of the front ones, then of the rear ones, when they hang. Measured in the game once, with its own car physics.
-- The others' cars are made without that physics. It was only needed for these numbers, and three more cars of it in the sky kept the game's physics thread so busy that every change of speed,
-- a hit that is, had to wait up to half a second for it.
local S = {
    ["AlfaRomeoGiuliaGTA1300Junior/AlfaRomeoGiuliaGTAJunior1300"] = { 68.8, 116.3, 24.3, 67.7, -115.8, 23.5 },
    ["AlpineA110/AlpineA110"] = { 67.1, 104.2, 21.7, 66.7, -105.8, 21.5 },
    ["AudiQuattroGr4/AudiQuattroGr4"] = { 72.5, 126.4, 22.8, 75.2, -126.2, 25.1 },
    ["CitroenXsaraWRC/CitroenXsaraWRC"] = { 78.2, 128.8, 23.8, 78.3, -128.9, 26.0 },
    ["Fiat124Abarth/Fiat124Abarth"] = { 73.7, 121.8, 21.3, 73.7, -106.6, 22.7 },
    ["Fiat131Abarth/Fiat131Abarth"] = { 73.5, 144.6, 23.4, 72.0, -104.8, 23.6 },
    ["HyundaiI20NRally2/HyundaiI20NRally2"] = { 78.9, 117.8, 24.4, 78.8, -136.6, 25.3 },
    ["LanciaDeltaHFIntegraleEvo/LanciaDeltaHFIntegraleEvo"] = { 76.5, 118.1, 24.3, 76.0, -130.0, 25.3 },
    ["LanciaDeltaS4Evo2GroupS/LanciaDeltaS4Evo2GroupS"] = { 73.1, 121.4, 25.2, 73.9, -122.4, 21.4 },
    ["LanciaDeltaS4GroupB/LanciaDeltaS4GroupB"] = { 73.1, 121.4, 25.5, 73.9, -122.4, 21.0 },
    ["LanciaFulviaCoupeHF/LanciaFulviaCoupeHF"] = { 67.5, 117.9, 19.9, 68.8, -113.3, 24.1 },
    ["LanciaRally037Evo2/LanciaRally037Evo2"] = { 72.5, 120.6, 22.5, 75.2, -123.2, 24.8 },
    ["LanciaStratosHF/LanciaStratosHF"] = { 71.7, 110.4, 21.7, 76.7, -109.0, 23.4 },
    ["MiniCooperS1275/MiniCooperS1275"] = { 63.1, 102.6, 18.3, 62.1, -100.4, 19.4 },
    ["Peugeot206WRC/Peugeot206WRC"] = { 76.6, 122.9, 24.9, 76.6, -122.5, 24.7 },
    ["Peugeot208Rally4/Peugeot208Rally4"] = { 74.2, 118.3, 30.7, 75.4, -137.7, 31.3 },
    ["Peugeot306IIMaxi/Peugeot306IIMaxi"] = { 80.6, 122.0, 27.8, 79.8, -136.5, 28.1 },
    ["SkodaFabiaRSRally2/SkodaFabiaRSRally2"] = { 80.2, 124.0, 34.6, 80.0, -131.7, 35.7 },
    ["SubaruImprezaS3/SubaruImprezaS3"] = { 72.9, 126.1, 25.5, 73.1, -125.1, 27.3 },
    ["VWPoloGTIR5/VWPoloGTIR5"] = { 80.0, 120.7, 23.0, 80.3, -132.6, 24.7 },
}
local function ok(o) return o ~= nil and o:IsValid() end
local WHEELS = { "LF", "RF", "LR", "RR" }
return function(name, a) -- { x, y, z } of each wheel; a car this doesn't know (from a mod) is asked itself: how its model stands
    local s, at = S[name], {}
    for i, w in ipairs(WHEELS) do local k = i > 2 and 3 or 0; if s then at[i] = { i % 2 == 1 and s[k + 1] or -s[k + 1], s[k + 2], s[k + 3] } else local rim = a["RimMesh_" .. w]; if not ok(rim) then return end
            local t = a.SuspensionsMesh:GetSocketTransform(rim.AttachSocketName, 2).Translation; if math.abs(t.X) < 30 or math.abs(t.X) > 130 or math.abs(t.Y) < 50 or math.abs(t.Y) > 220 then return end; at[i] = { t.X, t.Y, t.Z - 6.5 } end end
    return at
end

-- The rear view mirror: a second, small and plain picture from the back of your car, mirrored, at the top of the screen.
local R = { WIDE = 400, HIGH = 100, TOP = 72, PIX = 640, PIY = 160, FOV = 62, EVERY = 0.024, TINT = 0.3 } -- EVERY: seconds between its pictures, so every other one of the game's at 60 to 80
local RL = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
-- Left out to save time, as the game does in the mirrors of a car. Not left out: dust, snow, smoke and haze, for they are what you look for there.
local LESS = { "AntiAliasing", "BSP", "Cloud", "Paper2DSprites", "TextRender", "Bloom", "EyeAdaptation", "LocalExposure", "ToneCurve", "AmbientCubemap", "DistanceFieldAO", "LightShafts", "ScreenSpaceReflections", "TexturedLightProfiles", "VolumetricFog" }
local KIND = "/Script/Engine.SceneCaptureComponent2D"
local function ok(o) return o ~= nil and o:IsValid() end
local frame, image, target, eye, of, on, broken

function R.build(make, tree, place) -- its place on the screen, unseen for now
    frame = make("Border", tree); frame:SetBrushColor({ R = 0.004, G = 0.005, B = 0.008, A = 1 }); frame:SetVisibility(1); place(-R.WIDE / 2 - 3, R.TOP - 3, R.WIDE + 6, R.HIGH + 6, frame, 0.5)
    image = make("Image", tree); image:SetRenderScale({ X = -1, Y = 1 }); image:SetColorAndOpacity({ R = R.TINT, G = R.TINT, B = R.TINT, A = 1 }); image:SetVisibility(1); place(-R.WIDE / 2, R.TOP, R.WIDE, R.HIGH, image, 0.5); on = false
end

local function open(pawn, world)
    for _, o in ipairs(FindAllOf("SceneCaptureComponent2D") or {}) do if ok(o) then
        if o:GetOwner():GetAddress() == pawn:GetAddress() then o.bCaptureEveryFrame = false; o:SetComponentTickEnabled(false) end end end -- one of ours from before the mod was loaded anew
    target = RL:CreateRenderTarget2D(world, R.PIX, R.PIY, 6, { R = 0, G = 0, B = 0, A = 1 }, false, false); image:SetBrushResourceObject(target)
    local q = math.sqrt(0.5); eye = pawn:AddComponentByClass(StaticFindObject(KIND), false, { Rotation = { X = 0, Y = 0, Z = -q, W = q }, Translation = { X = 0, Y = -150, Z = 125 }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false) -- a car looks along its Y
    eye.bCaptureOnMovement = false; eye.bCaptureEveryFrame = false; eye.TextureTarget = target; eye.FOVAngle = R.FOV; eye.CaptureSource = 3 -- with the distance where else 0 stands for "see-through"
    local cloud = StaticFindObject("/Script/Niagara.NiagaraComponent"); for _, o in ipairs(pawn:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.PrimitiveComponent"))) do o = o.get and o:get() or o; if ok(o) and not o:IsA(cloud) then eye:HideComponent(o) end end -- your car isn't in its way, but the dust behind it is seen
    local less = {}; for i, n in ipairs(LESS) do less[i] = { ShowFlagName = n, Enabled = false } end; pcall(function() eye:SetShowFlagSettings(less) end)
    eye:SetComponentTickInterval(R.EVERY); of = pawn:GetAddress()
end

local function run(yes)
    on = yes; if ok(eye) then eye.bCaptureEveryFrame = yes; eye:SetComponentTickEnabled(yes) end
    if ok(image) then image:SetVisibility(yes and 3 or 1); frame:SetVisibility(yes and 3 or 1) end
end

function R.step(pawn, world, want) -- every picture
    if broken or not want and not on then return end
    if want and not (on and ok(eye) and of == pawn:GetAddress()) then broken = true; if not ok(eye) or of ~= pawn:GetAddress() then open(pawn, world) else image:SetBrushResourceObject(target) end; run(true); broken = nil -- if this fails once, there is no mirror, but the race goes on
    elseif not want then run(false) end
end
function R.stop() pcall(run, false); frame = nil; image = nil end
return R

-- Three screens side by side are one wide picture for the game, and its edges are on the outer two. What the mod hangs on an edge belongs on the middle one.
local W = {}
function W.side(across, down) -- how much there is beside the middle screen, on each side; 0 with one screen. The widest single one is 32:9
    if across < 100 or down < 100 or across / down < 3.7 then return 0 end; return across / 3
end
-- A layer on `page` (a CanvasPanel that fills the picture), as big as the middle screen. Also gives how far from the left it begins, in the measures of the page
function W.layer(make, tree, page)
    local side = 0; pcall(function() local l, world = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"), require("UEHelpers").GetWorld(); local s, k = l:GetViewportSize(world), l:GetViewportScale(world); if k > 0.05 then side = W.side(s.X, s.Y) / k end end)
    local p = make("CanvasPanel", tree); local s = page:AddChildToCanvas(p); s:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); s:SetOffsets({ Left = side, Top = 0, Right = side, Bottom = 0 }); return p, side
end
return W

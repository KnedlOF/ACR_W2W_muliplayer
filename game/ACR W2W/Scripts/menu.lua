-- The Wheel to Wheel tile on the game's Multiplayer page, and the page behind it: host, join, rules and who is there.
-- What you press goes to cmd.txt, how things stand comes back in ui.txt; the library in the net folder does the work.
local U = require("UEHelpers"); local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"
local WHITE, GREY, DIM, DARK, RED, GREEN, AMBER = { 1, 1, 1 }, { 0.6, 0.6, 0.6 }, { 0.3, 0.3, 0.3 }, { 0.01, 0.01, 0.015 }, { 0.72, 0.01, 0.01 }, { 0.1, 0.62, 0.22 }, { 1, 0.6, 0.1 }
local TILE, ROWS, GAPS = "Wheel to Wheel", 8, { 0, 5, 10, 30, 60 }
return function(link, log, try, live)
    local menu = {}; local ui, orders = { state = "none", players = {} }, {}; local page, tile, fresh, open, enter, escape, beat, there, opened = nil, nil, 0, false, false, false, 0, false, 0
    local function ok(o) return o ~= nil and o:IsValid() end
    local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end
    local function make(class, outer) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer) end
    local function order(s) orders[#orders + 1] = s end
    local function send() -- one file at a time: the next goes when the last has been read
        if #orders == 0 then return end; local f = io.open(link .. "cmd.txt", "r"); if f then f:close(); return end
        f = io.open(link .. "cmd.tmp", "w"); if not f then return end; f:write(table.concat(orders, "\n") .. "\n"); f:close(); if os.rename(link .. "cmd.tmp", link .. "cmd.txt") then orders = {} end
    end
    local function read()
        local f = io.open(link .. "ui.txt", "r"); if not f then return end; local s = f:read("a"); f:close(); if s == ui.raw or not s:find("\nend\n$") then return end
        local n = { raw = s, players = {} }; for k, v in s:gmatch("(%w+)|([^\n]*)\n") do if k == "p" then local name, ping, stage, me = v:match("^(.-)|(%d+)|(.-)|(%d)$"); if name then n.players[#n.players + 1] = { name = name, ping = tonumber(ping), stage = stage, me = me == "1" } end else n[k] = v end end; ui = n
        if page then page.dirty = true end
    end
    local function player() local n; pcall(function() n = U.GetPlayerController().PlayerState:GetPlayerName():ToString() end); return ((n or "Player"):gsub("[|\r\n]", "")) end
    local function chosen(name) if name == TILE then open = true end end
    RegisterHook("/Script/CommonUI.CommonButtonBase:HandleButtonClicked", function(self) if there then pcall(function() local b = self:get(); if ok(tile) and b:GetFullName() == tile:GetFullName() then chosen(TILE) end end) end end)
    RegisterKeyBind(Key.RETURN, function() enter = true end); RegisterKeyBind(Key.ESCAPE, function() escape = true end)

    local function add_tile() -- in the free place under the two tiles of the Multiplayer page
        for _, l in ipairs(FindAllOf("WB_RaceLayout_EA_C") or {}) do
            local good, second = pcall(function() return l:GetFullName():find("Transient") and l.UIMenuLayoutBorder2:GetChildAt(0) end)
            if good and second and ok(second) and second.ButtonName:ToString() == "CreateLobby" then
                local overlay = l.UIMenuLayoutBorder2:GetParent():GetParent(); local b = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(l, second:GetClass(), nil); if not ok(b) then return end
                local box = make("SizeBox", l.WidgetTree); box:SetWidthOverride(532); box:SetHeightOverride(175); box:SetContent(b); local s = overlay:AddChildToOverlay(box); s:SetHorizontalAlignment(2); s:SetVerticalAlignment(1); s:SetPadding({ Left = 0, Top = 549, Right = 0, Bottom = 0 })
                b:SetButtonName(FName(TILE)); b:SetButtonText(FText(TILE)); local pic = StaticFindObject("/Game/Data/UITextures/MenuImages/MainMenu_Home/T_Wiki.T_Wiki"); if ok(pic) then b.ButtonImage:SetBrushFromTexture(pic, false) end
                b:SetNavigationRuleExplicit(2, second); second:SetNavigationRuleExplicit(3, b); tile = b; fresh = 4; log("the tile is in the menu") -- 2 up, 3 down
            end
        end
    end
    local function rest() -- a new tile starts out drawn as if chosen
        if fresh == 0 or not ok(tile) then return end; fresh = fresh - 1; if tile:IsHovered() or tile:HasKeyboardFocus() then return end
        local x = tile.TextBlock:GetParent(); while ok(x) and x:GetFName():ToString() ~= "TextBorder" do x = x:GetParent() end; if ok(x) then x:SetBrushColor({ R = 0.01, G = 0, B = 0.01, A = 0.35 }) end; tile.ButtonImage:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = 1 })
    end

    local function close() local p = page; page = nil; if not p then return end; if ok(p.all) then p.all:RemoveFromParent() end; if ok(p.menu) then p.menu:SetVisibility(4) end; if ok(tile) then tile:SetKeyboardFocus() end end
    local function build()
        local m = live("WB_MainMenu_C"); if not m then return end; local tree = m.WidgetTree; local font = StaticFindObject(FONT); local all = make("CanvasPanel", tree); local q = { m = m, menu = m.MenuContentCanvas, all = all, rows = {}, people = {}, dirty = true }
        if not ok(q.menu) then q.menu = tree.RootWidget:GetChildAt(0) end; local function full(s) s:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); s:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end
        local s = tree.RootWidget:AddChildToCanvas(all); full(s); s:SetZOrder(50); local back = make("Border", tree); back:SetBrushColor(rgb(DARK, 0.86)); full(all:AddChildToCanvas(back))
        local function put(x, y, w, h, c) local z = all:AddChildToCanvas(c); z:SetPosition({ X = x, Y = y }); z:SetSize({ X = w, Y = h }); return c end
        local function text(x, y, w, size, c, just) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just or 0); t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); t:SetVisibility(3); return put(x, y, w, size * 2, t) end
        text(100, 70, 1200, 34, WHITE):SetText(FText("WHEEL TO WHEEL")); q.head = text(100, 130, 1720, 19, { 0.75, 0.75, 0.75 }); q.said = text(100, 176, 1720, 19, AMBER); q.who = text(880, 226, 900, 17, WHITE)
        for i = 1, ROWS do
            local y = 226 + (i - 1) * 88; local r = { back = make("Border", tree), edge = make("Border", tree), b = make("Button", tree) }; put(100, y, 720, 80, r.back); put(100, y, 6, 80, r.edge); r.title = text(126, y + 7, 500, 22, WHITE); r.about = text(126, y + 45, 680, 14, GREY); r.mark = text(520, y + 18, 280, 22, WHITE, 2)
            r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(100, y, 720, 80, r.b); q.rows[i] = r
        end
        for i = 1, 4 do local y = 266 + (i - 1) * 88; local r = { back = make("Border", tree) }; r.back:SetBrushColor(rgb(DARK, 0.7)); put(880, y, 940, 80, r.back); r.name = text(906, y + 7, 600, 22, WHITE); r.about = text(906, y + 45, 880, 14, GREY); r.ping = text(1500, y + 18, 296, 19, GREY, 2); q.people[i] = r end
        q.menu:SetVisibility(1); return q
    end
    local function stage(id) return (id:gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"):gsub("(%d)(%u%l)", "%1 %2")) end
    local function to_stage() close(); order("note"); if os.time() - opened < 2 then return end; opened = os.time(); local fsm = live("FSM_MainPCClient_C"); local t = { Type = 1, Value = FName("SetupFreePractice") }; if fsm and fsm:IsValidTransition(t) then fsm:Trigger(t) else log("the menu isn't ready for it") end end
    local function wanted() -- the rows for how things stand
        local st = ui.state; local back = { "Back", "", go = close }
        if st == "off" then return { { "Host a race", "The race runs in your game. You get an invitation to send to the others", go = function() order("host|" .. player()) end }, { "Join a race", "First copy the invitation the host sent you, then press this", go = function() order("join|" .. player()) end }, back } end
        if st == "connecting" or st == "none" then return { back } end; local leave = { "Leave the race", st == "host" and "The race ends for everybody" or "", go = function() order("leave") end }
        local go = { "To the stage", st == "host" and "Everybody picks the same stage, any car" or "Pick the same stage as the host, any car", go = to_stage }; if st ~= "host" then return { go, leave, back } end
        local gap, bots, auto = tonumber(ui.gap) or 0, tonumber(ui.bots) or 0, ui.auto == "1"
        return { { "Copy the invitation", "Then paste it into a message to the others. Code " .. (ui.code or ""), go = function() order("copy") end }, go,
            { "Start by itself", "As soon as everybody is on the stage. Otherwise F9 starts it", mark = auto and "ON" or "OFF", go = function() order("auto|" .. (auto and 0 or 1)) end },
            { "Seconds between cars", "0: all together from the grid", mark = tostring(gap), go = function() local n = GAPS[1]; for i, g in ipairs(GAPS) do if g == gap then n = GAPS[i % #GAPS + 1] end end; order("gap|" .. n) end },
            { "Test drivers", "To try it alone", mark = tostring(bots), go = function() order("bots|" .. (bots + 1) % 4) end }, leave, back }
    end
    local function fill()
        if not page.dirty then return end; page.dirty = false; local st = ui.state; page.head:SetText(FText(st == "off" and "Race up to three others on one stage. One of you hosts, no server needed" or st == "connecting" and "Connecting..." or st == "none" and "The mod's network part didn't start. Unpack the whole zip into the game folder again and restart the game" or (ui.note or ""))); page.said:SetText(FText(ui.said or ""))
        local w = wanted(); page.want = w; for i, r in ipairs(page.rows) do local x = w[i]; r.look = nil; for _, k in ipairs({ "back", "title", "about", "mark" }) do r[k]:SetVisibility(x and 3 or 1) end; r.b:SetVisibility(x and 0 or 1); if x then r.title:SetText(FText(x[1])); r.about:SetText(FText(x[2])); r.mark:SetText(FText(x.mark or "")) else r.edge:SetVisibility(1) end end
        page.who:SetText(FText(#ui.players > 0 and "PLAYERS" or "")); for i, r in ipairs(page.people) do local p = ui.players[i]; for _, k in ipairs({ "back", "name", "about", "ping" }) do r[k]:SetVisibility(p and 3 or 1) end; if p then r.name:SetText(FText(p.name .. (p.me and "  (you)" or ""))); r.about:SetText(FText(p.stage ~= "" and "On " .. stage(p.stage) or "In the menu")); r.ping:SetText(FText(p.me and "" or p.ping .. " ms")) end end
        if page.state ~= st then page.state = st; page.rows[1].b:SetKeyboardFocus() end
    end
    local function watch() -- every picture: a click is short, and the colour must follow the mouse at once
        if not (ok(page.all) and ok(page.m)) then page = nil; return end; local over, keys, hit
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then if r.b:IsHovered() then over = i end; if r.b:HasKeyboardFocus() then keys = i end; if r.b:IsPressed() then hit = i end end end
        if over and over ~= page.over then page.rows[over].b:SetKeyboardFocus(); keys = over end; page.over = over; page.keys = keys or page.keys
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then local lit = i == page.keys; if r.look ~= lit then r.look = lit; r.back:SetBrushColor(rgb(lit and { 0.2, 0.012, 0.012 } or DARK, lit and 0.95 or 0.7)); r.edge:SetBrushColor(rgb(RED)); r.edge:SetVisibility(lit and 3 or 1) end end end
        if hit and not page.down and page.ready then page.down = true; page.want[hit].go(); return end; page.down = hit ~= nil; if not hit then page.ready = true end
    end
    local function rename() -- the Free Practice pages, while a race of ours is open
        for _, h in ipairs(FindAllOf("WB_HubTextImage_C") or {}) do pcall(function() if h:GetFullName():find("Transient") and h.TextBlock:GetText():ToString() == "Free Practice" then h.TextBlock:SetText(FText(TILE)) end end) end
        for _, c in ipairs({ "WB_ConfirmationButtonHub_C", "WB_CommonServiceParkButton_C" }) do for _, b in ipairs(FindAllOf(c) or {}) do pcall(function() if b:GetFullName():find("Transient") and b.ButtonText:ToString() == "Start Session" then b:SetButtonText(FText("Join the race")) end end) end end
    end
    -- every picture, but only in the menu
    function menu.step(frame) if page then try("menu page", watch) end; if frame % 6 ~= 0 then return end; beat = beat + 1
        if enter then enter = false; if not page and ok(tile) and tile:HasFocusedDescendants() then chosen(TILE) end end
        if open then open = false; escape = false; if not page then page = build() end end; if escape then escape = false; if page then close() end end
        if page and page.menu:GetVisibility() ~= 1 then close() end; if beat % 10 == 1 and not ok(tile) then add_tile() end; rest(); send(); if page or beat % 10 == 5 then read() end; if page then fill() end; if beat % 10 == 8 and (ui.state == "host" or ui.state == "guest") then rename() end
    end
    function menu.world(name) there = name:find("^MainMenu") ~= nil; page = nil; tile = nil; enter = false; escape = false; return there end
    function menu.session() return ui.state == "host" or ui.state == "guest" end
    return menu
end

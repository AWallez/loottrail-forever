local ADDON, ns = ...
local L = ns.L

-- On the world map: a button of the addon's, and the small window it shows or
-- hides: a box for each layer (Layers.lua), with its points on the map shown
-- (of the routes, those that have some there, or are on).
-- Its gear opens the Map tab (MapPane.lua), where all the settings are. Drag
-- either to move it: both keep their place (db.mapWindow: { shown, x, y, bx,
-- by, fx, fy: CampsMap.lua's }, from the map's top left corner). Both sit on the game's map, which is
-- not changed; OpenMap draws in the same window.

local WIDTH, ROW, TOP = 226, 23, 32
local BUTTON = 32
-- Over the points (Pins.lua), and low enough for a menu opened from there: the
-- game puts it 500 above its button, and its words 20 above it. Past 10000, the
-- highest there is, its background would be on its words.
local LEVEL = 9400
local ICON = ns.TAB_ICONS.map

local win, button, rows, hidden, listsTitle, routesTitle
local queued = false

local function place() -- where things go
    local db = ns.db
    db.mapWindow = type(db.mapWindow) == "table" and db.mapWindow or {}
    return db.mapWindow
end

local function box() return WorldMapFrame and WorldMapFrame.ScrollContainer end

-- Drag f with the left button: moved, its place kept under kx, ky.
local function movable(f, kx, ky, handle)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    handle = handle or f
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        GameTooltip:Hide()
        f:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local at = box()
        local x, y, bx, by = f:GetLeft(), f:GetTop(), at:GetLeft(), at:GetTop()
        if not (x and y and bx and by) then return end
        local s = at:GetEffectiveScale() / f:GetEffectiveScale()
        local p = place()
        p[kx], p[ky] = x - bx * s, y - by * s
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", at, "TOPLEFT", p[kx], p[ky])
    end)
end

local function put(f, kx, ky, point, x, y)
    local p = place()
    f:ClearAllPoints()
    if tonumber(p[kx]) and tonumber(p[ky]) then
        f:SetPoint("TOPLEFT", box(), "TOPLEFT", p[kx], p[ky])
    else
        f:SetPoint(point, box(), point, x, y)
    end
end

-- A small window on the map, w by h: CampsMap.lua's too.
local function frame(name, w, h)
    local f = CreateFrame("Frame", name, box(), "BackdropTemplate")
    f:SetSize(w, h)
    f:SetFrameLevel(LEVEL)
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.06, 0.92)
        f:SetBackdropBorderColor(0.6, 0.55, 0.45, 1)
    end
    f:EnableMouseWheel(true) -- the map under it does not zoom
    f:SetScript("OnMouseWheel", function() end)
    return f
end
ns.MapFrame = { new = frame, box = box, movable = movable, put = put }

local function rowEnter(self)
    local Y = ns.Layers
    local key = self.key
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(Y.Name(key) or "?", 1, 1, 1)
    if not Y.HasAny(key) then
        GameTooltip:AddLine(key == "follow" and L.MAP_FOLLOW_EMPTY or key == "mob" and L.MAP_MOB_EMPTY or L.MAP_LIST_EMPTY, nil, nil, nil, true)
    else
        GameTooltip:AddLine(ns.PointsText(Y.Count(key)), nil, nil, nil, true)
    end
    local alone = Y.IsOn(key) and ns.Routes.Hider(key)
    if alone then GameTooltip:AddLine(L.ROUTE_HIDES:format(alone.name), 1, 0.82, 0, true) end
    GameTooltip:AddLine(L.MAP_ROW_RIGHT, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function newRow()
    local f = CreateFrame("Button", nil, win) -- the whole line answers
    f:SetSize(WIDTH - 16, ROW)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    f.check:SetSize(22, 22)
    f.check:SetPoint("LEFT", f, "LEFT", 2, 0)
    if f.check.Text then f.check.Text:SetText("") end
    f.count = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.count:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.count:SetTextColor(0.65, 0.65, 0.65)
    f.label = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.label:SetPoint("LEFT", f, "LEFT", 28, 0)
    f.label:SetPoint("RIGHT", f.count, "LEFT", -6, 0)
    f.label:SetJustifyH("LEFT")
    f.label:SetWordWrap(false)
    local function click(_, mouse)
        GameTooltip:Hide()
        if mouse == "RightButton" then
            ns.OpenMapPane(f.key)
        elseif ns.db.mapHide and ns.Layers.IsOn(f.key) then
            ns.Layers.Hide(false) -- ticked, but hidden with the others: back
        elseif f.empty then
            ns.SetCheckState(f.check, false) -- nothing to show: its tooltip says what to add
        else
            ns.Layers.SetOn(f.key, not ns.Layers.IsOn(f.key))
        end
    end
    f:SetScript("OnClick", click)
    f.check:SetScript("OnClick", function() click(f, "LeftButton") end)
    f:SetScript("OnEnter", rowEnter)
    f.check:SetScript("OnEnter", function() rowEnter(f) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SetHover(f)
    f.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

-- The kinds of a skill the character lacks stay in the Map tab, unless ticked.
local SKILLED = { fish = true, pick = true, skin = true }
local function useful(key)
    local Y = ns.Layers
    if Y.Route(key) then return Y.IsOn(key) or Y.Count(key) > 0 end
    return not SKILLED[key] or ns.Layers.IsOn(key) or (ns.SkillRank(key) or 0) > 0
end

local function fill()
    if not (win and win:IsVisible()) then return end
    local Y = ns.Layers
    local y, n = TOP, 0
    local titled = {}
    listsTitle:Hide()
    routesTitle:Hide()
    hidden:SetShown(ns.db.mapHide == true)
    if ns.db.mapHide then y = y + ROW + 2 end
    local keys = {}
    for _, key in ipairs(Y.Keys()) do if useful(key) then keys[#keys + 1] = key end end
    for _, key in ipairs(keys) do
        local title = Y.List(key) and listsTitle or Y.Route(key) and routesTitle or nil
        if title and not titled[title] then
            titled[title] = true
            y = y + 6
            title:ClearAllPoints()
            title:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -y)
            title:Show()
            y = y + 17
        end
        n = n + 1
        local f = rows[n]
        if not f then
            f = newRow()
            rows[n] = f
        end
        f.key = key
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", win, "TOPLEFT", 8, -y)
        local on = Y.IsOn(key)
        f.empty = not Y.HasAny(key)
        f.label:SetText(Y.Name(key))
        f.count:SetText(f.empty and "" or Y.GOODS[key] and not ns.Search.IsIndexed() and "..." or tostring(Y.Count(key)))
        local lit = on and not f.empty
        -- a route shown alone hides the others; the key hides them all
        local seen = lit and not ns.db.mapHide and not ns.Routes.Hider(key)
        f.label:SetTextColor(seen and 1 or 0.7, seen and 1 or 0.7, seen and 1 or 0.7)
        ns.SetCheckState(f.check, lit)
        f.check:SetAlpha((f.empty or lit and not seen) and 0.45 or 1)
        f:Show()
        y = y + ROW
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    win:SetHeight(y + 10)
end

local function fillSoon()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        fill()
    end)
end

local function dressButton()
    if button then button.on:SetShown(place().shown == true) end
end

local function toggle()
    local p = place()
    p.shown = not p.shown or nil
    win:SetShown(p.shown == true)
    dressButton()
    fill()
end

local function build()
    local at = box()
    if win or not at then return end
    rows = {}
    win = frame("LootTrailForeverMapWindow", WIDTH, 100)
    movable(win, "x", "y")
    put(win, "x", "y", "BOTTOMLEFT", 14, 14)
    local title = win:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -11)
    title:SetText("LootTrail")
    listsTitle = win:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    listsTitle:SetText(L.NAV_MY_LISTS)
    routesTitle = win:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    routesTitle:SetText(L.NAV_MY_ROUTES)
    -- while everything is hidden: it says so, and a click brings it back
    hidden = CreateFrame("Button", nil, win)
    hidden:SetSize(WIDTH - 16, ROW)
    hidden:SetPoint("TOPLEFT", win, "TOPLEFT", 8, -TOP)
    hidden.text = hidden:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hidden.text:SetPoint("LEFT", hidden, "LEFT", 6, 0)
    hidden.text:SetPoint("RIGHT", hidden, "RIGHT", -6, 0)
    hidden.text:SetJustifyH("LEFT")
    hidden.text:SetWordWrap(false)
    hidden.text:SetText(L.MAP_HIDDEN_ROW)
    hidden:SetScript("OnClick", function() ns.Layers.Hide(false) end)
    ns.SetHover(hidden)
    hidden:Hide()
    win.close = ns.CreateClose(win, 20, -6, -7, toggle)
    win.gear = CreateFrame("Button", nil, win)
    win.gear:SetSize(16, 16)
    win.gear:SetPoint("RIGHT", win.close, "LEFT", -5, 0)
    win.gear.icon = win.gear:CreateTexture(nil, "ARTWORK")
    win.gear.icon:SetAllPoints()
    win.gear.glow = win.gear:CreateTexture(nil, "HIGHLIGHT")
    win.gear.glow:SetAllPoints()
    win.gear.glow:SetBlendMode("ADD")
    win.gear.glow:SetAlpha(0.5)
    for _, t in ipairs({ win.gear.icon, win.gear.glow }) do -- as on the farm windows
        if not ns.SetAtlas(t, "QuestLog-icon-setting") then t:SetTexture("Interface\\Buttons\\UI-OptionsButton") end
    end
    win.gear:SetScript("OnClick", function()
        GameTooltip:Hide()
        ns.OpenMapPane()
    end)
    win.gear:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.MAP_GEAR, 1, 1, 1)
        GameTooltip:AddLine(L.MAP_GEAR_TIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    win.gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win:SetShown(place().shown == true)
    win:SetScript("OnShow", fillSoon)

    -- the button on the map: under the game's own, in its top right corner
    button = CreateFrame("Button", "LootTrailForeverMapButton", at)
    button:SetSize(BUTTON, BUTTON)
    button:SetFrameLevel(LEVEL)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.back = button:CreateTexture(nil, "BACKGROUND")
    button.back:SetAllPoints()
    button.back:SetColorTexture(0, 0, 0, 0.75)
    button.on = button:CreateTexture(nil, "BORDER") -- the window is there: a gold edge
    button.on:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.on:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    button.on:SetColorTexture(1, 0.82, 0, 1)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    button.icon:SetTexture(ICON)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.hl = button:CreateTexture(nil, "HIGHLIGHT")
    button.hl:SetAllPoints(button.icon)
    button.hl:SetColorTexture(1, 1, 1, 0.2)
    movable(button, "bx", "by")
    put(button, "bx", "by", "TOPRIGHT", -6, -44)
    button:SetScript("OnClick", function(_, mouse)
        GameTooltip:Hide()
        if mouse == "RightButton" then ns.OpenMapPane() else toggle() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(ns.TITLE or "LootTrail Forever", 1, 1, 1)
        GameTooltip:AddLine(L.MAP_BUTTON_TIP, nil, nil, nil, true)
        GameTooltip:AddLine(L.MAP_BUTTON_HOW, 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    dressButton()
    ns.UpdateMapButton()
end

-- The settings saved: the button on the map, or none (its window then goes too).
function ns.UpdateMapButton()
    if not button then return end
    local show = ns.db.mapButton ~= false
    button:SetShown(show)
    win:SetShown(show and place().shown == true)
end

ns.OnWindowsBack(function()
    local p = place()
    p.x, p.y, p.bx, p.by = nil, nil, nil, nil
    if not win then return end
    put(win, "x", "y", "BOTTOMLEFT", 14, 14)
    put(button, "bx", "by", "TOPRIGHT", -6, -44)
end)

-- The addon's language changed (Settings.lua): its words again.
function ns.RenameMapWindow()
    if listsTitle then
        hidden.text:SetText(L.MAP_HIDDEN_ROW)
        listsTitle:SetText(L.NAV_MY_LISTS)
        routesTitle:SetText(L.NAV_MY_ROUTES)
    end
    fillSoon()
end

ns.Layers.OnChange(fillSoon)

local events = ns.Guard(CreateFrame("Frame"), "MapWindow.lua")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    local wm = WorldMapFrame
    if not (wm and wm.HookScript) then return end
    local function moved()
        if not win then build() end
        fillSoon()
        if ns.MapShownChanged then ns.MapShownChanged() end
    end
    wm:HookScript("OnShow", ns.Safe(moved, "MapWindow.lua"))
    wm:HookScript("OnHide", ns.Safe(function() if ns.MapShownChanged then ns.MapShownChanged() end end, "MapWindow.lua"))
    if wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", ns.Safe(moved, "MapWindow.lua")) end
end)

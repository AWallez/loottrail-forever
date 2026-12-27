local ADDON, ns = ...
local L = ns.L

-- A farm route's two small windows (Routes.lua): the one there while it is
-- recorded, with what is noted, Pause and Finish; the one of its text, to
-- copy or to paste. Both can be moved; the first keeps its place
-- (db.routeWindow: { x, y }, from the screen's top left corner).

local R = ns.Routes
local DOT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Dot"

-- ---------------------------------------------------------------------------
-- While recording
-- ---------------------------------------------------------------------------

local WIDTH, HEIGHT, LAPS_H = 280, 116, 15 -- one line more once he went round
local win

local function words(f, font, y, grey)
    local t = f:CreateFontString(nil, "ARTWORK", font)
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
    t:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    if grey then t:SetTextColor(grey, grey, grey) end
    return t
end

local function button(parent, width, fn)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetScript("OnClick", fn)
    return b
end

-- The gear's menu: what is noted, and the route's page to take things off it.
local function keepMenu(self)
    GameTooltip:Hide()
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle(L.ROUTE_KEEP)
        for _, k in ipairs(R.KINDS) do
            root:CreateCheckbox(R.KindName(k), function()
                local r = R.Recording()
                return r ~= nil and R.Notes(r, k)
            end, function()
                local r = R.Recording()
                if r then R.SetNotes(r.key, k, not R.Notes(r, k)) end
            end)
        end
        root:CreateDivider()
        root:CreateButton(L.ROUTE_PAGE, function()
            local r = R.Recording()
            if r then ns.OpenMapPane("r:" .. r.key) end
        end)
    end)
end

-- A small window over the interface, the map too; it can be moved.
local function panel(name, w, h)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetFrameStrata("DIALOG") -- as the farm windows
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.06, 0.92)
        f:SetBackdropBorderColor(0.6, 0.55, 0.45, 1)
    end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    return f
end

-- Back on the last correction, or forward again (redo): with words when it is
-- wide, else its arrow. key(): the route's; before(), after(step): around it.
local function stepButton(parent, width, redo, key, before, after)
    local b = button(parent, width or 24, function()
        GameTooltip:Hide()
        local k = key()
        if before then before() end
        local step = k and (redo and R.Redo or R.Undo)(k)
        if after then after(step) end
    end)
    if width then
        b:SetText(redo and L.ROUTE_REDO or L.ROUTE_UNDO)
    else
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetSize(14, 14)
        b.icon:SetPoint("CENTER", 0, 0)
        local a = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-icon-undo")
        a = a and a.file and a.leftTexCoord and a or { file = "Interface\\PaperDollInfoFrame\\UI-GearManager-Undo",
            leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
        local l, r = a.leftTexCoord, a.rightTexCoord
        if redo then l, r = r, l end -- the same arrow, the other way
        b.icon:SetTexture(a.file)
        b.icon:SetTexCoord(l, r, a.topTexCoord, a.bottomTexCoord)
    end
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    b:SetScript("OnEnter", function(self)
        local k = key()
        local what = k and (redo and R.RedoText or R.UndoText)(k)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(redo and L.ROUTE_REDO or L.ROUTE_UNDO, 1, 1, 1)
        if what then
            GameTooltip:AddLine(redo and L.ROUTE_REDO_TIP or L.ROUTE_UNDO_TIP, nil, nil, nil, true)
            GameTooltip:AddLine(what, 1, 1, 1, true)
        else
            GameTooltip:AddLine(redo and L.ROUTE_REDO_NONE or L.ROUTE_UNDO_NONE, nil, nil, nil, true)
        end
        GameTooltip:AddLine(L.ROUTE_UNDO_KEPT, 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.Refresh = function()
        local k = key()
        local on = k ~= nil and (redo and R.RedoText or R.UndoText)(k) ~= nil
        b:SetEnabled(on)
        if b.icon then
            b.icon:SetDesaturated(not on)
            b.icon:SetAlpha(on and 1 or 0.4)
        end
    end
    return b
end
ns.RoutePanel = { frame = panel, words = words, button = button, step = stepButton } -- RouteFix.lua's too

local START_X, START_Y = 24, -140 -- from the screen's top left corner
ns.OnWindowsBack(function()
    ns.db.routeWindow = nil
    if not win then return end
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", START_X, START_Y)
end)

local function build()
    win = panel("LootTrailForeverRouteWindow", WIDTH, HEIGHT)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y, top = self:GetLeft(), self:GetTop(), UIParent:GetTop()
        if not (x and y and top) then return end
        ns.db.routeWindow = { x = x, y = y - top }
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y - top)
    end)
    local at = type(ns.db.routeWindow) == "table" and ns.db.routeWindow or {}
    win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", tonumber(at.x) or START_X, tonumber(at.y) or START_Y)
    win.dot = win:CreateTexture(nil, "ARTWORK")
    win.dot:SetSize(12, 12)
    win.dot:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -13)
    win.dot:SetTexture(DOT)
    win.title = words(win, "GameFontNormal", -12)
    win.title:SetPoint("TOPLEFT", win, "TOPLEFT", 32, -12)
    win.title:SetPoint("RIGHT", win, "RIGHT", -34, 0)
    win.gear = CreateFrame("Button", nil, win)
    win.gear:SetSize(16, 16)
    win.gear:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -11)
    win.gear.icon = win.gear:CreateTexture(nil, "ARTWORK")
    win.gear.icon:SetAllPoints()
    win.gear.glow = win.gear:CreateTexture(nil, "HIGHLIGHT")
    win.gear.glow:SetAllPoints()
    win.gear.glow:SetBlendMode("ADD")
    win.gear.glow:SetAlpha(0.5)
    for _, t in ipairs({ win.gear.icon, win.gear.glow }) do -- as on the farm windows
        if not ns.SetAtlas(t, "QuestLog-icon-setting") then t:SetTexture("Interface\\Buttons\\UI-OptionsButton") end
    end
    win.gear:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.ROUTE_KEEP, 1, 1, 1)
        GameTooltip:AddLine(L.ROUTE_GEAR_TIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    win.gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.gear:SetScript("OnClick", keepMenu)
    win.name = words(win, "GameFontHighlight", -32)
    win.facts = words(win, "GameFontHighlightSmall", -50, 0.8)
    win.laps = words(win, "GameFontNormalSmall", -65)
    win.last = words(win, "GameFontHighlightSmall", -65, 0.62)
    win.pause = button(win, 82, function()
        local _, paused = R.Recording()
        R.Pause(not paused)
    end)
    win.pause:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 11)
    win.fix = button(win, 82, function()
        GameTooltip:Hide()
        ns.ShowRouteFix()
    end)
    win.fix:SetPoint("BOTTOM", win, "BOTTOM", 0, 11)
    win.fix:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.ROUTE_FIX, 1, 1, 1)
        GameTooltip:AddLine(L.ROUTE_FIX_TIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    win.fix:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.stop = button(win, 82, function() R.Finish() end)
    win.stop:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 11)
end

local function refresh()
    local r, paused = R.Recording()
    if not r then
        if win then win:Hide() end
        return
    end
    if not win then build() end
    win.dot:SetVertexColor(paused and 0.6 or 1, paused and 0.6 or 0.2, paused and 0.6 or 0.2)
    win.title:SetText(paused and L.ROUTE_PAUSED or L.ROUTE_RECORDING)
    win.name:SetText(r.name)
    win.facts:SetText(R.PointsText(#r.pts) .. " · " .. R.WayText(r)
        .. (r.laps and "" or " · " .. R.TimeText(math.floor(r.time))))
    -- gone round: this lap's time beside the usual one, not all of it
    local laps = R.LapsText(r)
    if laps and R.lap then
        laps = L.ROUTE_LAP_NOW:format(R.lap.n, R.TimeText(math.floor(r.time - R.lap.from)), R.TimeText(r.laps.time))
    end
    win.laps:SetText(laps or "")
    win.last:SetPoint("TOPLEFT", win, "TOPLEFT", 14, laps and -65 - LAPS_H or -65)
    win:SetHeight(laps and HEIGHT + LAPS_H or HEIGHT)
    local latest = R.latest
    local name = latest and ns.SubjectName(latest)
    win.last:SetText(paused and L.ROUTE_PAUSED_SUB or R.noPlace and L.ROUTE_NO_PLACE
        or name and L.ROUTE_LAST:format(name) or L.ROUTE_WAITING)
    win.pause:SetText(paused and L.ROUTE_GO_ON or L.ROUTE_PAUSE)
    win.stop:SetText(L.ROUTE_FINISH)
    win.fix:SetText(L.ROUTE_FIX)
    win.fix:SetEnabled(R.BackMax() >= 1)
    win:Show()
end
R.OnRecord(refresh)

-- ---------------------------------------------------------------------------
-- Its text: to copy, or to paste
-- ---------------------------------------------------------------------------

local TEXT_W, TEXT_H, MARGIN = 470, 304, 24
local box

local function shut() box:Hide() end

local function buildBox()
    box = CreateFrame("Frame", "LootTrailForeverRouteText", UIParent)
    box:SetSize(TEXT_W, TEXT_H)
    box:SetPoint("CENTER")
    box:SetFrameStrata("DIALOG")
    box:SetToplevel(true)
    box:SetClampedToScreen(true)
    box:SetMovable(true)
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", function(self) self:StartMoving() end)
    box:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    box:Hide()
    if UISpecialFrames then tinsert(UISpecialFrames, "LootTrailForeverRouteText") end -- Escape closes it
    local chrome = ns.CreateWithTemplate("Frame", box, { "SettingsFrameTemplate", "ButtonFrameTemplate", "BasicFrameTemplateWithInset" })
    chrome:SetAllPoints(box)
    local back = box:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
    back:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 8)
    back:SetColorTexture(0.05, 0.05, 0.06, 0.96)
    box.SetTitle = function(_, text)
        local t = chrome.NineSlice and chrome.NineSlice.Text
        if t then t:SetText(text) elseif chrome.SetTitle then chrome:SetTitle(text) end
    end
    local ui = CreateFrame("Frame", nil, box)
    ui:SetAllPoints(box)
    ui:SetFrameLevel(box:GetFrameLevel() + 20)
    local close = chrome.ClosePanelButton or chrome.CloseButton
    if close then close:SetScript("OnClick", shut) end

    local function line(font, grey)
        local t = ui:CreateFontString(nil, "ARTWORK", font)
        t:SetJustifyH("LEFT")
        t:SetWidth(TEXT_W - MARGIN * 2 - 4)
        if grey then t:SetTextColor(grey, grey, grey) end
        return t
    end
    box.name = line("GameFontNormalLarge")
    box.name:SetWordWrap(false)
    box.sub = line("GameFontHighlightSmall", 0.75)
    box.what = line("GameFontHighlightSmall", 0.62)
    box.how = line("GameFontHighlight", 0.9)

    local field = CreateFrame("Frame", nil, ui, "BackdropTemplate")
    box.field = field
    if field.SetBackdrop then
        field:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        field:SetBackdropColor(0, 0, 0, 0.6)
        field:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    end
    local scroll = ns.NewScrollFrame(field, "LootTrailForeverRouteTextScroll", 28)
    scroll:SetPoint("TOPLEFT", field, "TOPLEFT", 10, -8)
    scroll:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -24, 8)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetJustifyH("LEFT")
    edit:SetWidth(TEXT_W - MARGIN * 2 - 36)
    edit:SetScript("OnEscapePressed", shut)
    scroll:SetScrollChild(edit)
    box.edit, box.scroll = edit, scroll
    field:EnableMouse(true)
    field:SetScript("OnMouseDown", function()
        edit:SetFocus()
        if box.text then edit:HighlightText() end
    end)
    edit:SetScript("OnTextChanged", function(self, typed)
        if box.text then
            -- to copy: whatever is typed, the text stays, chosen
            if typed and self:GetText() ~= box.text then
                self:SetText(box.text)
                self:HighlightText()
            end
        elseif box.Read then
            box.Read(self:GetText())
        end
    end)
    edit:SetScript("OnEditFocusGained", function(self) if box.text then self:HighlightText() end end)

    box.yes = button(ui, 156, function() if box.act then box.act() end end)
    box.yes:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", MARGIN, 20)
    box.mix = button(ui, 166, function() if box.act then box.act(true) end end)
    box.mix:SetPoint("LEFT", box.yes, "RIGHT", 6, 0)
    box.no = button(ui, 88, shut)
    box.no:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -MARGIN, 20)
    box:SetScript("OnHide", function() edit:ClearFocus() end)
end

local function put(t, y)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", box, "TOPLEFT", MARGIN + 2, y)
end
local function putField(y, h)
    box.field:ClearAllPoints()
    box.field:SetPoint("TOPLEFT", box, "TOPLEFT", MARGIN, y)
    box.field:SetPoint("TOPRIGHT", box, "TOPRIGHT", -MARGIN, y)
    box.field:SetHeight(h)
end

-- The route's text, chosen at once: Ctrl+C is enough.
function ns.ShowRouteText(key)
    local r = R.Get(key)
    if not r then return end
    local text, why = R.Encode(key)
    if not text then
        ns.Print(why or L.ROUTE_BAD)
        return
    end
    if not box then buildBox() end
    box.text, box.Read, box.act = text, nil, nil
    box:SetTitle(L.ROUTE_EXPORT_TITLE)
    put(box.name, -38)
    put(box.sub, -60)
    putField(-82, 122)
    put(box.how, -214)
    box.name:SetText(r.name)
    box.sub:SetText(L.ROUTE_EXPORT_SUB:format(R.PointsText(#r.pts)))
    box.how:SetText(L.ROUTE_EXPORT_HOW)
    box.what:SetText("")
    box.yes:Hide()
    box.mix:Hide()
    box.no:SetText(L.ROUTE_CLOSE)
    box:Show()
    box:Raise()
    box.edit:SetText(text)
    box.scroll:SetVerticalScroll(0)
    box.edit:SetFocus()
    box.edit:HighlightText()
end

-- A text to paste: what it holds is told before it is kept.
function ns.ShowRouteImport()
    if not box then buildBox() end
    box.text = nil
    local route
    box.act = function(mix)
        if not route then return end
        local key = R.Add(route)
        shut()
        if not key then return end
        ns.OpenMapPane("r:" .. key)
        if mix then ns.ShowRouteMix(R.Partner(key), key) end
    end
    box.Read = function(text)
        local why
        route, why = R.Decode(text)
        box.yes:SetEnabled(route ~= nil)
        box.mix:SetEnabled(route ~= nil)
        box.name:SetText(route and route.name or "")
        if route then
            local _, zone = R.Zone(route)
            box.sub:SetTextColor(0.75, 0.75, 0.75)
            box.sub:SetText((zone and zone .. " · " or "") .. R.PointsText(#route.pts) .. " · " .. R.WayText(route))
            local what, laps = R.WhatText(route), R.LapsText(route)
            box.what:SetText(what .. (laps and (what ~= "" and " · " or "") .. laps or ""))
        else
            box.sub:SetTextColor(1, 0.45, 0.35)
            box.sub:SetText(why or "")
            box.what:SetText("")
        end
    end
    box:SetTitle(L.ROUTE_IMPORT_TITLE)
    put(box.how, -40)
    putField(-62, 106)
    put(box.name, -180)
    put(box.sub, -202)
    put(box.what, -218)
    box.how:SetText(L.ROUTE_IMPORT_HOW)
    box.yes:SetText(L.ROUTE_ADD)
    box.yes:Show()
    box.mix:SetText(L.ROUTE_ADD_MIX)
    local others = 0 -- something to merge it with
    for _, r in ipairs(R.List()) do if R.Recording() ~= r then others = others + 1 end end
    box.mix:SetShown(others > 0)
    box.no:SetText(CANCEL or L.ROUTE_CLOSE)
    box:Show()
    box:Raise()
    box.edit:SetText("")
    box.Read("")
    box.edit:SetFocus()
end

local ADDON, ns = ...
local L = ns.L

-- The Map tab: what the maps show, layer by layer (Layers.lua). The left
-- column has a box for each, the kinds then the player's lists and his farm
-- routes; the page has all the settings of the one chosen there:
--   a list: what it puts on the maps, a line each with its box, its number
--     of points on the map shown and its color; the ways its items are had
--     by; its points' look;
--   a route (Routes.lua): what was noted on it, its way, its look;
--   a kind: its detail to tick (the sorts of chests, each vein, herb and
--     pool, each lockbox, skin and cloth, the rares and the other creatures of
--     the map shown), the levels asked for, the look.
-- A box acts at once: the points on the maps say what it did. The small
-- window on the world map (MapWindow.lua) has the left column's boxes alone.

local BIG_H, SMALL_H = 44, 28    -- a line's height: two lines of text, or one
local BOX_H, COL_MIN = 24, 120   -- the boxes in columns
local TWO_FROM = 620             -- as wide as that: the small lines in two columns
local FOUND_MAX = 40             -- creatures found elsewhere, at most

local CHEST_ICONS = { locked = "Interface\\Icons\\INV_Misc_Key_03", chest = nil, other = "Interface\\Icons\\INV_Crate_01",
    quest = "Interface\\Icons\\INV_Misc_Note_01" }
local WAY_NAMES = { corpse = "GROUP_CORPSE", pickpocket = "GROUP_PICKPOCKET", skinning = "GROUP_SKINNING",
    chest = "MAP_KIND_CHEST", mining = "MAP_KIND_MINING", herb = "MAP_KIND_HERB", fishing = "MAP_WAY_FISHING",
    vendor = "MAP_WAY_VENDOR" }
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local GetItemIconByID = C_Item and C_Item.GetItemIconByID
local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID

local function points(n)
    return n == 0 and L.MAP_POINTS0 or n == 1 and L.MAP_POINTS1 or L.MAP_POINTS:format(n)
end
-- How many points, on which map: "372 points (Wetlands)".
function ns.PointsText(n)
    local _, name = ns.Layers.Map()
    return name and (points(n) .. " (" .. name .. ")") or points(n)
end

-- The Map tab on a layer (a kind, "l:<list key>" or "r:<route key>").
function ns.OpenMapPane(key)
    ns.ShowMain("map", function() if ns.MapSelect and key then ns.MapSelect(key) end end)
end

-- ---------------------------------------------------------------------------
-- A color to choose: ten of them, or any with the game's own picker
-- ---------------------------------------------------------------------------

local picker
-- fn(color): a number of Layers.PALETTE, or "rrggbb".
function ns.PickColor(owner, current, fn)
    local Y = ns.Layers
    if not picker then
        picker = CreateFrame("Frame", "LootTrailForeverColors", UIParent, "BackdropTemplate")
        picker:SetFrameStrata("FULLSCREEN_DIALOG")
        picker:SetClampedToScreen(true)
        picker:EnableMouse(true)
        if picker.SetBackdrop then
            picker:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            picker:SetBackdropColor(0.05, 0.05, 0.06, 0.96)
            picker:SetBackdropBorderColor(0.6, 0.55, 0.45, 1)
        end
        picker.dots = {}
        for i = 1, #Y.PALETTE do
            local b = CreateFrame("Button", nil, picker)
            b:SetSize(24, 24)
            b:SetPoint("TOPLEFT", picker, "TOPLEFT", 10 + ((i - 1) % 5) * 28, -10 - math.floor((i - 1) / 5) * 28)
            b.on = b:CreateTexture(nil, "BACKGROUND")
            b.on:SetAllPoints()
            ns.SetBand(b.on, 1, 0.82, 0, 0.45)
            ns.SetHover(b, 0.15, 0, 1, 1, 1)
            b.dot = b:CreateTexture(nil, "ARTWORK")
            b.dot:SetSize(16, 16)
            b.dot:SetPoint("CENTER")
            b.dot:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\Dot")
            b.dot:SetVertexColor(Y.RGB(i))
            b:SetScript("OnClick", function()
                picker:Hide()
                picker.fn(i)
            end)
            picker.dots[i] = b
        end
        picker.other = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
        picker.other:SetText(L.MAP_COLOR_OTHER)
        picker.other:SetSize(136, 22)
        picker.other:SetPoint("BOTTOM", picker, "BOTTOM", 0, 10)
        picker:SetSize(156, 10 + 56 + 6 + 22 + 12)
        picker.other:SetScript("OnClick", function()
            picker:Hide()
            local cp, done, before = ColorPickerFrame, picker.fn, picker.current
            if not (cp and cp.SetupColorPickerAndShow) then return end
            local r, g, b = Y.RGB(before)
            cp:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
                swatchFunc = function()
                    local nr, ng, nb = cp:GetColorRGB()
                    done(("%02x%02x%02x"):format(math.floor(nr * 255 + 0.5), math.floor(ng * 255 + 0.5), math.floor(nb * 255 + 0.5)))
                end,
                cancelFunc = function() done(before) end })
        end)
        -- a click anywhere else closes it
        pcall(picker.RegisterEvent, picker, "GLOBAL_MOUSE_DOWN")
        picker:SetScript("OnEvent", function(self)
            if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then self:Hide() end
        end)
        picker:Hide()
    end
    if picker:IsShown() and picker.owner == owner then
        picker:Hide()
        return
    end
    picker.fn, picker.owner, picker.current = fn, owner, current
    for i, b in ipairs(picker.dots) do b.on:SetShown(current == i) end
    picker:ClearAllPoints()
    picker:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 4, -2)
    picker:Show()
    return picker
end

-- ---------------------------------------------------------------------------
-- The pane
-- ---------------------------------------------------------------------------

function ns.BuildMapPane(pane)
    local W, Y = ns.Wish, ns.Layers
    local current, query = "chest", ""
    local adding, add, addBox, addBtn, addWords, setAdding = false, nil, nil, nil, nil, nil
    local recBtn, mixBtn, giveBtn, routeWords, undoBtn, redoBtn -- on a route's page
    local folded = {}
    local queued = false
    local show, refreshSoon

    local header = ns.CreatePageHeader(pane)
    header:SetTitle(L.TAB_MAP)

    -- on a list's page: what to put in it
    local bar = CreateFrame("Frame", nil, pane)
    bar:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 6))
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -(ns.PAGE_HEADER_H + 6))
    bar:SetHeight(26)

    local inset = ns.NewInset(pane)
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    local scroll = ns.NewScrollFrame(inset, "LootTrailForeverMapScroll", 44)
    scroll:SetPoint("TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local width, y = 480, 0
    local heads, lines, boxes, notes = {}, {}, {}, {}
    local nLines, nBoxes, nNotes = 0, 0, 0

    local function tipEnter(self)
        if not self.fillTip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        self.fillTip(self)
        GameTooltip:Show()
    end
    local function tipLeave() GameTooltip:Hide() end
    local function tip(title, text)
        return function()
            GameTooltip:AddLine(title, 1, 1, 1)
            if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        end
    end

    -- A family's title. o: { state, set(on), tip, right, onRight(owner),
    -- rightTip, push = { text, fn, tip }: a button }.
    -- Returns true when it is open.
    local function head(key, text, o)
        local h = heads[key]
        if not h then
            h = ns.NewFamilyHead(content, tipEnter, tipLeave)
            h.plain = h:CreateFontString(nil, "ARTWORK", "GameFontNormal") -- a title without a box
            h.plain:SetPoint("LEFT", h, "LEFT", 8, 0)
            h.right = CreateFrame("Button", nil, h)
            h.right:SetHeight(ns.FAMILY_H)
            h.right:SetPoint("RIGHT", h.mark, "LEFT", -8, 0)
            h.right.text = h.right:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            h.right.text:SetPoint("RIGHT", h.right, "RIGHT", 0, 0)
            h.right.arrow = h.right:CreateTexture(nil, "ARTWORK")
            h.right.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
            h.right.arrow:SetSize(12, 12)
            h.right.arrow:SetPoint("RIGHT", h.right, "RIGHT", 0, -3)
            h.right:SetScript("OnEnter", function(self)
                if self.act then self.text:SetTextColor(1, 1, 1) end
                tipEnter(self)
            end)
            h.right:SetScript("OnLeave", function(self)
                self.text:SetTextColor(0.7, 0.7, 0.7)
                tipLeave()
            end)
            h.right:SetScript("OnClick", function(self) if self.act then self.act(self) end end)
            heads[key] = h
        end
        h.used = true
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        h:SetWidth(width)
        h.check:SetShown(o.set ~= nil)
        h.plain:SetShown(o.set == nil)
        h.plain:SetText(text)
        h.state = o.state
        if o.set then
            h.check.label:SetText(text)
            h.check:SetHitRectInsets(0, -((h.check.label:GetStringWidth() or 0) + 6), 0, 0)
            ns.SetCheckState(h.check, o.state)
            h.check:SetScript("OnClick", function() o.set(h.state ~= "all") end)
            h.check.fillTip = function()
                GameTooltip:AddLine(text, 1, 1, 1)
                if o.tip then GameTooltip:AddLine(o.tip, nil, nil, nil, true) end
                GameTooltip:AddLine(L.LIST_HEAD_TIP, 0.6, 0.6, 0.6, true)
            end
        end
        local r = h.right
        r:SetShown(o.right ~= nil)
        r.text:SetText(o.right or "")
        r.text:SetTextColor(0.7, 0.7, 0.7)
        r.act = o.onRight
        local menu = o.onRight ~= nil and not o.rightNow -- rightNow: it acts, no menu opens
        r.arrow:SetShown(menu)
        r.text:SetPoint("RIGHT", r, "RIGHT", menu and -16 or 0, 0)
        r:SetWidth((r.text:GetStringWidth() or 0) + (menu and 18 or 2))
        r:EnableMouse(o.rightTip ~= nil)
        r.fillTip = o.rightTip and tip(o.right, o.rightTip) or nil
        if h.push then h.push:Hide() end
        if o.push then
            local b = h.push
            if not b then
                b = CreateFrame("Button", nil, h, "UIPanelButtonTemplate")
                b:SetPoint("RIGHT", h.mark, "LEFT", -8, 0)
                b:SetScript("OnEnter", tipEnter)
                b:SetScript("OnLeave", tipLeave)
                b:SetScript("OnClick", function(self)
                    GameTooltip:Hide()
                    self.act()
                end)
                h.push = b
            end
            b:SetText(o.push.text)
            b:SetSize((b:GetFontString():GetStringWidth() or 0) + 24, 20)
            b.act, b.fillTip = o.push.fn, tip(o.push.text, o.push.tip)
            b:Show()
        end
        local closed = folded[key] == true and query == ""
        ns.SetFamilyFold(h, closed, function()
            folded[key] = not closed or nil
            show(true)
        end)
        h:Show()
        y = y + ns.FAMILY_H + 4
        return not closed
    end

    local function note(text)
        nNotes = nNotes + 1
        local n = notes[nNotes]
        if not n then
            n = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            n:SetJustifyH("LEFT")
            n:SetTextColor(0.7, 0.7, 0.7)
            notes[nNotes] = n
        end
        n:ClearAllPoints()
        n:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(y + 4))
        n:SetWidth(width - 16)
        n:SetText(text)
        n:Show()
        y = y + (n:GetStringHeight() or 12) + 16
    end

    -- ---- a line: a box, a picture, a name, what it is, its points, its color

    local function newLine()
        local row = CreateFrame("Button", nil, content)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()
        ns.SetBand(row.bg)
        row.check = ns.CreateCheck(row, "")
        row.check:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.check:SetScript("OnClick", function(self) row.d.set(self:GetChecked() and true or false) end)
        row.check:SetScript("OnEnter", function() row.enter(row) end)
        row.check:SetScript("OnLeave", tipLeave)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.border = row:CreateTexture(nil, "OVERLAY")
        row.name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.sub:SetJustifyH("LEFT")
        row.sub:SetWordWrap(false)
        row.sub:SetTextColor(0.63, 0.63, 0.63)
        row.count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.count:SetJustifyH("RIGHT")
        row.swatch = CreateFrame("Button", nil, row)
        row.swatch:SetSize(24, 24)
        row.swatch:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.swatch.dot = row.swatch:CreateTexture(nil, "ARTWORK")
        row.swatch.dot:SetSize(17, 17)
        row.swatch.dot:SetPoint("CENTER")
        row.swatch.dot:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\Dot")
        row.swatch.fillTip = tip(L.MAP_COLOR, L.MAP_COLOR_TIP)
        row.swatch:SetScript("OnEnter", tipEnter)
        row.swatch:SetScript("OnLeave", tipLeave)
        ns.SetHover(row.swatch, 0.15, 0, 1, 1, 1)
        row.swatch:SetScript("OnClick", function(self)
            GameTooltip:Hide()
            ns.PickColor(self, row.d.color, row.d.setColor)
        end)
        row.cut = CreateFrame("Button", nil, row) -- off a route
        row.cut:SetSize(22, 22)
        row.cut:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.cut.x = row.cut:CreateTexture(nil, "ARTWORK")
        row.cut.x:SetSize(14, 14)
        row.cut.x:SetPoint("CENTER")
        row.cut.x:SetTexture("Interface\\Buttons\\UI-StopButton")
        row.cut.x:SetDesaturated(true)
        row.cut.x:SetAlpha(0.6)
        row.cut:SetScript("OnEnter", function(self)
            self.x:SetDesaturated(false)
            self.x:SetAlpha(1)
            tipEnter(self)
        end)
        row.cut:SetScript("OnLeave", function(self)
            self.x:SetDesaturated(true)
            self.x:SetAlpha(0.6)
            tipLeave()
        end)
        row.cut:SetScript("OnClick", function()
            GameTooltip:Hide()
            row.d.cut()
        end)
        row.star = CreateFrame("Button", nil, row) -- what the route follows first
        row.star:SetSize(22, 22)
        row.star.t = row.star:CreateTexture(nil, "ARTWORK")
        row.star.t:SetSize(15, 15)
        row.star.t:SetPoint("CENTER")
        ns.DrawStar(row.star.t)
        row.star.Draw = function(self, over)
            local on = row.d.star.on
            self.t:SetDesaturated(not on)
            self.t:SetAlpha(on == true and 1 or on and 0.75 or over and 0.8 or 0.35)
        end
        row.star:SetScript("OnEnter", function(self)
            self:Draw(true)
            tipEnter(self)
        end)
        row.star:SetScript("OnLeave", function(self)
            self:Draw()
            tipLeave()
        end)
        row.star:SetScript("OnClick", function()
            GameTooltip:Hide()
            row.d.star.set(not row.d.star.on)
        end)
        row.Fix = function(self) -- its button, on a route's laps only
            if self.fix then return self.fix end
            local b = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
            b:SetText(L.ROUTE_FIX)
            b:SetSize((b:GetFontString():GetStringWidth() or 0) + 24, 20)
            b:SetScript("OnEnter", tipEnter)
            b:SetScript("OnLeave", tipLeave)
            b:SetScript("OnClick", function()
                GameTooltip:Hide()
                self.d.fix()
            end)
            self.fix = b
            return b
        end
        -- everything the line has, whole
        row.enter = function(self)
            local d = self.d
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if d.fillTip then
                d.fillTip()
            else
                GameTooltip:AddLine(d.name, 1, 1, 1)
                if d.text then GameTooltip:AddLine(d.text, 0.8, 0.8, 0.8, true) end
            end
            GameTooltip:Show()
        end
        row:SetScript("OnEnter", row.enter)
        row:SetScript("OnLeave", tipLeave)
        ns.SetHover(row)
        row:SetScript("OnClick", function(self, button) self.d.click(self, button) end)
        return row
    end

    -- d: { key, on, set(on), icon (a texture, or a function drawing it),
    -- quality, ring, name, text, count, color, setColor, fillTip, click,
    -- cut(), cutTip: a cross that takes it off, star = { on (true, "some" or
    -- false), set(on), tip }: what the route follows, fix(), fixTip: its button }.
    local function line(d, x, w, big, tinted)
        nLines = nLines + 1
        local row = lines[nLines]
        if not row then
            row = newLine()
            lines[nLines] = row
        end
        local h = big and BIG_H or SMALL_H
        row.d, row.key = d, d.key
        row:SetSize(w, h)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        row.bg:SetShown(tinted)
        ns.SetCheckState(row.check, d.on)
        local size = big and 32 or 20
        local round = type(d.icon) == "function"
        local pic = round and math.floor(size * (ns.RING_FIT or 0.81) + 0.5) or size
        row.icon:SetSize(pic, pic)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("CENTER", row, "LEFT", 32 + size / 2, 0)
        row.icon:SetTexCoord(0, 1, 0, 1)
        if round then
            if not d.icon(row.icon) then
                row.icon.portraitKey = nil
                row.icon:SetTexture(QUESTION)
                row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            ns.DrawRing(row.border, row.icon, pic)
        else
            row.icon.portraitKey = nil
            row.icon:SetTexture(d.icon or QUESTION)
            ns.SetItemBorder(row.border, row.icon, d.quality or "frame")
        end
        local left = 32 + size + 10
        local cut = d.cut and 24 or 0
        row.cut:SetShown(d.cut ~= nil)
        row.cut.fillTip = d.cutTip
        row.swatch:SetPoint("RIGHT", row, "RIGHT", -8 - cut, 0)
        row.swatch:SetShown(d.color ~= nil)
        if d.color then row.swatch.dot:SetVertexColor(Y.RGB(d.color)) end
        local right = (d.color and 40 or 12) + cut
        row.star:SetShown(d.star ~= nil)
        if d.star then
            row.star:SetPoint("RIGHT", row, "RIGHT", -right + 4, 0)
            row.star.fillTip = d.star.tip
            row.star:Draw()
            right = right + 22
        end
        if row.fix then row.fix:Hide() end
        if d.fix then
            local b = row:Fix()
            b:SetPoint("RIGHT", row, "RIGHT", -right, 0)
            b.fillTip = d.fixTip
            b:Show()
            right = right + b:GetWidth() + 8
        end
        row.count:ClearAllPoints()
        row.count:SetPoint("RIGHT", row, "RIGHT", -right, 0)
        row.count:SetText(d.count == nil and "" or big and points(d.count) or tostring(d.count))
        local dim = d.count == 0
        row.count:SetTextColor(dim and 0.5 or 0.9, dim and 0.5 or 0.9, dim and 0.5 or 0.9)
        local room = w - left - right - (row.count:GetStringWidth() or 0) - 12
        row.name:ClearAllPoints()
        row.sub:ClearAllPoints()
        row.name:SetText(d.name)
        row.sub:SetText(d.text or "")
        if big then
            row.name:SetPoint("TOPLEFT", row, "TOPLEFT", left, -7)
            row.name:SetWidth(room)
            row.sub:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", left, 7)
            row.sub:SetWidth(room)
        else
            local nw = math.min(room, (row.name:GetUnboundedStringWidth() or 0) + 2)
            row.name:SetPoint("LEFT", row, "LEFT", left, 0)
            row.name:SetWidth(nw)
            row.sub:SetPoint("LEFT", row, "LEFT", left + nw + 8, 0)
            row.sub:SetWidth(math.max(1, room - nw - 8))
        end
        row:Show()
        return h
    end

    -- The lines of a family: big ones under each other, small ones in one or
    -- two columns, filled downwards so that the order reads as a list.
    local function rowsOf(list, big, one)
        if big or one or width < TWO_FROM or #list < 6 then
            for i, d in ipairs(list) do y = y + line(d, 0, width, big, i % 2 == 1) end
        else
            local half, w, top = math.ceil(#list / 2), math.floor((width - 16) / 2), y
            for i, d in ipairs(list) do
                local col = i > half and 1 or 0
                local n = i - col * half
                y = top + (n - 1) * SMALL_H
                line(d, col * (w + 16), w, false, n % 2 == 1)
            end
            y = top + half * SMALL_H
        end
        y = y + 10
    end

    -- Boxes in columns as wide as their words: rows = { { key, text, on,
    -- set(on), tip } }.
    local function grid(rows)
        local first, widest = nBoxes, COL_MIN
        for i, r in ipairs(rows) do
            local cb = boxes[first + i]
            if not cb then
                cb = ns.CreateCheck(content, "")
                cb.label:SetJustifyH("LEFT")
                cb.label:SetWordWrap(false)
                cb:SetScript("OnEnter", tipEnter)
                cb:SetScript("OnLeave", tipLeave)
                boxes[first + i] = cb
            end
            cb.label:SetText(r.text)
            widest = math.max(widest, (cb.label:GetUnboundedStringWidth() or 0) + 44)
        end
        nBoxes = first + #rows
        local columns = math.max(1, math.min(#rows, math.floor(width / widest), 4))
        local colW = math.floor(width / columns)
        for i, r in ipairs(rows) do
            local cb = boxes[first + i]
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", content, "TOPLEFT", 8 + ((i - 1) % columns) * colW, -(y + math.floor((i - 1) / columns) * BOX_H))
            cb.label:SetWidth(colW - 36)
            cb:SetHitRectInsets(0, -(colW - 36), 0, 0)
            ns.SetCheckState(cb, r.on)
            cb.key = r.key
            cb:SetScript("OnClick", function(self) r.set(self:GetChecked() and true or false) end)
            cb.fillTip = tip(r.text, r.tip)
            cb:Show()
        end
        y = y + math.ceil(#rows / columns) * BOX_H + 10
    end

    -- Small settings side by side, on as many lines as it takes.
    local groups = {}
    local function flow(list)
        local x, rowH = 8, 30
        for _, g in ipairs(list) do
            if x > 8 and x + g.w > width then x, y = 8, y + rowH end
            g:ClearAllPoints()
            g:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
            g:SetSize(g.w, rowH)
            g:Show()
            g.used = true
            x = x + g.w + 26
        end
        if #list > 0 then y = y + rowH + 2 end
    end
    local function group(key, label, make)
        local g = groups[key]
        if not g then
            g = CreateFrame("Frame", nil, content)
            g.label = g:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            g.label:SetPoint("LEFT", g, "LEFT", 0, 0)
            g.label:SetText(label)
            g.x = (g.label:GetStringWidth() or 0) + 12
            make(g)
            groups[key] = g
        end
        if g.Refresh then g.Refresh() end
        return g
    end

    -- ---- the look -------------------------------------------------------------

    local OPENED = { chest = true, mining = true, herb = true, fish = true }
    local SHAPE_ART = { round = "Dot", square = "Square", diamond = "Diamond" }
    local function shapeGroup()
        return group("shape", L.MAP_SHAPE, function(g)
            g.buttons = {}
            for i, s in ipairs(Y.SHAPES) do
                local b = CreateFrame("Button", nil, g)
                b:SetSize(26, 26)
                b:SetPoint("LEFT", g, "LEFT", g.x + (i - 1) * 30, 0)
                b.on = b:CreateTexture(nil, "BACKGROUND")
                b.on:SetAllPoints()
                ns.SetBand(b.on, 1, 0.82, 0, 0.45)
                b.art = b:CreateTexture(nil, "ARTWORK")
                b.art:SetSize(18, 18)
                b.art:SetPoint("CENTER")
                if s == "star" then
                    ns.DrawStar(b.art)
                elseif s == "icon" then
                    b.art:SetTexture("Interface\\Icons\\INV_Ore_Copper_01")
                    b.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                else
                    b.art:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\" .. SHAPE_ART[s])
                end
                b.shape = s
                b.fillTip = tip(L["MAP_SHAPE_" .. s:upper()], s == "icon" and L.MAP_SHAPE_ICON_TIP or nil)
                b:SetScript("OnEnter", tipEnter)
                b:SetScript("OnLeave", tipLeave)
                ns.SetHover(b, 0.15, 0, 1, 1, 1)
                b:SetScript("OnClick", function() Y.Put(current, "shape", s) end)
                g.buttons[i] = b
            end
            g.w = g.x + #Y.SHAPES * 30
            g.Refresh = function()
                for _, b in ipairs(g.buttons) do b.on:SetShown(Y.Get(current, "shape") == b.shape) end
            end
        end)
    end
    local function colorGroup()
        return group("color", L.MAP_COLOR, function(g)
            local b = CreateFrame("Button", nil, g)
            b:SetSize(26, 26)
            b:SetPoint("LEFT", g, "LEFT", g.x, 0)
            b.dot = b:CreateTexture(nil, "ARTWORK")
            b.dot:SetSize(18, 18)
            b.dot:SetPoint("CENTER")
            b.dot:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\Dot")
            b.fillTip = tip(L.MAP_COLOR, L.MAP_COLOR_TIP)
            b:SetScript("OnEnter", tipEnter)
            b:SetScript("OnLeave", tipLeave)
            ns.SetHover(b, 0.15, 0, 1, 1, 1)
            b:SetScript("OnClick", function(self)
                GameTooltip:Hide()
                local key = current
                ns.PickColor(self, Y.Get(key, "color"), function(c) Y.Put(key, "color", c) end)
            end)
            g.button = b
            g.w = g.x + 26
            g.Refresh = function() b.dot:SetVertexColor(Y.RGB(Y.Get(current, "color"))) end
        end)
    end
    local function sliderGroup(key, label, lo, hi, format)
        return group(key, label, function(g)
            local s = ns.CreateSlider(g, 150, lo, hi, function() return Y.Get(current, key) or lo end,
                function(v) Y.Put(current, key, v) end, format)
            s:SetPoint("LEFT", g, "LEFT", g.x, 0)
            g.slider = s
            g.w = g.x + 150 + 44 -- its value is written after it
            g.Refresh = function() if s.Refresh then s.Refresh() end end
        end)
    end

    local function lookFamily(byLine)
        if query ~= "" then return end
        if not head("look", L.MAP_LOOK, { right = byLine and L.MAP_LOOK_LINES or nil }) then return end
        local list = { shapeGroup() }
        if not byLine then list[#list + 1] = colorGroup() end
        list[#list + 1] = sliderGroup("size", L.MAP_SIZE, Y.SIZE_MIN, Y.SIZE_MAX)
        list[#list + 1] = sliderGroup("alpha", L.MAP_ALPHA, 10, 100, function(v) return v .. " %" end)
        flow(list)
        local rows = { { key = "mini", text = L.MAP_MINI, on = not Y.Get(current, "noMini"), tip = L.MAP_MINI_TIP,
            set = function(on) Y.Put(current, "noMini", not on or nil) end } }
        if not Y.HasLines(current) then
            rows[#rows + 1] = { key = "diff", text = L.MAP_DIFF, on = Y.Get(current, "diff") == true,
                tip = L[(current == "rare" or current == "mob" or current == "cloth") and "MAP_DIFF_TIP_NPC" or "MAP_DIFF_TIP"],
                set = function(on) Y.Put(current, "diff", on or nil) end }
        end
        if Y.HasNpcs(current) then
            rows[#rows + 1] = { key = "walk", text = L.MAP_WALK, on = not Y.Get(current, "noWalk"), tip = L.MAP_WALK_TIP,
                set = function(on) Y.Put(current, "noWalk", not on or nil) end }
        end
        if OPENED[current] then
            rows[#rows + 1] = { key = "grey", text = L.MAP_GREY, on = not Y.Get(current, "noGrey"), tip = L.MAP_GREY_TIP,
                set = function(on) Y.Put(current, "noGrey", not on or nil) end }
        end
        if Y.HasLines(current) then
            table.insert(rows, 2, { key = "can", text = L.MAP_CAN, on = Y.Get(current, "can") == true, tip = L.MAP_CAN_TIP,
                set = function(on) Y.Put(current, "can", on or nil) end })
        end
        grid(rows)
    end

    -- ---- the levels asked for ---------------------------------------------------

    local SKILL = { chest = "PICK", mining = "MINING", herb = "HERB", fish = "FISH", pick = "PICK", skin = "SKIN" }
    local CAN = { mining = "MAP_CAN_MINING", herb = "MAP_CAN_HERB", fish = "MAP_CAN_FISH", pick = "MAP_CAN_PICK", skin = "MAP_CAN_SKIN" }
    -- top: the highest level there is (the skills', or the creatures')
    local function levelGroup(field, label, top)
        return group(field .. top, label, function(g)
            local s = ns.CreateNumberStepper(g, "", 104, Y.LEVEL_MIN, top,
                function() return Y.Get(current, field) or (field == "lo" and Y.LEVEL_MIN or top) end,
                function(v)
                    if v == (field == "lo" and Y.LEVEL_MIN or top) then v = nil end
                    Y.Put(current, field, v)
                end)
            s:SetPoint("LEFT", g, "LEFT", g.x, 0)
            g.stepper = s
            g.w = g.x + 104
            g.Refresh = function() s.Refresh() end
        end)
    end
    local function levelFamily()
        if query ~= "" then return end
        local which = SKILL[current]
        local goods = Y.GOODS[current] ~= nil
        local rank = which and ns.SkillRank(current == "chest" and "pick" or current)
        local mine = rank and (rank > 0 and L["MAP_SKILL_" .. which]:format(rank) or L["MAP_SKILL_" .. which .. "_NONE"]) or nil
        if not head("level", goods and L.MAP_LEVEL_NPC or L["MAP_LEVEL_" .. which], { right = mine }) then return end
        local top = goods and Y.NPC_LEVEL_MAX or Y.LEVEL_MAX
        flow({ levelGroup("lo", L.MAP_LEVEL_FROM, top), levelGroup("hi", L.MAP_LEVEL_TO, top) })
        local rows = {}
        local function box(field, text, about)
            rows[#rows + 1] = { key = field, text = text, on = Y.Get(current, field) == true, tip = about,
                set = function(on) Y.Put(current, field, on or nil) end }
        end
        if goods then
            box("near", L.MAP_NEAR, L.MAP_NEAR_TIP)
            box("noElite", L.MAP_NO_ELITE, L.MAP_NO_ELITE_TIP)
        end
        if which and current ~= "fish" then box("gain", L.MAP_GAIN, current == "skin" and L.MAP_GAIN_SKIN_TIP or L.MAP_GAIN_TIP) end
        if which then box("can", L[CAN[current] or "MAP_CAN"], CAN[current] and L[CAN[current] .. "_TIP"] or L.MAP_CAN_TIP) end
        grid(rows)
    end

    -- The least chance of an item, on the right of a family's title.
    local function minMenu(key, o)
        local min = Y.Get(key, "min") or 0
        o.right = L.MAP_MIN:format(min == 0 and L.MAP_MIN_NONE or ns.FormatPct(min / 100))
        o.rightTip = L.MAP_MIN_TIP
        o.onRight = function(owner)
            if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
            GameTooltip:Hide()
            MenuUtil.CreateContextMenu(owner, function(_, root)
                root:CreateTitle(L.MAP_MIN_TITLE)
                for _, v in ipairs(Y.MINS) do
                    root:CreateRadio(v == 0 and L.MAP_MIN_NONE or ns.FormatPct(v / 100),
                        function(x) return (Y.Get(key, "min") or 0) == x end,
                        function(x) Y.Put(key, "min", x) end, v)
                end
            end)
        end
        return o
    end

    -- ---- the pages --------------------------------------------------------------

    local function matches(name) return query == "" or ns.Matches(name, query) end

    local function stateOf(list)
        local on = 0
        for _, d in ipairs(list) do on = on + (d.on and 1 or 0) end
        return on == 0 and "none" or on == #list and "all" or "some"
    end

    -- A creature's or an object's click and tooltip, as everywhere: its page,
    -- Ctrl to go there, the right button for its menu.
    local function subjectClick(s)
        return function(owner, button)
            GameTooltip:Hide()
            if s.kind == "item" then
                if button == "RightButton" then
                    W.ItemMenu(owner, s.id, button)
                else
                    ns.OpenWindow({ kind = "item", id = s.id })
                end
            elseif button == "RightButton" then
                W.SubjectMenu(owner, s, button)
            elseif IsControlKeyDown() and ns.Guide.Has(s.kind, s.id) then
                ns.Guide.Go(s.kind, s.id, ns.SubjectName(s))
            else
                ns.OpenWindow({ kind = s.kind, id = s.id })
            end
        end
    end
    local function subjectTip(s, name, texts)
        return function()
            if s.kind == "item" then
                GameTooltip:SetItemByID(s.id)
            else
                GameTooltip:AddLine(name, 1, 1, 1)
            end
            for _, t in ipairs(texts) do GameTooltip:AddLine(t, 0.8, 0.8, 0.8, true) end
            if s.kind ~= "item" then
                local place = ns.PlaceText(s.kind, s.id, "all")
                if place then GameTooltip:AddLine(place, 0.8, 0.8, 0.8, true) end
                local back = s.kind == "npc" and ns.RespawnText(s.id)
                if back then GameTooltip:AddLine(L.PIN_RESPAWN:format(back), 0.8, 0.8, 0.8) end
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.PIN_PAGE, 0.6, 0.6, 0.6)
            GameTooltip:AddLine(s.kind == "npc" and L.WISH_TIP_RIGHT_NPC or s.kind == "object" and L.WISH_TIP_RIGHT_OBJECT
                or L.WISH_TIP_RIGHT, 0.6, 0.6, 0.6)
        end
    end

    -- A list's lines, or those of what is followed.
    local function linesPage()
        local all, ready = Y.Lines(current)
        local key, byLine = current, current ~= "follow"
        local list, items = {}, false
        for _, l in ipairs(all) do
            items = items or l.kind == "item"
            if matches(l.name) then
                local s = { kind = l.kind, id = l.id }
                local text = l.text .. (l.dungeon and (" · " .. L.MAP_LINE_DUNGEON) or "")
                local quality = l.kind == "item" and (GetItemQualityByID and GetItemQualityByID(l.id) or 1) or nil
                list[#list + 1] = { key = l.key, on = l.on, name = quality and (ns.QualityHex(quality) .. l.name .. "|r") or l.name,
                    text = text, count = ready and Y.CountLine(l) or nil, quality = quality,
                    icon = l.kind == "item" and (GetItemIconByID and GetItemIconByID(l.id)) or l.kind ~= "item" and ns.SubjectIcon(s) or nil,
                    set = function(on) Y.PutIn(key, "off", l.key, not on) end,
                    color = byLine and Y.LineColor(key, l.key) or nil,
                    setColor = function(c) Y.PutIn(key, "colors", l.key, c) end,
                    fillTip = subjectTip(s, l.name, l.dungeon and { l.text, L.MAP_LINE_DUNGEON } or { l.text }),
                    click = subjectClick(s) }
            end
        end
        local title = (byLine and L.MAP_LINES or L.MAP_LINES_FOLLOW):format(#all)
        if #all == 0 then
            head("lines", title, {})
            note(byLine and L.MAP_LIST_BOXES or L.WISH_NONE:format(W.HowText()))
        else
            if head("lines", title, { state = stateOf(list), tip = L.MAP_LINES_TIP, set = function(on)
                local keys = {}
                for _, d in ipairs(list) do keys[#keys + 1] = d.key end
                Y.PutIn(key, "off", keys, not on)
            end }) then
                if #list == 0 then note(L.FILTER_NONE:format(query)) else rowsOf(list, true) end
            else
                y = y + 6
            end
        end
        if items and query == "" then
            local noWay, rows, on = Y.Get(key, "noWay"), {}, 0
            for i, w in ipairs(Y.WAYS) do
                on = on + (noWay[w] and 0 or 1)
                rows[i] = { key = w, text = L[WAY_NAMES[w]], on = not noWay[w], tip = L["MAP_WAY_TIP_" .. w:upper()],
                    set = function(v) Y.PutIn(key, "noWay", w, not v) end }
            end
            if head("ways", L.MAP_WAYS, minMenu(key, { state = on == 0 and "none" or on == #rows and "all" or "some",
                tip = L.MAP_WAYS_TIP, set = function(v) Y.PutIn(key, "noWay", Y.WAYS, not v) end })) then
                grid(rows)
            else
                y = y + 6
            end
        end
        if #all > 0 or not byLine then lookFamily(byLine) end
    end

    local function chestPage()
        local off, count = Y.Get("chest", "off"), {}
        for _, g in ipairs(Y.Groups("chest")) do
            for _, id in ipairs(Y.Keeps("chest", g.ids)) do
                local sort = ns.ChestSort(id)
                count[sort] = (count[sort] or 0) + Y.CountOf("object", id)
            end
        end
        local list = {}
        for _, s in ipairs(Y.CHESTS) do
            local name, text = L["MAP_CHEST_" .. s:upper()], L["MAP_CHEST_" .. s:upper() .. "_SUB"]
            if matches(name) then
                local set = function(on) Y.PutIn("chest", "off", s, not on) end
                list[#list + 1] = { key = s, on = not off[s], name = name, text = text, count = count[s] or 0,
                    icon = CHEST_ICONS[s] or ns.OBJECT_ICON, set = set,
                    click = function(_, button) if button ~= "RightButton" then set(off[s] == true) end end }
            end
        end
        if #list > 0 and head("sorts", L.MAP_CHESTS, { state = stateOf(list), set = function(on) Y.PutIn("chest", "off", Y.CHESTS, not on) end }) then
            rowsOf(list, true)
        elseif #list == 0 then
            note(L.FILTER_NONE:format(query))
        end
        levelFamily()
        lookFamily()
    end

    -- What creatures give: each lockbox, skin or cloth, by the level of those
    -- who have it.
    local GOODS_TITLE = { pick = "MAP_GOODS_PICK", skin = "MAP_GOODS_SKIN", cloth = "MAP_GOODS_CLOTH" }
    local function goodsPage()
        local key, off, goods = current, Y.Get(current, "off"), Y.GOODS[current]
        local list, ready = {}, true
        local function good(item, name, icon, quality)
            local all, known = Y.GoodNpcs(key, item, true)
            ready = ready and known
            if known and #all == 0 then return end -- in dungeons alone
            local lo, hi
            for _, s in ipairs(all) do
                local info = ns.NpcInfo(s.id)
                if info then lo, hi = math.min(lo or info.min, info.min), math.max(hi or info.max, info.max) end
            end
            local text = {}
            if Y.BOX_LEVEL[item] then text[1] = L.NEED_PICK:format(Y.BOX_LEVEL[item]) end
            if lo then text[#text + 1] = L.MAP_GOODS_FROM:format(lo == hi and tostring(lo) or L.LEVEL_RANGE:format(lo, hi)) end
            local ids = {}
            for _, s in ipairs((Y.GoodNpcs(key, item))) do ids[#ids + 1] = s.id end
            text = table.concat(text, " · ")
            list[#list + 1] = { key = item, on = not off[item], text = text, level = lo or 0, quality = quality,
                name = quality and (ns.QualityHex(quality) .. name .. "|r") or name,
                count = known and Y.CountIds("npc", ids) or nil, icon = icon,
                set = function(on) Y.PutIn(key, "off", item, not on) end,
                fillTip = quality and subjectTip({ kind = "item", id = item }, name, { text }) or nil,
                click = quality and subjectClick({ kind = "item", id = item })
                    or function(_, button) if button ~= "RightButton" then Y.PutIn(key, "off", item, not off[item]) end end }
        end
        for _, id in ipairs(goods.items) do
            local name = ns.ItemName(id) or L.UNKNOWN_ITEM:format(id)
            if matches(name) then
                good(id, name, GetItemIconByID and GetItemIconByID(id), GetItemQualityByID and GetItemQualityByID(id) or 1)
            end
        end
        if key == "skin" then
            table.sort(list, function(a, b)
                if a.level ~= b.level then return a.level < b.level end
                return a.key < b.key
            end)
        end
        if goods.other and matches(L.MAP_PICK_OTHER) then good("other", L.MAP_PICK_OTHER, "Interface\\Icons\\INV_Misc_Bag_11") end
        levelFamily()
        if #list == 0 then
            note(query ~= "" and L.FILTER_NONE:format(query) or L.SOURCES_PREPARING)
        elseif head("goods", L[GOODS_TITLE[key]], minMenu(key, { state = stateOf(list), set = function(on)
            local ids = {}
            for _, d in ipairs(list) do ids[#ids + 1] = d.key end
            Y.PutIn(key, "off", ids, not on)
        end })) then
            if not ready then note(L.SOURCES_PREPARING) end
            rowsOf(list, key ~= "skin")
        else
            y = y + 6
        end
        lookFamily()
    end

    -- Each vein, herb or pool of the game, by the level it asks for.
    local function gatherPage()
        local key, off = current, Y.Get(current, "off")
        local list = {}
        for _, g in ipairs(Y.Groups(key)) do
            local name = ns.SubjectName({ kind = "object", id = g.id }) or "?"
            if matches(name) then
                local s = { kind = "object", id = g.id }
                local lock = ns.LockText(g.ids)
                local item = Y.MainLoot(g.id)
                list[#list + 1] = { key = g.id, on = not off[g.id], name = name, text = lock, level = ns.NeedLevel(g.id) or 999,
                    count = Y.CountIds("object", Y.Keeps(key, g.ids)),
                    icon = item and GetItemIconByID and GetItemIconByID(item) or ns.ObjectIcon(g.id),
                    set = function(on) Y.PutIn(key, "off", g.id, not on) end,
                    fillTip = subjectTip(s, name, { lock }), click = subjectClick(s) }
            end
        end
        table.sort(list, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            if a.name ~= b.name then return a.name < b.name end
            return a.key < b.key
        end)
        levelFamily()
        if #list == 0 then
            note(L.FILTER_NONE:format(query))
        elseif head("gather", L[key == "herb" and "MAP_HERBS" or key == "fish" and "MAP_POOLS" or "MAP_ORES"], { state = stateOf(list), set = function(on)
            local ids = {}
            for _, d in ipairs(list) do ids[#ids + 1] = d.key end
            Y.PutIn(key, "off", ids, not on)
        end }) then
            rowsOf(list, false)
        else
            y = y + 6
        end
        lookFamily()
    end

    -- Creatures: a box each. field: the set their boxes are in ("off": not
    -- ticked; "picks": ticked).
    local function creatureRows(ids, field)
        local key, set, list = current, Y.Get(current, field), {}
        for _, id in ipairs(ids) do
            local s = { kind = "npc", id = id }
            local name = ns.SubjectName(s) or "?"
            local on = set[id] == true
            if field == "off" then on = not on end
            local info = ns.NpcInfo(id)
            list[#list + 1] = { key = id, on = on, name = name, text = ns.NpcLevelText(id), level = info and info.min or 0,
                count = Y.CountOf("npc", id), icon = ns.SubjectIcon(s),
                set = function(v)
                    if field == "off" then v = not v end
                    Y.PutIn(key, field, id, v)
                end,
                fillTip = subjectTip(s, name, { ns.NpcLevelText(id) }), click = subjectClick(s) }
        end
        table.sort(list, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            if a.name ~= b.name then return a.name < b.name end
            return a.key < b.key
        end)
        return list
    end
    local function creatureFamily(key, title, ids, field)
        local list = creatureRows(ids, field)
        if head(key, title:format(#list), { state = stateOf(list), set = function(on)
            if field == "off" then on = not on end
            Y.PutIn(current, field, ids, on)
        end }) then
            rowsOf(list, false)
        else
            y = y + 6
        end
    end

    local function mapName()
        local _, name = Y.Map()
        return name or L.MAP_HERE
    end

    local function rarePage()
        local ids = {}
        for _, r in ipairs(ns.AllRares()) do
            if Y.CountOf("npc", r.npc) > 0 and matches(ns.SubjectName({ kind = "npc", id = r.npc }) or "") then ids[#ids + 1] = r.npc end
        end
        if #ids > 0 then
            creatureFamily("rares", L.MAP_RARES:gsub("%%s", (mapName():gsub("%%", "%%%%"))), ids, "off")
        else
            note(query ~= "" and L.FILTER_NONE:format(query) or L.MAP_RARES_NONE:format(mapName()))
        end
        lookFamily()
    end

    local function mobPage()
        local picks = Y.Get("mob", "picks")
        local here, known = Y.CreaturesHere()
        local isHere, shown, picked = {}, {}, {}
        for _, id in ipairs(here) do
            isHere[id] = true
            if matches(ns.SubjectName({ kind = "npc", id = id }) or "") then shown[#shown + 1] = id end
        end
        for id in pairs(picks) do
            if not isHere[id] and matches(ns.SubjectName({ kind = "npc", id = id }) or "") then picked[#picked + 1] = id end
        end
        if #shown > 0 then
            creatureFamily("here", L.MAP_MOBS:gsub("%%s", (mapName():gsub("%%", "%%%%"))), shown, "picks")
        elseif query == "" then
            note((known and L.MAP_MOBS_NONE or L.MAP_MOBS_ZONE):format(mapName()))
        end
        if #picked > 0 then creatureFamily("elsewhere", L.MAP_MOBS_ELSEWHERE, picked, "picks") end
        -- a name asked for: every creature of the game that has it
        if #query >= 2 then
            local found = {}
            if ns.Search.IsReady() then
                for _, r in ipairs((ns.Search.Find(query, { npc = true }))) do
                    if #found < FOUND_MAX and not isHere[r.id] and not picks[r.id] and ns.Guide.Has("npc", r.id) then
                        found[#found + 1] = r.id
                    end
                end
            end
            if #found > 0 then
                creatureFamily("found", L.MAP_MOBS_FOUND, found, "picks")
            elseif #shown + #picked == 0 then
                note(ns.Search.IsReady() and L.FILTER_NONE:format(query) or L.SEARCH_PREPARING)
            end
        end
        lookFamily()
    end

    -- What a route is made of: a line for each lap and each stretch, to see it
    -- on the maps, to remove it or a part of it.
    local function runFamily(r)
        local T = ns.Routes
        local runs, list = T.Runs(r), {}
        for i, run in ipairs(runs) do
            local name, n, own = T.RunName(r, run), T.RunPoints(r, run)
            local facts = {}
            if (run.time or 0) >= 1 then
                facts[1] = (run.n or 1) > 1 and L.ROUTE_RUN_AVG:format(T.TimeText(run.time)) or T.TimeText(run.time)
            end
            facts[#facts + 1] = #run.legs > 0 and T.DistText(T.RunLength(run)) or nil
            facts[#facts + 1] = T.PointsText(n)
            local first = run.first and (run.first == true or "some") or false
            local text = table.concat(facts, " · ") -- its star says that it is followed; the tooltip, how much of it
            local function fix()
                GameTooltip:Hide()
                if run.from then ns.ShowRouteFix() else ns.ShowRouteFix(r.key, run) end
            end
            list[i] = { key = "run" .. i, on = T.RunShown(run), name = name, text = text, click = fix,
                fix = (run.from or #run.legs > 0) and fix or nil,
                fixTip = tip(L.ROUTE_FIX, run.from and L.ROUTE_FIX_TIP or L.ROUTE_RUN_FIX_TIP),
                icon = run.n and "Interface\\Icons\\Ability_Rogue_Sprint" or "Interface\\Icons\\INV_Misc_Map_01",
                set = function(on) T.ShowRuns(r, { run }, on) end,
                color = T.RunColor(r, i, run), setColor = function(c) T.SetRunColor(r, run, c) end,
                fillTip = function()
                    GameTooltip:AddLine(name, 1, 1, 1)
                    GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
                    if first then GameTooltip:AddLine((first == true and L.ROUTE_FIRST_ALL or L.ROUTE_FIRST_PART):gsub("^%l", string.upper), 1, 0.82, 0, true) end
                    if own > 0 and #runs > 1 then GameTooltip:AddLine(L.ROUTE_RUN_OWN:format(T.PointsText(own)), 0.8, 0.8, 0.8, true) end
                    if run.day then GameTooltip:AddLine(L.ROUTE_RUN_DAY:format(date(L.DATE_FMT, run.day)), 0.6, 0.6, 0.6) end
                    if (run.n or 1) > 1 then GameTooltip:AddLine(L.ROUTE_RUN_TOGETHER, 0.6, 0.6, 0.6, true) end
                    if not run.from and #run.legs > 0 then GameTooltip:AddLine(L.ROUTE_RUN_CLICK, 0.6, 0.6, 0.6) end
                end,
                star = #run.legs > 0 and (first or T.CanFollow(r)) and { on = first, set = function(on) T.Follow(r.key, run, on) end,
                    tip = tip(first and L.ROUTE_FIRST_OFF or L.ROUTE_FIRST, first and L.ROUTE_FIRST_OFF_TIP or L.ROUTE_FIRST_TIP) } or nil,
                cut = function() T.AskDropRun(r.key, run) end, cutTip = tip(L.ROUTE_RUN_CUT, L.ROUTE_RUN_CUT_TIP) }
        end
        if #list == 0 then return end
        local sync = { text = L.ROUTE_SYNC, tip = L.ROUTE_SYNC_TIP, fn = function() T.Sync(r.key) end }
        if head("runs", L.ROUTE_RUNS:format(#list), { state = stateOf(list), tip = L.ROUTE_RUNS_TIP, push = sync, set = function(on)
            T.ShowRuns(r, runs, on)
        end }) then
            rowsOf(list, false, true)
        else
            y = y + 6
        end
    end

    -- A route: what was noted on it, its way, what it is made of, what to note
    -- when it goes on, its look.
    local function routePage()
        local key, r = current, Y.Route(current)
        local all, list = (Y.Lines(key)), {}
        local now, hidden = ns.Routes.Recording() == r, {}
        for _, l in ipairs(all) do
            if not l.on then hidden[l.key] = true end
            if matches(l.name) then
                local s = { kind = l.kind, id = l.id }
                list[#list + 1] = { key = l.key, on = l.on, name = l.name, text = l.text, count = l.n,
                    icon = l.kind == "object" and Y.Group(l.id).kind ~= "chest" and Y.MainLoot(l.id) and GetItemIconByID
                        and GetItemIconByID(Y.MainLoot(l.id)) or ns.SubjectIcon(s),
                    set = function(on) Y.PutIn(key, "off", l.key, not on) end,
                    color = Y.LineColor(key, l.key), setColor = function(c) Y.PutIn(key, "colors", l.key, c) end,
                    fillTip = subjectTip(s, l.name, { l.text }), click = subjectClick(s),
                    cut = function() ns.Routes.AskRemove(r.key, { [l.key] = true }, l.name) end,
                    cutTip = tip(L.ROUTE_REMOVE, now and L.ROUTE_REMOVE_TIP_NOW or L.ROUTE_REMOVE_TIP) }
            end
        end
        local title, some = L.ROUTE_LINES:format(#all), next(hidden) ~= nil
        if #all == 0 then
            head("lines", title, {})
            note(now and L.ROUTE_NONE_YET or L.ROUTE_NONE)
        elseif head("lines", title, { state = stateOf(list), tip = L.MAP_LINES_TIP,
            right = some and L.ROUTE_REMOVE_OFF or nil, rightNow = true, rightTip = L.ROUTE_REMOVE_OFF_TIP,
            onRight = some and function() ns.Routes.AskRemove(r.key, hidden) end or nil, set = function(on)
            local keys = {}
            for _, d in ipairs(list) do keys[#keys + 1] = d.key end
            Y.PutIn(key, "off", keys, not on)
        end }) then
            if #list == 0 then note(L.FILTER_NONE:format(query)) else rowsOf(list, true) end
        else
            y = y + 6
        end
        if query ~= "" then return end
        local function without(field, text, about) -- a box ticked at the start
            return { key = field, text = text, on = not Y.Get(key, field), tip = about,
                set = function(on) Y.Put(key, field, not on or nil) end }
        end
        local laps = ns.Routes.LapsText(r)
        if head("way", L.ROUTE_WAY, { right = laps and ns.Routes.DistText(ns.Routes.Length(r)) .. " · " .. laps or ns.Routes.WayText(r),
            rightTip = r.laps and L.ROUTE_LAPS_TIP or nil }) then
            grid({ without("noPath", L.ROUTE_DRAW, L.ROUTE_DRAW_TIP), without("noLoop", L.ROUTE_LOOP, L.ROUTE_LOOP_TIP),
                { key = "guide", text = L.ROUTE_GUIDE, on = ns.Routes.Guided() == r.key, tip = L.ROUTE_GUIDE_TIP,
                    set = function(on) ns.Routes.SetGuide(on and r.key or nil) end } })
            y = y - 6
            flow({ colorGroup(), sliderGroup("width", L.ROUTE_WIDTH, Y.WIDTH_MIN, Y.WIDTH_MAX) })
            y = y + 8
        else
            y = y + 6
        end
        runFamily(r)
        if head("keep", L.ROUTE_KEEP, { right = now and L.ROUTE_KEEP_NOW or nil }) then
            local kinds = {}
            for _, k in ipairs(ns.Routes.KINDS) do
                kinds[#kinds + 1] = { key = "keep" .. k, text = ns.Routes.KindName(k), on = ns.Routes.Notes(r, k), tip = L.ROUTE_KEEP_TIP,
                    set = function(on) ns.Routes.SetNotes(r.key, k, on) end }
            end
            grid(kinds)
        else
            y = y + 6
        end
        if head("look", L.MAP_LOOK, { right = L.MAP_LOOK_LINES }) then
            flow({ shapeGroup(), sliderGroup("size", L.MAP_SIZE, Y.SIZE_MIN, Y.SIZE_MAX),
                sliderGroup("alpha", L.MAP_ALPHA, 10, 100, function(v) return v .. " %" end) })
            grid({ { key = "only", text = L.ROUTE_ONLY, on = Y.Get(key, "only") == true, tip = L.ROUTE_ONLY_TIP,
                    set = function(on) Y.Put(key, "only", on or nil) end }, without("noMini", L.MAP_MINI, L.MAP_MINI_TIP),
                without("noGrey", L.MAP_GREY, L.MAP_GREY_TIP) })
        end
    end

    local PAGES = { chest = chestPage, mining = gatherPage, herb = gatherPage, fish = gatherPage, pick = goodsPage,
        skin = goodsPage, cloth = goodsPage, rare = rarePage, mob = mobPage, follow = linesPage }

    local function layout()
        width = math.max(300, (scroll:GetWidth() or 480) - 2)
        content:SetWidth(width)
        y, nLines, nBoxes, nNotes = 0, 0, 0, 0
        for _, h in pairs(heads) do h.used = false end
        for _, g in pairs(groups) do g.used = false end
        (Y.Route(current) and routePage or PAGES[current] or linesPage)()
        for _, h in pairs(heads) do if not h.used then h:Hide() end end
        for _, g in pairs(groups) do if not g.used then g:Hide() end end
        for i = nLines + 1, #lines do lines[i]:Hide() end
        for i = nBoxes + 1, #boxes do boxes[i]:Hide() end
        for i = nNotes + 1, #notes do notes[i]:Hide() end
        content:SetHeight(math.max(1, y))
    end

    -- ---- the title, the bar -----------------------------------------------------

    local function subText()
        if not Y.IsOn(current) then return L.MAP_OFF end
        if ns.db.mapHide then return L.MAP_HIDDEN end
        local alone = ns.Routes.Hider(current)
        if alone then return L.ROUTE_HIDES:format(alone.name) end
        local r = Y.Route(current)
        if r then
            local _, zone = ns.Routes.Zone(r)
            return L.ROUTE_ON:format(ns.Routes.PointsText(#r.pts) .. (zone and " (" .. zone .. ")" or ""))
        end
        return (Y.List(current) and L.MAP_ON_LIST or L.MAP_ON):format(ns.PointsText(Y.Count(current)))
    end

    local function dress()
        local list, route = Y.List(current), Y.Route(current)
        if not list then adding = false end
        header:SetTitle(adding and L.LIST_ADD_TITLE:format(list.name) or Y.Name(current) or L.TAB_MAP)
        header:SetFilter(not adding and (current == "mob" and L.MAP_FILTER_MOB or list and L.FILTER_WISH or L.MAP_FILTER) or nil)
        if adding then
            header:SetButton(nil)
        else
            header:SetButton(L.MAP_SEE, function() ns.OpenWorldMapOn(route and (ns.Routes.Zone(route)) or nil) end, L.MAP_SEE_TIP)
        end
        header.sub:SetText(adding and L.LIST_ADD_SUB or subText())
        header:FitSub()
        bar:SetShown(list ~= nil or route ~= nil)
        inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + ((list or route) and 38 or 10)))
        recBtn:SetShown(route ~= nil)
        giveBtn:SetShown(route ~= nil)
        for _, b in ipairs({ undoBtn, redoBtn }) do
            b:SetShown(route ~= nil)
            b.Refresh()
        end
        mixBtn:SetShown(route ~= nil and ns.Routes.Recording() ~= route)
        addBtn:SetShown(route == nil)
        if route then
            local mine = ns.Routes.Recording() == route
            recBtn:SetText(mine and L.ROUTE_STOP or L.ROUTE_RESUME)
            recBtn:SetWidth((recBtn:GetFontString():GetStringWidth() or 0) + 34)
            local way = ns.Routes.WayText(route)
            routeWords:SetText(mine and L.ROUTE_WORDS_NOW:format(way) or L.ROUTE_WORDS:format(way, date(L.DATE_FMT, route.made or 0)))
            giveBtn:SetPoint("LEFT", mine and recBtn or mixBtn, "RIGHT", 6, 0)
        end
        -- where there is room for them: the path's line says them too
        routeWords:SetShown(route ~= nil and (bar:GetWidth() or 0) - recBtn:GetWidth() - giveBtn:GetWidth()
            - (mixBtn:IsShown() and mixBtn:GetWidth() + 6 or 0) - 80 >= (routeWords:GetUnboundedStringWidth() or 0))
        addBtn:SetText(adding and L.LIST_ADD_DONE or L.LIST_ADD)
        addBtn:ClearAllPoints()
        addBtn:SetPoint(adding and "RIGHT" or "LEFT", bar, adding and "RIGHT" or "LEFT", 0, 0)
        addWords:SetShown(not adding and not route)
        addBox:SetShown(adding)
        scroll:SetShown(not adding)
        if scroll.ScrollBar then scroll.ScrollBar:SetShown(not adding) end
        if not adding then
            add.Hide()
        elseif add.frame:IsShown() and add.key == list.key then
            add.Refresh()
        else
            add.Show(list.key)
        end
    end

    show = function(keepScroll)
        if not Y.Name(current) then current = "chest" end -- its list is gone
        dress()
        if not adding then
            if not keepScroll then scroll:SetVerticalScroll(0) end
            layout()
        end
        ns.RefreshNav()
    end

    refreshSoon = function()
        if queued or not pane:IsShown() then return end
        queued = true
        C_Timer.After(0, function()
            queued = false
            if pane:IsShown() then show(true) end
        end)
    end

    addBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    addBtn:SetText(L.LIST_ADD)
    addBtn:SetSize(math.max(130, (addBtn:GetFontString():GetStringWidth() or 0) + 30), 22)
    addBtn.fillTip = function() if not adding then tip(L.LIST_ADD, L.LIST_ADD_TIP)() end end
    addBtn:SetScript("OnEnter", function(self) if not adding then tipEnter(self) end end)
    addBtn:SetScript("OnLeave", tipLeave)
    addBtn:SetScript("OnClick", function()
        GameTooltip:Hide()
        setAdding(not adding)
    end)
    addWords = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    addWords:SetPoint("LEFT", addBtn, "RIGHT", 10, 0)
    addWords:SetTextColor(0.6, 0.6, 0.6)
    addWords:SetText(L.MAP_ADD_WORDS)
    recBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    recBtn:SetSize(180, 22)
    recBtn:SetPoint("LEFT", bar, "LEFT", 0, 0)
    recBtn.fillTip = function()
        if ns.Routes.Recording() ~= Y.Route(current) then tip(L.ROUTE_RESUME, L.ROUTE_RESUME_TIP)() else tip(L.ROUTE_STOP)() end
    end
    recBtn:SetScript("OnClick", function()
        GameTooltip:Hide()
        local r = Y.Route(current)
        if not r then return end
        if ns.Routes.Recording() == r then ns.Routes.Finish() else ns.Routes.Resume(r.key) end
    end)
    mixBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    mixBtn:SetText(L.ROUTE_MIX)
    mixBtn:SetSize((mixBtn:GetFontString():GetStringWidth() or 0) + 34, 22)
    mixBtn:SetPoint("LEFT", recBtn, "RIGHT", 6, 0)
    mixBtn.fillTip = tip(L.ROUTE_MIX, L.ROUTE_MIX_TIP)
    mixBtn:SetScript("OnClick", function()
        GameTooltip:Hide()
        local r = Y.Route(current)
        if r then ns.ShowRouteMix(r.key) end
    end)
    giveBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    giveBtn:SetText(L.ROUTE_EXPORT)
    giveBtn:SetSize((giveBtn:GetFontString():GetStringWidth() or 0) + 34, 22)
    giveBtn.fillTip = tip(L.ROUTE_EXPORT, L.ROUTE_EXPORT_TIP)
    giveBtn:SetScript("OnClick", function()
        GameTooltip:Hide()
        local r = Y.Route(current)
        if r then ns.ShowRouteText(r.key) end
    end)
    for _, b in ipairs({ recBtn, mixBtn, giveBtn }) do
        b:SetScript("OnEnter", tipEnter)
        b:SetScript("OnLeave", tipLeave)
    end
    local function routeKey() return Y.Route(current) and Y.Route(current).key end
    undoBtn = ns.RoutePanel.step(bar, nil, false, routeKey)
    redoBtn = ns.RoutePanel.step(bar, nil, true, routeKey)
    redoBtn:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    undoBtn:SetPoint("RIGHT", redoBtn, "LEFT", -4, 0)
    routeWords = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    routeWords:SetPoint("LEFT", giveBtn, "RIGHT", 10, 0)
    routeWords:SetPoint("RIGHT", bar, "RIGHT", -60, 0)
    routeWords:SetJustifyH("LEFT")
    routeWords:SetWordWrap(false)
    routeWords:SetTextColor(0.6, 0.6, 0.6)
    addBox = ns.NewSearchBox(bar, 260)
    addBox:SetPoint("LEFT", bar, "LEFT", 6, 0)
    addBox:Hide()
    add = ns.NewListAdd(inset, addBox, "LootTrailForeverMapAddScrollBar")
    addBox:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then
            self:SetText("")
        else
            setAdding(false)
        end
    end)
    setAdding = function(on)
        on = on and Y.List(current) ~= nil or false
        if on == adding then return end
        adding = on
        show()
    end

    header:SetFilter(L.MAP_FILTER, function(text)
        query = text
        show()
    end)

    scroll:SetScript("OnSizeChanged", function()
        if pane:IsShown() and not adding then layout() end
    end)

    Y.OnChange(refreshSoon)
    ns.MapShownChanged = function() -- another map on the screen (MapWindow.lua): its numbers, its creatures
        refreshSoon()
    end
    local events = ns.Guard(CreateFrame("Frame"), "MapPane.lua")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", refreshSoon)
    local before = ns.RefreshListPage
    ns.RefreshListPage = function() -- names have loaded (Tooltip.lua)
        if before then before() end
        Y.Renamed()
        refreshSoon()
    end

    local function choose(key)
        if key ~= current then
            adding, query = false, ""
            header.filter:Fill("")
        end
        current = key
    end
    ns.MapSelect = function(key) if Y.Name(key) then choose(key) end end

    local function listMenu(key, owner)
        local l = Y.List(key)
        if not l or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(l.name)
            root:CreateCheckbox(L.MAP_SHOWN, function() return Y.IsOn(key) end, function() Y.SetOn(key, not Y.IsOn(key)) end)
            root:CreateButton(L.MAP_LIST_PAGE, function()
                ns.ShowMain("wish", function() if ns.WishOpenList then ns.WishOpenList(l.key) end end)
            end)
            root:CreateButton(L.LIST_FARM, function() ns.Farm.OpenFor(l.key) end)
            root:CreateDivider()
            root:CreateButton(L.LIST_RENAME, function() W.AskRename(l.key) end)
            root:CreateButton(L.LIST_DELETE, function() W.AskDelete(l.key) end)
        end)
    end

    local function routeMenu(key, owner)
        local r, T = Y.Route(key), ns.Routes
        if not r or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(r.name)
            root:CreateCheckbox(L.MAP_SHOWN, function() return Y.IsOn(key) end, function() Y.SetOn(key, not Y.IsOn(key)) end)
            root:CreateCheckbox(L.ROUTE_GUIDE, function() return T.Guided() == r.key end,
                function() T.SetGuide(T.Guided() ~= r.key and r.key or nil) end)
            if T.Recording() == r then
                root:CreateButton(L.ROUTE_STOP, function() T.Finish() end)
            else
                root:CreateButton(L.ROUTE_RESUME, function() T.Resume(r.key) end)
                root:CreateButton(L.ROUTE_MIX, function() ns.ShowRouteMix(r.key) end)
            end
            root:CreateButton(L.ROUTE_EXPORT, function() ns.ShowRouteText(r.key) end)
            root:CreateDivider()
            root:CreateButton(L.LIST_RENAME, function() T.AskRename(r.key) end)
            root:CreateButton(L.LIST_DELETE, function() T.AskDelete(r.key) end)
        end)
    end

    return {
        OnSelect = function() show() end,
        header = header,
        State = function() return { current = current, query = query, scroll = scroll:GetVerticalScroll() } end,
        Restore = function(state)
            current, query, adding = state.current or current, state.query or "", false
            header.filter:Fill(query)
            show()
            scroll:SetVerticalScroll(state.scroll or 0)
        end,
        NavItems = function()
            local items, part = {}, nil
            ns.db.mapFold = ns.db.mapFold or {}
            local function header(key, text)
                part = { kind = "header", text = text, key = "part:" .. key, folded = ns.db.mapFold[key] == true, boxes = true,
                    tip = L.MAP_NAV_PART_TIP }
                items[#items + 1] = part
            end
            -- all of its entries looked at: the box of the part; folded, they stay out
            local function shut()
                local from, boxes = nil, {}
                for i, it in ipairs(items) do
                    if it == part then from = i elseif from and it.check ~= nil then boxes[#boxes + 1] = { on = it.check } end
                end
                if #boxes > 0 then part.check = stateOf(boxes) end
                for i = part.folded and #items or 0, from + 1, -1 do items[i] = nil end
            end
            header("kinds", L.TAB_MAP)
            for _, k in ipairs(Y.KINDS) do
                items[#items + 1] = { key = k, text = Y.Name(k), active = current == k, check = Y.IsOn(k), tip = L.MAP_NAV_TIP }
            end
            shut()
            header("lists", L.NAV_MY_LISTS)
            local lists = W.Lists()
            for _, l in ipairs(lists) do
                local key, n = "l:" .. l.key, W.CountAll(l)
                items[#items + 1] = { key = key, text = n > 0 and L.SEARCH_CAT_COUNT:format(l.name, n) or l.name,
                    active = current == key, check = Y.IsOn(key), tip = n > 0 and L.MAP_NAV_LIST_TIP or L.MAP_LIST_EMPTY }
            end
            if #lists < W.MAX_LISTS then
                items[#items + 1] = { key = "new", text = "|cff9d9d9d+ " .. L.LIST_NEW .. "|r", tip = L.MAP_NAV_NEW_TIP }
            end
            shut()
            header("routes", L.NAV_MY_ROUTES)
            local now = ns.Routes.Recording()
            for _, r in ipairs(ns.Routes.List()) do
                local key = "r:" .. r.key
                items[#items + 1] = { key = key, text = L.SEARCH_CAT_COUNT:format(r.name, #r.pts), active = current == key,
                    check = Y.IsOn(key), tip = L.ROUTE_NAV_TIP }
            end
            if now then
                items[#items + 1] = { key = "routestop", text = "|cffff5050" .. L.ROUTE_STOP .. "|r", tip = L.ROUTE_STOP_TIP:format(now.name) }
            elseif #ns.Routes.List() < ns.Routes.MAX then
                items[#items + 1] = { key = "routenew", text = "|cff9d9d9d+ " .. L.ROUTE_NEW .. "|r", tip = L.ROUTE_NEW_TIP }
            end
            if #ns.Routes.List() < ns.Routes.MAX then
                items[#items + 1] = { key = "routeadd", text = "|cff9d9d9d+ " .. L.ROUTE_IMPORT .. "|r", tip = L.ROUTE_IMPORT_TIP }
            end
            shut()
            if part.folded and now then -- how to end it stays there
                items[#items + 1] = { key = "routestop", text = "|cffff5050" .. L.ROUTE_STOP .. "|r", tip = L.ROUTE_STOP_TIP:format(now.name) }
            end
            for _, it in ipairs(items) do -- ticked, but a route is shown alone
                local alone = it.kind ~= "header" and it.check and ns.Routes.Hider(it.key)
                if alone then it.dim, it.tip = true, L.ROUTE_HIDES:format(alone.name) end
            end
            return items
        end,
        OnNav = function(key)
            if key == "new" then
                W.AskNew(nil, function(k)
                    choose("l:" .. k)
                    adding = true
                    Y.SetOn(current, true)
                    show()
                end, "items")
                return
            end
            local fold = key:match("^part:(.+)")
            if fold then
                ns.db.mapFold[fold] = not ns.db.mapFold[fold] or nil
                return ns.RefreshNav()
            end
            if key == "routenew" then return ns.Routes.Ask(function(k) ns.MapSelect("r:" .. k) show() end) end
            if key == "routestop" then return ns.Routes.Finish() end
            if key == "routeadd" then return ns.ShowRouteImport() end
            choose(key)
            show()
        end,
        OnNavCheck = function(key, on)
            local part = key:match("^part:(.+)")
            if not part then return Y.SetOn(key, on) end
            local keys = {}
            if part == "kinds" then
                for _, k in ipairs(Y.KINDS) do keys[#keys + 1] = k end
            else
                for _, l in ipairs(part == "lists" and W.Lists() or ns.Routes.List()) do
                    keys[#keys + 1] = (part == "lists" and "l:" or "r:") .. l.key
                end
            end
            Y.SetAllOn(keys, on)
        end,
        OnNavMenu = function(key, owner) if key then (Y.Route(key) and routeMenu or listMenu)(key, owner) end end,
    }
end

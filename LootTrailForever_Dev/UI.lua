local ADDON, ns = ...

-- Shared widgets, built from templates present on the Forever client
-- (the same ones Forever addons such as LFGForever use).

-- Create a frame from the first template that exists.
function ns.CreateWithTemplate(frameType, parent, templates)
    for _, template in ipairs(templates) do
        local ok, f = pcall(CreateFrame, frameType, nil, parent, template)
        if ok and f then
            return f, template
        end
    end
    return CreateFrame(frameType, nil, parent), nil
end

-- A search box of the game's look: its grey words say what it searches
-- (box:SetHint). box.onText(text) runs when the player types in it or empties
-- it, not when the addon fills it (box:Fill).
function ns.NewSearchBox(parent, width)
    local box = ns.CreateWithTemplate("EditBox", parent, { "SearchBoxTemplate", "InputBoxTemplate" })
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    local known = ""
    function box:SetHint(text)
        self.hint = text
        if self.Instructions then
            self.Instructions:SetWordWrap(false)
            self.Instructions:SetText(text)
        end
    end
    function box:Fill(text)
        text = text or ""
        if text == known and text == (self:GetText() or "") then return end
        known = text
        self:SetText(text)
    end
    box:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        if text == known then return end
        known = text
        if self.onText then self.onText(text) end
    end)
    return box
end

local scrollBarCount = 0

-- ---------------------------------------------------------------------------
-- The game's minimal scroll bar (MinimalScrollBar's look: a thin dark track,
-- a bronze thumb, a small chevron at either end), drawn from the game's own
-- art on a plain Slider: every list keeps its own scrolling (the slider's
-- value and range, its ScrollUpButton and ScrollDownButton as the older
-- template's). nil when the client lacks the art: the caller keeps the older
-- bar. The caller anchors the slider (the track); the chevrons sit just
-- outside it, ns.SCROLLBAR_ARROW_H above and below. bar.scrollStep: what a
-- chevron click or a wheel notch moves. bar:SetThumbRatio(r): the thumb's
-- share of the track (what is seen / all); 1 or more hides it.
-- ---------------------------------------------------------------------------

ns.SCROLLBAR_ARROW_H = 14 -- room above and below the track for the chevrons
local BAR_W, MIN_THUMB = 8, 20

local function atlasTexture(parent, layer, atlas, useSize)
    local t = parent:CreateTexture(nil, layer)
    if ns.SetAtlas(t, atlas, useSize) then return t end
    t:Hide()
    return nil
end

local function hasAtlas(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil
end

-- Three pieces of `parent` from `region`'s top to its bottom: the ends at
-- their size, the middle stretched. nil if one is missing.
local function threePiece(parent, region, layer, top, middle, bottom)
    local a = atlasTexture(parent, layer, top, true)
    local c = atlasTexture(parent, layer, bottom, true)
    local m = atlasTexture(parent, layer, middle, false)
    if not (a and m and c) then return nil end
    a:SetPoint("TOP", region, "TOP", 0, 0)
    c:SetPoint("BOTTOM", region, "BOTTOM", 0, 0)
    m:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, 0)
    m:SetPoint("BOTTOMRIGHT", c, "TOPRIGHT", 0, 0)
    return { a, m, c }
end

-- A chevron: the art, brighter under the pointer, greyed when it cannot move.
local function chevron(bar, up)
    local atlas = up and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom"
    local b = CreateFrame("Button", nil, bar)
    b:SetSize(17, 11)
    local normal = atlasTexture(b, "ARTWORK", atlas, false)
    normal:SetAllPoints()
    local over = atlasTexture(b, "HIGHLIGHT", hasAtlas(atlas .. "-over") and atlas .. "-over" or atlas, false)
    over:SetAllPoints()
    if not hasAtlas(atlas .. "-over") then over:SetBlendMode("ADD") over:SetAlpha(0.5) end
    local down = hasAtlas(atlas .. "-down") and atlas .. "-down" or nil
    b:SetScript("OnMouseDown", function(self)
        if not self:IsEnabled() then return end
        if down then
            ns.SetAtlas(normal, down, false)
        else -- pressed in: a pixel lower
            normal:ClearAllPoints()
            normal:SetPoint("TOPLEFT", 0, -1)
            normal:SetPoint("BOTTOMRIGHT", 0, -1)
        end
    end)
    b:SetScript("OnMouseUp", function()
        ns.SetAtlas(normal, atlas, false)
        normal:ClearAllPoints()
        normal:SetAllPoints()
    end)
    hooksecurefunc(b, "SetEnabled", function(self, on)
        normal:SetDesaturated(not on)
        normal:SetAlpha(on and 1 or 0.4)
    end)
    b:SetScript("OnClick", function()
        local step = bar.scrollStep or 1
        bar:SetValue(bar:GetValue() + (up and -step or step))
        if PlaySound and SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON then PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON) end
    end)
    if up then
        b:SetPoint("BOTTOM", bar, "TOP", 0, 2)
    else
        b:SetPoint("TOP", bar, "BOTTOM", 0, -2)
    end
    return b
end

function ns.MinimalScrollBar(parent)
    if not (hasAtlas("minimal-scrollbar-track-top") and hasAtlas("minimal-scrollbar-small-thumb-top")
        and hasAtlas("minimal-scrollbar-arrow-top") and hasAtlas("minimal-scrollbar-arrow-bottom")) then
        return nil
    end
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(BAR_W)
    bar:EnableMouse(true)
    if not threePiece(bar, bar, "BACKGROUND", "minimal-scrollbar-track-top",
        "!minimal-scrollbar-track-middle", "minimal-scrollbar-track-bottom") then
        bar:Hide()
        return nil
    end
    -- the slider moves an empty thumb; the art follows it
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(0, 0, 0, 0)
    thumb:SetSize(BAR_W, MIN_THUMB)
    bar:SetThumbTexture(thumb)
    local pieces = threePiece(bar, thumb, "ARTWORK", "minimal-scrollbar-small-thumb-top",
        "minimal-scrollbar-small-thumb-middle", "minimal-scrollbar-small-thumb-bottom")
    if not pieces then
        bar:Hide()
        return nil
    end
    local ratio, hot = 1, false
    local function look()
        for _, piece in ipairs(pieces) do
            piece:SetShown(ratio < 1)
            piece:SetAlpha(hot and 1 or 0.85)
        end
    end
    function bar:SetThumbRatio(r)
        ratio = r or 1
        local h = self:GetHeight() or 0
        thumb:SetHeight(math.max(MIN_THUMB, math.min(h, h * math.min(1, ratio))))
        look()
    end
    bar:SetScript("OnEnter", function() hot = true look() end)
    bar:SetScript("OnLeave", function() hot = false look() end)
    bar:SetScript("OnSizeChanged", function(self) self:SetThumbRatio(ratio) end)
    bar.ScrollUpButton = chevron(bar, true)
    bar.ScrollDownButton = chevron(bar, false)
    bar:SetValueStep(1)
    bar:SetMinMaxValues(0, 0)
    bar:SetValue(0)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(self:GetValue() - delta * (self.scrollStep or 1))
    end)
    look()
    return bar
end

-- A scroll frame with that bar on its right (gap: from the frame's right
-- edge to the bar's), following it both ways; the older template's when the
-- client lacks the art. scroll.ScrollBar is the bar either way. step: what a
-- chevron click moves (the caller sets the wheel).
function ns.NewScrollFrame(parent, name, step, gap)
    local bar = ns.MinimalScrollBar(parent)
    if not bar then
        local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
        if scroll.ScrollBar and step then scroll.ScrollBar.scrollStep = step end
        return scroll
    end
    local scroll = CreateFrame("ScrollFrame", name, parent)
    scroll.ScrollBar = bar
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", gap or 10, -ns.SCROLLBAR_ARROW_H)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", gap or 10, ns.SCROLLBAR_ARROW_H)
    bar.scrollStep = step or 20
    local syncing = false
    local function follow()
        local range = scroll:GetVerticalScrollRange() or 0
        local v = math.max(0, math.min(range, scroll:GetVerticalScroll() or 0))
        local h = scroll:GetHeight() or 0
        syncing = true
        bar:SetMinMaxValues(0, range)
        bar:SetValue(v)
        syncing = false
        bar:SetThumbRatio(h > 0 and h / (h + range) or 1)
        bar.ScrollUpButton:SetEnabled(v > 0.5)
        bar.ScrollDownButton:SetEnabled(v < range - 0.5)
    end
    bar:SetScript("OnValueChanged", function(_, v)
        if not syncing then scroll:SetVerticalScroll(v) end
    end)
    scroll:HookScript("OnVerticalScroll", follow)
    scroll:HookScript("OnScrollRangeChanged", follow)
    scroll:HookScript("OnSizeChanged", follow)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * bar.scrollStep)))
    end)
    follow()
    return scroll
end

-- The light behind a line on two (r, g, b, alpha: another one), its corners
-- round: a texture cut in nine, its corners never stretched. Plain when the game
-- has not seen the file yet (added while it runs).
local BAND, CORNER = 0.05, 8
ns.BAND_ALPHA = BAND
function ns.SetBand(t, r, g, b, alpha)
    r, g, b, alpha = r or 1, g or 1, b or 1, alpha or BAND
    if t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\Round") == false then
        t:SetColorTexture(r, g, b, alpha)
        return
    end
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(CORNER, CORNER, CORNER, CORNER) end
    t:SetVertexColor(r, g, b, alpha)
end

-- A badge: a short text on a light with round corners. SetChip gives its width
-- (0: no text, hidden); tinted: the light takes the text's color, else dark.
function ns.NewChip(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(18)
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints()
    c.text = c:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    c.text:SetPoint("CENTER", 0, 0)
    c:Hide()
    return c
end

function ns.SetChip(c, text, r, g, b, tinted)
    if not text then
        c:Hide()
        return 0
    end
    c.text:SetText(text)
    c.text:SetTextColor(r, g, b)
    if tinted then ns.SetBand(c.bg, r, g, b, 0.18) else ns.SetBand(c.bg, 0.04, 0.04, 0.05, 0.7) end
    local w = math.ceil(c.text:GetStringWidth() or 40) + 12
    c:SetWidth(w)
    c:Show()
    return w
end

-- A light shown while the mouse is on a button, or while it is kept lit
-- (b:KeepLit(true)). Not the game's HIGHLIGHT layer: that one is drawn over the
-- button's pictures, their borders and its texts. Asked once the button's own
-- OnEnter and OnLeave are set (they would take its place).
function ns.LightOnHover(b, t)
    local over, kept = false, false
    local function light() t:SetShown(over or kept) end
    b:HookScript("OnEnter", function() over = true light() end)
    b:HookScript("OnLeave", function() over = false light() end)
    b:HookScript("OnHide", function() over = false light() end)
    function b:KeepLit(on) kept = on == true light() end
    t:Hide()
    b.hl = t
end

-- That light for a line or a card: gold (another color: r, g, b), its corners
-- round, behind all the rest, `inset` from the edges (a card's border).
function ns.SetHover(b, alpha, inset, r, g, bl)
    local t = b:CreateTexture(nil, "BACKGROUND", nil, 1) -- over the light of a line on two
    inset = inset or 0
    t:SetPoint("TOPLEFT", b, "TOPLEFT", inset, -inset)
    t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -inset, inset)
    ns.SetBand(t, r or 1, g or 0.82, bl or 0.2, alpha or 0.1)
    ns.LightOnHover(b, t)
end

-- ---------------------------------------------------------------------------
-- Virtual list: a fixed set of row buttons drawn over a data array.
-- opts.setRow(row, item) fills a row; a row has .icon, .text, .right.
-- opts.onEnter / onLeave / onClick(row, mouseButton) get the row (row.item).
-- opts.striped(item): every other of those rows is tinted, from the first one
-- under each title, so that the eye keeps to the line up to its right end.
-- "each": the light is on all of them, setRow says how clear.
-- ---------------------------------------------------------------------------

function ns.CreateScrollList(parent, opts)
    local rowH = opts.rowHeight or 18
    local S = { data = {}, offset = 0, rows = {}, visible = 0 }
    local tinted = {} -- by index in S.data

    local list = CreateFrame("Frame", nil, parent)
    S.frame = list

    -- The game's minimal scroll bar (ns.MinimalScrollBar); without its art,
    -- the older one with arrows: that one needs a global name, its buttons
    -- are named after it.
    local slider = ns.MinimalScrollBar(parent)
    local native = slider ~= nil
    local ok, older
    if not native then
        scrollBarCount = scrollBarCount + 1
        ok, older = pcall(CreateFrame, "Slider", opts.name or ("LootTrailForeverScrollBar" .. scrollBarCount),
            parent, "UIPanelScrollBarTemplate")
    end
    if native then
        slider:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, -ns.SCROLLBAR_ARROW_H)
        slider:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 10, ns.SCROLLBAR_ARROW_H)
        slider.scrollStep = 1 -- one row per chevron click
    elseif ok and older and older.ScrollUpButton then
        native, slider = true, older
        slider:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, -16)
        slider:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 16)
        slider.scrollStep = 1 -- one row per arrow click
    else
        slider = CreateFrame("Slider", nil, parent)
        slider:SetOrientation("VERTICAL")
        slider:SetWidth(12)
        slider:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
        slider:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
        local track = slider:CreateTexture(nil, "BACKGROUND")
        track:SetAllPoints()
        track:SetColorTexture(0, 0, 0, 0.3)
        local thumb = slider:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
        thumb:SetSize(16, 24)
        slider:SetThumbTexture(thumb)
    end
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    slider:SetMinMaxValues(0, 0)
    slider:SetValue(0)
    slider:SetShown(native)
    S.slider = slider

    -- The whole list, its bar too (it is not inside the list's frame).
    function S:SetShown(on)
        list:SetShown(on)
        if native then
            slider:SetShown(on)
        elseif not on then
            slider:Hide()
        end
    end

    -- An item takes one row, or more (opts.units: a name over its details).
    local function units(item)
        return opts.units and opts.units(item) or 1
    end

    -- The first item that lets the last ones fill the list (0-based).
    local function maxOffset()
        local used, i = 0, #S.data
        while i >= 1 do
            used = used + units(S.data[i])
            if used > S.visible then return i end
            i = i - 1
        end
        return 0
    end

    -- Native bar: always shown, as on the settings page; the arrows grey out
    -- at either end and the thumb hides when everything fits.
    local function updateButtons()
        if not native then return end
        local m = maxOffset()
        slider.ScrollUpButton:SetEnabled(S.offset > 0)
        slider.ScrollDownButton:SetEnabled(S.offset < m)
        if slider.SetThumbRatio then
            slider:SetThumbRatio(S.visible / math.max(1, S.visible + m))
        else
            local thumb = slider:GetThumbTexture()
            if thumb then thumb:SetShown(m > 0) end
        end
    end

    -- A tall item's row is twice as high and covers the next row's place.
    -- The item chosen with the keyboard (S.selected) keeps its highlight.
    function S:Refresh()
        local slot, index = 1, self.offset + 1
        while slot <= self.visible do
            local row, item = self.rows[slot], self.data[index]
            local u = item and units(item) or 1
            if item and slot + u - 1 <= self.visible then
                row:SetHeight(u * rowH)
                row.item = item
                opts.setRow(row, item)
                row.band:SetShown(tinted[index] == true)
                row:KeepLit(index == self.selected)
                row:Show()
                for k = slot + 1, slot + u - 1 do
                    self.rows[k].item = nil
                    self.rows[k]:KeepLit(false)
                    self.rows[k]:Hide()
                end
                slot, index = slot + u, index + 1
            else
                row.item = nil
                row:KeepLit(false)
                row:Hide()
                slot = slot + 1
            end
        end
    end

    -- Choose an item (its index in S.data, nil: none) and bring it in view.
    function S:Select(index)
        self.selected = index
        if index then
            -- room for half the rows at least (an item takes one or two)
            local room = math.max(1, math.floor(self.visible / 2))
            if index - 1 < self.offset then
                self:ScrollTo(index - 1)
            elseif index > self.offset + room then
                self:ScrollTo(index - room)
            end
        end
        self:Refresh()
    end

    function S:ScrollTo(v)
        v = math.max(0, math.min(maxOffset(), math.floor(v + 0.5)))
        if slider:IsShown() then
            slider:SetValue(v)
        elseif v ~= self.offset then
            self.offset = v
            self:Refresh()
        end
    end

    local function updateSlider()
        local m = maxOffset()
        if S.offset > m then
            S.offset = m
        end
        slider:SetMinMaxValues(0, m)
        slider:SetValue(S.offset)
        slider:SetShown(native or m > 0)
        updateButtons()
    end

    local function layout()
        local h = list:GetHeight() or 0
        local n = math.max(0, math.floor(h / rowH))
        for i = #S.rows + 1, n do
            local b = CreateFrame("Button", nil, list)
            b:SetHeight(rowH)
            b:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
            b:SetPoint("RIGHT", list, "RIGHT", 0, 0)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            if opts.onEnter then b:SetScript("OnEnter", opts.onEnter) end
            if opts.onLeave then b:SetScript("OnLeave", opts.onLeave) end
            if opts.onClick then b:SetScript("OnClick", opts.onClick) end
            ns.SetHover(b, 0.14)

            b.band = b:CreateTexture(nil, "BACKGROUND")
            b.band:SetAllPoints()
            ns.SetBand(b.band)
            b.band:Hide()
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(rowH - 2, rowH - 2)
            b.icon:SetPoint("LEFT", 2, 0)
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.border = b:CreateTexture(nil, "OVERLAY")
            b.border:Hide()

            b.right = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            b.right:SetPoint("RIGHT", -4, 0)
            b.rightBase = opts.rightWidth or 64 -- RowAsEntry widens it for longer text
            b.right:SetWidth(b.rightBase)
            b.right:SetJustifyH("RIGHT")

            b.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            b.text:SetJustifyH("LEFT")
            b.text:SetWordWrap(false)
            -- a tall row's second line (RowAsEntry2): the details, small and grey
            b.sub = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            b.sub:SetJustifyH("LEFT")
            b.sub:SetWordWrap(false)
            b.sub:Hide()
            b.iconBase = rowH - 2
            b:Hide()
            S.rows[i] = b
        end
        for i = n + 1, #S.rows do
            S.rows[i]:Hide()
        end
        S.visible = math.min(n, #S.rows)
        updateSlider()
        S:Refresh()
    end

    function S:SetData(data, keepOffset)
        self.data = data
        self.selected = nil -- new items: nothing chosen yet
        wipe(tinted)
        if opts.striped then
            local n = 0
            for i, item in ipairs(data) do
                n = opts.striped ~= "each" and opts.striped(item) and n + 1 or 0
                tinted[i] = opts.striped == "each" or n % 2 == 1
            end
        end
        if not keepOffset then
            self.offset = 0
        end
        updateSlider()
        self:Refresh()
    end

    slider:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v + 0.5)
        if v ~= S.offset then
            S.offset = v
            S:Refresh()
        end
        updateButtons()
    end)
    local function wheel(_, delta)
        S:ScrollTo(S.offset - delta) -- one row per wheel notch
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", wheel)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", wheel)
    list:SetScript("OnSizeChanged", layout)
    list:SetScript("OnShow", layout)
    return S
end

-- Rows are reused: one that was tall (RowAsEntry2) gets its usual icon
-- back and loses its second line.
local function oneLine(row)
    if row.sub then row.sub:Hide() end
    if row.iconBase then row.icon:SetSize(row.iconBase, row.iconBase) end
    for _, fs in ipairs(row.cols or {}) do fs:Hide() end -- ns.RowColumns
    if row.camp then row.camp:Hide() end -- ns.RowAsCamp (CampsPage.lua)
    for _, l in ipairs(row.asked or {}) do l.text:Hide() l.right:Hide() end -- ns.RowAsVendor
    ns.RowShots(row, nil)
end

-- Items as small icons at the right end of a row: the best a boss gives,
-- what a craft takes. Each answers the mouse on its own.
-- items: { { id, count (a number on it), star }, ... } in order, nil for none;
-- opts: right (px from the row's right edge), room (px they may take), most,
-- onEnter / onClick(icon, mouseButton): icon.item is the entry. The first
-- ones are kept when room lacks, "+3" said before them. Returns what is
-- left of them, to end the texts there (nil: no icon), and the px they take.
local SHOT, SHOT_GAP = 26, 5
local function newShot(row)
    local b = CreateFrame("Button", nil, row)
    b:SetSize(SHOT, SHOT)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.star = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.star:SetTexture("Interface\\Common\\FavoritesIcon")
    b.star:SetSize(14, 14)
    b.star:SetPoint("CENTER", b, "TOPLEFT", 3, -3)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", 1, 1)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

function ns.RowShots(row, items, opts)
    for _, b in ipairs(row.shots or {}) do b:Hide() end
    if row.shotMore then row.shotMore:Hide() end
    if not items or #items == 0 then return nil end
    row.shots = row.shots or {}
    local fit = math.floor(((opts.room or 200) + SHOT_GAP) / (SHOT + SHOT_GAP))
    local n = math.min(#items, opts.most or #items, math.max(1, fit))
    local getIcon = C_Item and C_Item.GetItemIconByID
    local getQuality = C_Item and C_Item.GetItemQualityByID
    for i = 1, n do
        local b, e = row.shots[i], items[i]
        if not b then
            b = newShot(row)
            row.shots[i] = b
        end
        b.item = e
        b.icon:SetTexture(getIcon and getIcon(e.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        ns.SetItemBorder(b.border, b.icon, e.quality or (getQuality and getQuality(e.id)) or 1)
        b.star:SetShown(e.star == true)
        b.count:SetText((e.count or 1) > 1 and e.count or "")
        b:SetScript("OnEnter", opts.onEnter)
        b:SetScript("OnClick", opts.onClick)
        b:ClearAllPoints()
        b:SetPoint("RIGHT", row, "RIGHT", -(opts.right or 4) - (n - i) * (SHOT + SHOT_GAP), 0)
        b:Show()
    end
    local taken = n * (SHOT + SHOT_GAP)
    if #items == n then return row.shots[1], taken end
    if not row.shotMore then
        row.shotMore = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    end
    row.shotMore:ClearAllPoints()
    row.shotMore:SetPoint("RIGHT", row.shots[1], "LEFT", -5, 0)
    row.shotMore:SetText("+" .. (#items - n))
    row.shotMore:Show()
    return row.shotMore, taken + 5 + math.ceil(row.shotMore:GetStringWidth() or 16)
end

-- A row laid out as a title or a note: no icon, full width.
function ns.RowAsText(row, text, fontObject, indent)
    oneLine(row)
    row:EnableMouse(false)
    row.icon:Hide()
    row.border:Hide()
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", 2, 0)
    row.right:SetText("")
    if row.rightBase then row.right:SetWidth(row.rightBase) end
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", 2 + (indent or 0), 0)
    row.text:SetPoint("RIGHT", -2, 0)
    row.text:SetFontObject(fontObject or GameFontNormal)
    -- rows are reused: a former section title keeps its forced colour otherwise
    row.text:SetTextColor((fontObject or GameFontNormal):GetTextColor())
    row.text:SetText(text)
end

-- A section title that folds and unfolds on click (+ / - icon).
function ns.RowAsHeader(row, text, collapsed, fontObject, indent)
    oneLine(row)
    row:EnableMouse(true)
    row.border:Hide()
    row.icon:Show()
    row.icon.portraitKey = nil
    row.icon:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up"
        or "Interface\\Buttons\\UI-MinusButton-Up")
    row.icon:SetTexCoord(0, 1, 0, 1)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", 2 + (indent or 0), 0)
    row.right:SetText("")
    if row.rightBase then row.right:SetWidth(row.rightBase) end
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.text:SetPoint("RIGHT", -2, 0)
    local font = fontObject or GameFontNormal
    row.text:SetFontObject(font)
    if collapsed then
        row.text:SetTextColor(0.5, 0.5, 0.5) -- folded titles are greyed
    else
        row.text:SetTextColor(font:GetTextColor())
    end
    row.text:SetText(text)
end

-- The row's icon in its square slot, `x` from the row's left, `size` px.
-- A portrait shrinks inside its ring so the ring fills the slot: every icon
-- takes the same room and the names stay in line. Returns how far the
-- icon sits inside its slot (for what is anchored on its right).
local function placeIcon(row, x, size)
    local inner = size
    if row.ringed then inner = math.floor(size * (ns.RING_FIT or 0.81) + 0.5) end
    local pad = (size - inner) / 2
    row.icon:SetSize(inner, inner)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", x + pad, 0)
    if row.ringed and ns.DrawRing then ns.DrawRing(row.border, row.icon, inner) end
    return pad
end

-- A row laid out with an icon, a label and a right-hand value. `icon` is a
-- texture, nil, or a function(texture) that draws it (a portrait). Every
-- icon gets a frame: an item the inventory-style border of its quality,
-- anything else (a chest, a place...) the same border in bronze, a
-- creature's portrait the header's ring.
function ns.RowAsEntry(row, icon, text, right, quality)
    oneLine(row)
    row:EnableMouse(true)
    row.border:Hide()
    row.ringed = false
    row.text:ClearAllPoints()
    if type(icon) == "function" then
        row.icon:SetTexCoord(0, 1, 0, 1)
        if not icon(row.icon) then -- no portrait known: a question mark, not a hole
            row.icon.portraitKey = nil
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        row.icon:Show()
        row.ringed = true
    elseif icon then
        row.icon.portraitKey = nil
        row.icon:SetTexture(icon)
        -- whole under its frame (see SetItemBorder)
        ns.SetItemBorder(row.border, row.icon, quality ~= nil and quality or "frame")
        row.icon:Show()
    else
        row.icon:Hide()
    end
    local pad = placeIcon(row, 2, row.iconBase or 18)
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 6 + pad, 0)
    row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.text:SetFontObject(GameFontHighlight)
    -- rows are reused: a former section title keeps its forced colour otherwise
    row.text:SetTextColor(GameFontHighlight:GetTextColor())
    row.text:SetText(text)
    row.right:SetText(right or "")
    -- "1 in N" can make it longer than the column: the column grows, the
    -- name gives way (it is cut first, never the chance)
    if row.rightBase then
        local fs = row.right
        local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
        fs:SetWidth(math.max(row.rightBase, math.ceil(w or 0) + 2))
    end
end

-- A tall row (an item of two units in its list): a bigger icon, the name on
-- the first line, its details small and grey under it (as AtlasLoot lays
-- out its items), the value on the right. `indent` moves the icon right.
function ns.RowAsEntry2(row, icon, text, sub, right, quality, indent)
    ns.RowAsEntry(row, icon, text, right, quality)
    local size = math.max(row.iconBase or 18, (row:GetHeight() or 36) - 6)
    local pad = placeIcon(row, 2 + (indent or 0), size)
    row.text:ClearAllPoints()
    row.text:SetPoint("BOTTOMLEFT", row.icon, "RIGHT", 6 + pad, 1)
    row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    if sub and sub ~= "" then
        row.sub:ClearAllPoints()
        row.sub:SetPoint("TOPLEFT", row.icon, "RIGHT", 6 + pad, -2)
        row.sub:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.sub:SetTextColor(0.63, 0.63, 0.63)
        row.sub:SetText(sub)
        row.sub:Show()
    else
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6 + pad, 0)
        row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    end
end

-- A vendor who asks more than money (an item of 2 units + one for each
-- thing asked): the name, then what is asked, each with how far the character
-- is on its right, then the details. All in one row, it is his.
-- lines: { { text, right }, ... }
local VENDOR_ICON, VENDOR_STEP = 30, 17
function ns.RowAsVendor(row, icon, text, lines, sub)
    ns.RowAsEntry(row, icon, text, "")
    placeIcon(row, 2, VENDOR_ICON)
    local x = 2 + VENDOR_ICON + 6
    local y = ((row:GetHeight() or 54) - (#lines + 2) * VENDOR_STEP) / 2 + 2
    local function put(fs, right)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y)
        fs:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4 - right, -y)
        fs:Show()
        y = y + VENDOR_STEP
    end
    put(row.text, 0)
    row.asked = row.asked or {}
    for i, line in ipairs(lines) do
        local l = row.asked[i]
        if not l then
            l = { text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"),
                right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall") }
            l.text:SetJustifyH("LEFT")
            l.text:SetWordWrap(false)
            l.right:SetJustifyH("RIGHT")
            row.asked[i] = l
        end
        l.right:SetText(line.right or "")
        l.right:ClearAllPoints()
        l.right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -y)
        l.right:Show()
        l.text:SetText(line.text)
        put(l.text, line.right and math.ceil(l.right:GetStringWidth() or 0) + 8 or 0)
    end
    row.sub:SetTextColor(0.63, 0.63, 0.63)
    row.sub:SetText(sub)
    put(row.sub, 0)
end

-- The cards of a page: how many side by side, how wide. Two, or one when
-- two would cut their names (a narrow window).
local CARD_MIN = 230
function ns.CardColumns(width, gap)
    local half = math.floor((width - gap) / 2)
    if half < CARD_MIN then return 1, width end
    return 2, half
end

-- Columns, one per database (the comparison of their chances, Loot.lua):
-- against the row's right edge, in place of its value, at the same place
-- on every row; the name and its details give way. `cols`: { { text, r, g,
-- b }, ... } in order, nil for none. Only as many as leave the name
-- NAME_MIN px: the last ones drop (ns.ColumnsFit).
local COL_W, NAME_MIN = 58, 150
function ns.ColumnsFit(row)
    return math.max(2, math.floor(((row:GetWidth() or 0) - NAME_MIN) / COL_W))
end
function ns.RowColumns(row, cols, font)
    row.cols = row.cols or {}
    local n = cols and math.min(#cols, ns.ColumnsFit(row)) or 0
    for i = 1, math.max(n, #row.cols) do
        local fs = row.cols[i]
        if i <= n then
            if not fs then
                fs = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
                fs:SetWidth(COL_W)
                fs:SetJustifyH("RIGHT")
                fs:SetWordWrap(false)
                row.cols[i] = fs
            end
            local c = cols[i]
            fs:SetFontObject(font or GameFontHighlight)
            fs:ClearAllPoints()
            fs:SetPoint("RIGHT", row, "RIGHT", -4 - (n - i) * COL_W, 0)
            fs:SetText(c.text)
            fs:SetTextColor(c.r or 1, c.g or 1, c.b or 1)
            fs:Show()
        elseif fs then
            fs:Hide()
        end
    end
    if n == 0 then return end
    row.right:SetText("")
    -- the name and its details end before the first column
    row.text:SetPoint("RIGHT", row.cols[1], "LEFT", -6, 0)
    if row.sub and row.sub:IsShown() then row.sub:SetPoint("RIGHT", row.cols[1], "LEFT", -6, 0) end
end

-- ---------------------------------------------------------------------------
-- Controls
-- ---------------------------------------------------------------------------

-- A check box with a clickable label.
function ns.CreateCheck(parent, label)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    cb.label:SetText(label)
    cb:SetHitRectInsets(0, -(cb.label:GetStringWidth() + 6), 0, 0)
    return cb
end

-- A box standing for several: "all" ticked, "none", or "some" (its mark
-- greyed). true and false: a plain box.
function ns.SetCheckState(cb, state)
    if state == true then state = "all" elseif not state then state = "none" end
    cb.state = state
    cb:SetChecked(state ~= "none")
    local mark = cb.GetCheckedTexture and cb:GetCheckedTexture()
    if mark then
        mark:SetDesaturated(state == "some")
        mark:SetAlpha(state == "some" and 0.6 or 1)
    end
    mark = cb.GetDisabledCheckedTexture and cb:GetDisabledCheckedTexture()
    if mark then mark:SetAlpha(state == "some" and 0.5 or 1) end
end

-- A family's title on a page of boxes (ListBoxes.lua, MapPane.lua): its box,
-- its name, words on its right (h.right), a fold mark. Its own click folds.
ns.FAMILY_H = 26
function ns.NewFamilyHead(parent, enter, leave)
    local h = CreateFrame("Button", nil, parent)
    h:SetHeight(ns.FAMILY_H)
    h.bg = h:CreateTexture(nil, "BACKGROUND")
    h.bg:SetAllPoints()
    ns.SetBand(h.bg, 0.89, 0.67, 0.45, 0.12)
    h.check = ns.CreateCheck(h, "")
    h.check:SetPoint("LEFT", h, "LEFT", 0, 0)
    h.check.label:SetFontObject(GameFontNormal)
    h.check:SetScript("OnEnter", enter)
    h.check:SetScript("OnLeave", leave)
    h.mark = h:CreateTexture(nil, "ARTWORK")
    h.mark:SetSize(14, 14)
    h.mark:SetPoint("RIGHT", h, "RIGHT", -8, 0)
    return h
end
-- closed: folded or not; nil: it does not fold.
function ns.SetFamilyFold(h, closed, toggle)
    h.mark:SetShown(closed ~= nil)
    h:EnableMouse(closed ~= nil)
    if closed == nil then return end
    h.mark:SetTexture(closed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    h:SetScript("OnClick", toggle)
end

-- A box to read only: greyed, its tooltip still there.
function ns.SetCheckReadOnly(cb, readOnly)
    cb.readOnly = readOnly and true or nil
    cb:SetMotionScriptsWhileDisabled(true)
    cb:SetEnabled(not readOnly)
    cb:SetAlpha(readOnly and 0.65 or 1)
end

-- "Label ........ [-] [ 10 ] [+]": arrows and a number field.
-- get() returns the value, set(v) stores it (already clamped).
function ns.CreateNumberStepper(parent, label, width, lo, hi, get, set)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 24)
    f.label = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.label:SetPoint("LEFT", 0, 0)
    f.label:SetText(label)

    f.plus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.plus:SetSize(26, 22)
    f.plus:SetPoint("RIGHT", 0, 0)
    f.plus:SetText("+")

    f.box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.box:SetSize(36, 20)
    f.box:SetPoint("RIGHT", f.plus, "LEFT", -8, 0)
    f.box:SetAutoFocus(false)
    f.box:SetNumeric(true)
    f.box:SetMaxLetters(3)
    f.box:SetJustifyH("CENTER")

    f.minus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.minus:SetSize(26, 22)
    f.minus:SetPoint("RIGHT", f.box, "LEFT", -8, 0)
    f.minus:SetText("-")

    local function show()
        f.box:SetText(tostring(get()))
    end
    local function apply(v)
        v = tonumber(v)
        if v then
            set(math.max(lo, math.min(hi, math.floor(v))))
        end
        show()
    end
    f.minus:SetScript("OnClick", function() apply(get() - 1) end)
    f.plus:SetScript("OnClick", function() apply(get() + 1) end)
    f.box:SetScript("OnEnterPressed", function(self)
        apply(self:GetText())
        self:ClearFocus()
    end)
    f.box:SetScript("OnEscapePressed", function(self)
        show()
        self:ClearFocus()
    end)
    f.box:SetScript("OnEditFocusLost", function(self)
        apply(self:GetText())
    end)
    f.Refresh = show
    return f
end

-- Set an atlas only if the client has it. Returns true when set.
function ns.SetAtlas(texture, atlas, useAtlasSize)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        texture:SetAtlas(atlas, useAtlasSize)
        return true
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Creature portrait frame, as on Forever's target frame
-- (wow-ui-source, forever branch: Mainline/TargetFrame.xml and
-- Camelot/TargetFrameUtils.lua). The target frame is 232 x 100, its 58 px
-- portrait has its top right corner at (-26, -19).
-- ---------------------------------------------------------------------------

local TARGET_PORTRAIT = 58
-- The round border: Forever's own minimap ring, every pixel kept, with its
-- metal band stretched outwards (tools/make_ring.py): shrunk to the
-- portrait, the game's band is only 2 px wide. 128 px texture; the
-- portrait's edge falls at RING_FILE_INNER, the shadow ends at RING_FILE_OUTER.
local RING_FILE = "Interface\\AddOns\\" .. ADDON .. "\\Media\\PortraitRing"
local RING_FILE_SIZE, RING_FILE_INNER, RING_FILE_OUTER = 128, 51.12, 63
-- Fallback: Forever's minimap ring without its north pointer (the
-- underlay of the rotating minimap, Camelot/Minimap.lua). The 198 px map is
-- centred in it (Mainline/Minimap.xml), so the portrait takes the map's place.
local RING_ATLAS = "UI-HUD-Minimap-Frame-Circle"
local RING_MAP = 198
local RING_W, RING_H = 253, 253 -- defaults when the atlas gives no size
-- Inventory-style border for items, tinted by quality.
local ITEM_BORDER = "Interface\\Common\\WhiteIconFrame"

-- Page header geometry.
local HEADER_H = 58
local PORTRAIT_SIZE, PORTRAIT_X, PORTRAIT_Y = 46, 4, -6
local FRAME_MARGIN = 2 -- the portrait's frame keeps this far from the header's edges
local TITLE_GAP = 12
local FILTER_W = 170 -- the page's own search box, at the end of the title's line
local TITLE_FONTS = { "GameFontHighlightHuge", "GameFontHighlightLarge", "GameFontHighlight" }
if not _G.GameFontHighlightHuge then table.remove(TITLE_FONTS, 1) end
ns.PAGE_HEADER_H = HEADER_H
-- rank (classic-db) -> decoration atlas and offset from the target frame's
-- top right corner (Camelot GetBossPortraitFrameData)
local RANK_DECORATION = {
    [1] = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold", 0, 1 },                -- elite
    [2] = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver-Winged", 8, -7 }, -- rare elite
    [3] = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", 11, -4 },       -- boss
    [4] = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver-Winged", 8, -7 }, -- rare
}

local function atlasInfo(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
end

-- Draw the ring around `portrait`. Returns how far it reaches past its edge.
local function drawRing(tex, portrait, size)
    tex:SetVertexColor(1, 1, 1)
    tex:SetTexCoord(0, 1, 0, 1)
    if tex:SetTexture(RING_FILE) ~= false then
        -- the portrait's edge sits just inside the band, so no gap shows
        local k = (size / 2) / RING_FILE_INNER
        tex:SetSize(RING_FILE_SIZE * k, RING_FILE_SIZE * k)
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", portrait, "CENTER", 0, 0)
        tex:Show()
        return RING_FILE_OUTER * k - size / 2
    end
    local info = atlasInfo(RING_ATLAS)
    if not info then
        tex:Hide()
        return nil
    end
    local w, h = info.width or RING_W, info.height or RING_H
    local k = size / RING_MAP
    tex:SetAtlas(RING_ATLAS)
    tex:SetVertexColor(1, 1, 1)
    tex:SetSize(w * k, h * k)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", portrait, "CENTER", 0, 0)
    tex:Show()
    return (w - RING_MAP) / 2 * k
end
-- for the list rows: the ring around a creature's portrait, and how big the
-- portrait is inside the room the ring fills
ns.DrawRing = drawRing
ns.RING_FIT = RING_FILE_INNER / RING_FILE_OUTER

-- the frame of what is not an item (a chest, a herb, a place...): bronze,
-- apart from every quality's colour
local FRAME_R, FRAME_G, FRAME_B = 0.62, 0.53, 0.38

-- Inventory-style quality border on an icon texture's frame `border`. As on
-- Blizzard's item buttons, the icon shows whole under it: its own dark edge
-- sits under the frame's bevel (a cropped icon left that bevel on bright art).
-- quality "frame": the same border in bronze, for what is not an item.
function ns.SetItemBorder(border, icon, quality)
    if quality == nil then
        border:Hide()
        return
    end
    icon:SetTexCoord(0, 1, 0, 1)
    border:SetTexture(ITEM_BORDER)
    border:ClearAllPoints()
    border:SetAllPoints(icon)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if quality == "frame" then
        border:SetVertexColor(FRAME_R, FRAME_G, FRAME_B)
    elseif c and c.r then
        border:SetVertexColor(c.r, c.g, c.b)
    else
        border:SetVertexColor(1, 1, 1)
    end
    border:Show()
end

-- The elite / rare / boss dragon. Returns how far it reaches right of the
-- portrait (to move the title), or nil when there is none.
local function drawDecoration(tex, portrait, size, rank)
    local d = RANK_DECORATION[rank or 0]
    local info = d and atlasInfo(d[1])
    if not info then
        tex:Hide()
        return nil
    end
    local s = size / TARGET_PORTRAIT
    tex:SetAtlas(d[1])
    tex:SetSize(info.width * s, info.height * s)
    tex:ClearAllPoints()
    local dx, dy = (d[2] + 26) * s, (d[3] + 19) * s
    tex:SetPoint("TOPRIGHT", portrait, "TOPRIGHT", dx, dy)
    tex:Show()
    return math.max(0, dx)
end

-- Page header as on Blizzard's options pages: an optional portrait, a large
-- title, a subtitle and the horizontal divider. HEADER_H px tall. A page
-- may paint a zone behind it (h:SetBand).
local BUTTON_GAP = 6
local MENU_GAP = 14 -- between the menu and the search box: their art goes beyond them, 5 and 3 px
-- The side tabs' pictures (Main.lua), wherever one of these pages is meant: the
-- game's painted icons, each of its own colour to tell the tabs apart.
ns.TAB_ICONS = {
    home = "Interface\\Icons\\INV_Misc_Rune_01",                    -- the hearthstone
    loot = "Interface\\Icons\\Achievement_GuildPerk_MobileBanking", -- an open chest, full of gold
    wish = "Interface\\Icons\\Ability_Hunter_FocusedAim",           -- a target hit
    places = "Interface\\Icons\\Spell_Arcane_PortalStormWind",      -- a portal to somewhere
    rares = "Interface\\Icons\\Achievement_Boss_Onyxia",            -- a dragon, as around a rare's portrait
    map = "Interface\\Icons\\Icon_TreasureMap",
    settings = "Interface\\Icons\\Trade_Engineering",
}
local MAP_ICON, STAR_ICON = ns.TAB_ICONS.map, "Interface\\Common\\FavoritesIcon"
-- The star of what is followed, without the empty edges of its file.
function ns.DrawStar(t, around) -- around: empty space kept on each side, a share of the picture (0.09 at most)
    local a = around or 0
    t:SetTexture(STAR_ICON)
    t:SetTexCoord(0.14 - a, 0.7 + a, 0.09 - a, 0.65 + a)
end
local SMALL_W = 30 -- the second and third buttons in a narrow window: their picture alone
function ns.CreatePageHeader(parent)
    local h = {}
    -- Frame levels: the painting (a frame: it would hide the pane's own
    -- textures and texts), its frame, over them the layer holding the
    -- header's pictures and texts, over all the buttons.
    local base = parent:GetFrameLevel()
    local BAND_LEVEL, BORDER_LEVEL, LAYER_LEVEL, BUTTON_LEVEL = base + 1, base + 3, base + 4, base + 6
    local layer = CreateFrame("Frame", nil, parent)
    layer:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    layer:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    layer:SetHeight(HEADER_H + 2)
    layer:SetFrameLevel(LAYER_LEVEL)
    h.layer = layer
    h.portrait = layer:CreateTexture(nil, "ARTWORK")
    h.portrait:SetSize(PORTRAIT_SIZE, PORTRAIT_SIZE)
    h.portrait:SetPoint("TOPLEFT", parent, "TOPLEFT", PORTRAIT_X, PORTRAIT_Y)
    h.portrait:Hide()
    h.ring = layer:CreateTexture(nil, "OVERLAY")
    h.ring:Hide()
    h.itemBorder = layer:CreateTexture(nil, "OVERLAY")
    h.itemBorder:Hide()
    h.decoration = layer:CreateTexture(nil, "OVERLAY", nil, 1)
    h.decoration:Hide()
    h.reach = 0 -- how far the frame around the portrait reaches to the right

    -- The elite, rare and boss dragons reach far above and left of the
    -- portrait (as on the target frame): with one, the portrait shrinks and
    -- moves just enough for the whole frame to stay inside the header.
    -- Returns the portrait's size, x and y.
    local function fitPortrait(rank)
        local d = RANK_DECORATION[rank or 0]
        local info = d and atlasInfo(d[1])
        if not info then return PORTRAIT_SIZE, PORTRAIT_X, PORTRAIT_Y end
        -- in target frame pixels, from the portrait's top right corner
        local ox, oy = d[2] + 26, d[3] + 19
        local ring = (RING_FILE_OUTER / RING_FILE_INNER - 1) / 2 -- past each edge, per portrait px
        local above = oy / TARGET_PORTRAIT
        local below = math.max((info.height - oy - TARGET_PORTRAIT) / TARGET_PORTRAIT, ring)
        local size = math.min(PORTRAIT_SIZE, math.floor((HEADER_H - 2 * FRAME_MARGIN) / (above + 1 + below)))
        local s = size / TARGET_PORTRAIT
        local left = math.max((info.width - TARGET_PORTRAIT - ox) * s, size * ring)
        return size, math.max(PORTRAIT_X, FRAME_MARGIN + math.ceil(left)), -(FRAME_MARGIN + math.ceil(oy * s))
    end

    -- rank: nil (no frame), else the creature's rank. itemQuality: an item's
    -- quality for its inventory-style border.
    function h:SetPortraitFrame(rank, itemQuality)
        self.reach = 0
        self.ring:Hide()
        self.decoration:Hide()
        local size, x, y = PORTRAIT_SIZE, PORTRAIT_X, PORTRAIT_Y
        if rank ~= nil then size, x, y = fitPortrait(rank) end
        x = x + (self.inset or 0)
        self.size, self.x = size, x
        self.portrait:SetSize(size, size)
        self.portrait:ClearAllPoints()
        self.portrait:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        ns.SetItemBorder(self.itemBorder, self.portrait, itemQuality)
        if rank ~= nil then
            local ring = drawRing(self.ring, self.portrait, size) or 0
            local deco = drawDecoration(self.decoration, self.portrait, size, rank) or 0
            self.reach = math.max(ring, deco)
        end
        self:Layout(self.withPortrait)
    end
    h.title = layer:CreateFontString(nil, "ARTWORK", TITLE_FONTS[1])
    h.title:SetJustifyH("LEFT")
    h.title:SetWordWrap(false)
    h.sub = layer:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    h.sub:SetJustifyH("LEFT")
    -- The portrait and the title answer the mouse: h.onEnter(owner) fills
    -- the tooltip, h.onClick(button) acts (set by the page, nil: inert).
    local function hit(region)
        local f = CreateFrame("Button", nil, parent)
        f:SetAllPoints(region)
        f:SetFrameLevel(BUTTON_LEVEL)
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        f:SetScript("OnEnter", function(self) if h.onEnter then h.onEnter(self) end end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f:SetScript("OnClick", function(_, button) if h.onClick then h.onClick(button) end end)
        return f
    end
    h.portraitHit, h.titleHit = hit(h.portrait), hit(h.title)
    h.sub:SetWordWrap(false)
    h.divider = layer:CreateTexture(nil, "ARTWORK")
    if not ns.SetAtlas(h.divider, "Options_HorizontalDivider") then
        h.divider:SetColorTexture(1, 0.82, 0, 0.25)
    end
    h.divider:SetHeight(2)
    h.divider:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -HEADER_H)
    h.divider:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -HEADER_H)

    -- The red button, at the end of the subtitle's line ("Go there",
    -- "Defaults"): the title's line ends with the page's search box.
    -- Two more may sit on its left: "Follow" beside it (h.third), then "On
    -- the map" (h.second). Their picture alone when their words would cut the
    -- subtitle, the map's first.
    h.button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    h.button:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -35)
    h.second = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    h.third = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    h.third:SetPoint("RIGHT", h.button, "LEFT", -BUTTON_GAP, 0)
    for _, b in ipairs({ h.button, h.second, h.third }) do
        b:SetSize(110, 20)
        b:Hide()
        b:SetFrameLevel(BUTTON_LEVEL)
        b:SetScript("OnEnter", function(self)
            if not self.tip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.label or "", 1, 1, 1)
            GameTooltip:AddLine(self.tip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    for b, icon in pairs({ [h.second] = MAP_ICON, [h.third] = STAR_ICON }) do
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetSize(14, 14)
        b.icon:SetPoint("CENTER")
        if icon == STAR_ICON then
            ns.DrawStar(b.icon)
        else
            b.icon:SetTexture(icon)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        b.icon:Hide()
    end

    -- The menu goes beside the page's search box when there is one: on the
    -- title's line, not under it.
    local function menuBeside(self)
        return self.menu and self.menu:IsShown() and self.filter and self.filter:IsShown()
    end

    -- What the buttons and the menu take on the subtitle's line.
    local function buttonsWidth(self)
        local menu = self.menu and self.menu:IsShown() and not menuBeside(self) and self.menu:GetWidth() + 10 or 0
        if not self.button:IsShown() then return math.max(4, menu) end
        local w = self.button:GetWidth() + 10 + menu
        for _, b in ipairs({ self.second, self.third }) do
            if b:IsShown() then w = w + b:GetWidth() + BUTTON_GAP end
        end
        return w
    end

    local function dressButton(b, small)
        b:SetText(small and "" or b.label)
        b:SetWidth(small and SMALL_W or b.wide)
        b.icon:SetShown(small)
    end

    -- The subtitle up to the buttons, whole: the second one gives way first,
    -- then the third.
    function h:FitSub()
        local inset = self.inset or 0
        local w = parent:GetWidth() or 0
        local need = self.sub:GetUnboundedStringWidth() or 0
        for _, b in ipairs({ self.second, self.third }) do
            if b:IsShown() then dressButton(b, false) end
        end
        for _, b in ipairs({ self.second, self.third }) do
            if b:IsShown() and w > 0 and need > w - (self.titleLeft or 0) - inset - buttonsWidth(self) then
                dressButton(b, true)
            end
        end
        self.second:ClearAllPoints()
        self.second:SetPoint("RIGHT", self.third:IsShown() and self.third or self.button, "LEFT", -BUTTON_GAP, 0)
        self.sub:SetPoint("RIGHT", parent, "RIGHT", -(inset + buttonsWidth(self)), 0)
    end

    -- How the page is sorted: a menu on the left of the page's search box,
    -- else at the end of the subtitle's line (after it, the button when there
    -- is one), so it needs no bar of its own under the title. nil: none.
    function h:SetMenu(dd)
        if self.menu and self.menu ~= dd then self.menu:Hide() end
        self.menu = dd
        if dd then
            dd:SetParent(parent)
            dd:SetFrameLevel(BUTTON_LEVEL)
            dd:Show()
        end
        self:Layout(self.withPortrait)
    end

    local function filterWidth(self) -- what the search box, and the menu beside it, take on the title's line
        if not (self.filter and self.filter:IsShown()) then return 0 end
        return FILTER_W + 14 + (menuBeside(self) and self.menu:GetWidth() + MENU_GAP or 0)
    end

    -- The title in the largest of its fonts that does not cut it. After a new
    -- title, and when the header's width changes.
    function h:FitTitle()
        local w = parent:GetWidth() or 0
        local room = w > 0 and w + (self.titleRight or 0) - (self.titleLeft or 0) or math.huge
        for _, font in ipairs(TITLE_FONTS) do
            self.title:SetFontObject(font)
            if self.unread then break end -- no width to compare: its largest font
            if (self.title:GetUnboundedStringWidth() or 0) <= room then break end
        end
        self.title:SetShadowColor(0, 0, 0, 1)
        self.title:SetShadowOffset(1, -1)
    end

    -- text: may be a name the game hides, which nothing here can measure
    function h:SetTitle(text)
        self.unread = ns.issecret(text)
        self.title:SetText(text)
        self:FitTitle()
    end

    -- The page's own search box: it filters what the page shows (the
    -- window's, at the top, searches everything). hint nil: none.
    function h:SetFilter(hint, onText)
        if hint and not self.filter then
            self.filter = ns.NewSearchBox(parent, FILTER_W)
            self.filter:SetFrameLevel(BUTTON_LEVEL)
        end
        if not self.filter then return end
        if hint then
            self.filter:SetHint(hint)
            if onText then self.filter.onText = onText end
        end
        self.filter:SetShown(hint ~= nil)
        self:Layout(self.withPortrait)
    end

    function h:Layout(withPortrait)
        self.withPortrait = withPortrait
        -- inside the painted band's frame, everything keeps off its edge
        local inset = self.inset or 0
        self.button:ClearAllPoints()
        self.button:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, -35)
        if self.filter then
            self.filter:ClearAllPoints()
            self.filter:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset - 2, -10)
        end
        if self.menu then
            self.menu:ClearAllPoints()
            if menuBeside(self) then
                self.menu:SetPoint("RIGHT", self.filter, "LEFT", -MENU_GAP, 0)
            elseif self.button:IsShown() then
                self.menu:SetPoint("RIGHT", self.button, "LEFT", -BUTTON_GAP, 0)
            else
                self.menu:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset - 4, -30) -- its art goes 3 px beyond it
            end
        end
        -- The title starts after the portrait and whatever frames it.
        local x = inset > 0 and inset + 6 or 0
        if withPortrait then
            x = (self.x or PORTRAIT_X) + (self.size or PORTRAIT_SIZE) + (self.reach or 0) + TITLE_GAP
        end
        local right = -(inset + math.max(4, filterWidth(self)))
        self.portrait:SetShown(withPortrait and true or false)
        if not withPortrait then
            self.ring:Hide()
            self.decoration:Hide()
            self.itemBorder:Hide()
        end
        -- Title and subtitle centred on the portrait's height.
        local top = withPortrait and -9 or -6
        self.titleLeft, self.titleRight = x, right
        self.title:ClearAllPoints()
        self.title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, top)
        self.title:SetPoint("RIGHT", parent, "RIGHT", right, 0)
        self.sub:ClearAllPoints()
        self.sub:SetPoint("TOPLEFT", parent, "TOPLEFT", x, top - 26)
        self:FitSub()
        self:FitTitle()
    end

    -- text nil: no button
    local function setButton(self, b, text, onClick, tip)
        if text then
            b:SetText(text)
            -- the third one, short: its word stays where a wider one would go
            b.label, b.wide = text, math.max(b == self.third and 70 or 96, (b:GetFontString():GetStringWidth() or 0) + 30)
            b:SetWidth(b.wide)
            b:SetScript("OnClick", onClick)
        end
        b:SetShown(text ~= nil)
        b.tip = tip
        self:Layout(self.withPortrait)
    end
    function h:SetButton(...) setButton(self, self.button, ...) end
    -- beside the first one only
    function h:SetSecond(...) setButton(self, self.second, ...) end
    -- lit: its star in gold, else in grey
    function h:SetThird(text, onClick, tip, lit)
        self.third.icon:SetDesaturated(not lit)
        self.third.icon:SetAlpha(lit and 1 or 0.85)
        setButton(self, self.third, text, onClick, tip)
    end

    -- The painted band: a zone's painting behind the header (MapArt.lua),
    -- darkened under the portrait and the texts, lightest on the framed
    -- point, between the texts and the buttons. The idea comes from
    -- Polestar's zone art (GPL-3.0); the code is ours.
    --   h:SetBand({ map, x, y, scale, marker }) / h:SetBand(nil)
    -- x, y: the point to frame on that map (0-1); scale: screen pixels per
    -- map pixel (the map always fills the band's width); marker: the atlas
    -- shown on the point ("spot": a map pin), nil: none.
    h.sub:SetShadowColor(0, 0, 0, 1)
    h.sub:SetShadowOffset(1, -1)
    local SHADE_R, SHADE_G, SHADE_B = 0.04, 0.04, 0.05
    local SPOT_ATLASES = { "Waypoint-MapPin-Untracked", "Waypoint-MapPin-Tracked" }
    local SPOT_FILE = "Interface\\Common\\FavoritesIcon"
    local MARKER_H = 20
    -- each line of the header: the middle of its text, from the top
    local TITLE_MID, SUB_MID = 19, 41

    local function gradient(t, dir, from, to)
        t:SetColorTexture(1, 1, 1, 1)
        if t.SetGradient and CreateColor then
            t:SetGradient(dir, CreateColor(SHADE_R, SHADE_G, SHADE_B, from),
                CreateColor(SHADE_R, SHADE_G, SHADE_B, to))
        else
            t:SetColorTexture(SHADE_R, SHADE_G, SHADE_B, (from + to) / 2)
        end
    end

    -- The band sits in a frame like the Places tab's cards; it reaches a
    -- little below the header (the frame's bottom edge replaces the divider).
    local BAND_H = HEADER_H + 3
    local ART_PAD = 3 -- the painting inside the frame's edge
    local BAND_INSET = 8 -- the portrait and the buttons inside it

    local function band()
        if h.band then return h.band end
        local b = { art = ns.MapArt.Create(parent, 64, BAND_H - 2 * ART_PAD) }
        b.art.frame:SetPoint("TOPLEFT", parent, "TOPLEFT", ART_PAD, -ART_PAD)
        b.art.frame:SetFrameLevel(BAND_LEVEL)
        b.border = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        b.border:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        b.border:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
        b.border:SetHeight(BAND_H)
        b.border:SetFrameLevel(BORDER_LEVEL)
        if b.border.SetBackdrop then
            b.border:SetBackdrop({
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 12,
                insets = { left = ART_PAD, right = ART_PAD, top = ART_PAD, bottom = ART_PAD },
            })
            b.border:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
        end
        -- left of the point: dark under the texts; right of it: a little
        -- darker again under the buttons; along the bottom: darker too
        b.left = layer:CreateTexture(nil, "BACKGROUND")
        b.left:SetPoint("TOPLEFT", b.art.frame, "TOPLEFT")
        b.left:SetPoint("BOTTOMLEFT", b.art.frame, "BOTTOMLEFT")
        gradient(b.left, "HORIZONTAL", 0.82, 0.28)
        b.right = layer:CreateTexture(nil, "BACKGROUND")
        b.right:SetPoint("TOPLEFT", b.left, "TOPRIGHT")
        b.right:SetPoint("BOTTOMRIGHT", b.art.frame, "BOTTOMRIGHT")
        gradient(b.right, "HORIZONTAL", 0.28, 0.6)
        b.fade = layer:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.fade:SetPoint("BOTTOMLEFT", b.art.frame, "BOTTOMLEFT")
        b.fade:SetPoint("BOTTOMRIGHT", b.art.frame, "BOTTOMRIGHT")
        b.fade:SetHeight(math.floor(BAND_H * 0.45))
        gradient(b.fade, "VERTICAL", 0.5, 0)
        b.marker = layer:CreateTexture(nil, "OVERLAY", nil, 2)
        b.marker:Hide()
        h.band = b
        return b
    end

    local function showBand(b, shown)
        b.art.frame:SetShown(shown)
        b.border:SetShown(shown)
        b.left:SetShown(shown)
        b.right:SetShown(shown)
        b.fade:SetShown(shown)
        if not shown then b.marker:Hide() end
        h.divider:SetShown(not shown)
    end

    local function setMarker(t, name)
        for _, a in ipairs(name == "spot" and SPOT_ATLASES or { name }) do
            if ns.SetAtlas(t, a) then
                local info = atlasInfo(a)
                local w = MARKER_H
                if info and info.width and info.height and info.height > 0 then
                    w = math.floor(MARKER_H * info.width / info.height + 0.5)
                end
                t:SetSize(w, MARKER_H)
                return
            end
        end
        t:SetTexture(name == "spot" and SPOT_FILE or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
        t:SetTexCoord(0, 1, 0, 1)
        t:SetSize(MARKER_H - 2, MARKER_H - 2)
    end

    local UNREAD_W = 260 -- a name the game hides: room for a long one
    local function textWidth(fs)
        if fs == h.title and h.unread then return UNREAD_W end
        local t = fs:GetText()
        if not t or t == "" then return 0 end
        local shown = fs:GetWidth()
        return math.min(fs:GetStringWidth() or 0, (shown and shown > 0) and shown or math.huge)
    end

    -- Where the marker may go: on the title's line or the subtitle's,
    -- between the text and the buttons; the roomier one. Left, right and
    -- the line's middle, in px from the header's top left corner.
    local function room(self, w)
        local inset = self.inset or 0
        local x = inset
        if self.withPortrait then
            x = (self.x or PORTRAIT_X) + (self.size or PORTRAIT_SIZE) + (self.reach or 0) + TITLE_GAP
        end
        local top = inset + filterWidth(self)
        local bottom = inset + (self.button:IsShown() and buttonsWidth(self) or 0)
        local l1, r1 = x + textWidth(self.title) + 14, w - top - 14
        local l2, r2 = x + textWidth(self.sub) + 14, w - bottom - 14
        if r1 - l1 >= r2 - l2 then return l1, r1, TITLE_MID end
        return l2, r2, SUB_MID
    end

    function h:PaintBand()
        local spec = self.bandSpec
        if not spec then
            if self.band then showBand(self.band, false) end
            return
        end
        local b = band()
        local w = math.floor(parent:GetWidth() or 0)
        local mapW = ns.MapArt.Width(spec.map)
        if w < 64 or not mapW then -- not laid out yet: OnSizeChanged paints it
            showBand(b, false)
            return
        end
        -- the painting's own size and the point, in its own px
        local aw, ah = w - 2 * ART_PAD, BAND_H - 2 * ART_PAD
        local from, to, mid = room(self, w)
        local roomy = to - from >= MARKER_H + 10
        local fx = (roomy and math.floor((from + to) / 2) or math.floor(w * 0.6)) - ART_PAD
        local fy = (roomy and mid or HEADER_H / 2) - ART_PAD
        ns.MapArt.Resize(b.art, aw, ah)
        local zoom = math.max(1, (spec.scale or 0.8) * mapW / aw)
        local painted = ns.MapArt.Paint(b.art, spec.map, spec.x, spec.y, zoom, fx / aw, fy / ah)
        showBand(b, painted)
        b.marker:Hide()
        if not painted then return end
        b.left:SetWidth(math.max(1, fx))
        -- the marker only where the point really fell (near a map's edge
        -- the painting stops short of centring it)
        local px, py = b.art.pointX + ART_PAD, b.art.pointY + ART_PAD
        if spec.marker and roomy and px >= from + MARKER_H / 2 and px <= to - MARKER_H / 2
            and math.abs(py - mid) <= 4 then
            setMarker(b.marker, spec.marker)
            b.marker:ClearAllPoints()
            b.marker:SetPoint("CENTER", parent, "TOPLEFT", px, -py)
            b.marker:Show()
        end
    end

    -- later: only keep the spec and make room inside the frame (the page
    -- sets its portrait, texts and buttons, then calls h:PaintBand()).
    function h:SetBand(spec, later)
        self.bandSpec = spec
        local inset = spec and BAND_INSET or 0
        if inset ~= (self.inset or 0) then
            self.inset = inset
            self:Layout(self.withPortrait)
        end
        if not later then self:PaintBand() end
    end

    parent:HookScript("OnSizeChanged", function()
        h:FitTitle()
        h:FitSub()
        if h.bandSpec then h:PaintBand() end
    end)

    h:Layout(false)
    return h
end

-- Blizzard's slider with arrows and the value on the right (the options
-- window's mouse speed slider). Falls back to a number stepper.
-- get() returns the value, set(v) stores it (an integer within lo..hi).
function ns.CreateSlider(parent, width, lo, hi, get, set, format)
    local fmt = format or function(v) return tostring(v) end
    local ok, s = pcall(CreateFrame, "Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    if ok and s and s.Init and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
        s:SetSize(width, 20)
        local formatters = {
            [MinimalSliderWithSteppersMixin.Label.Right] = function(v)
                return fmt(math.floor(v + 0.5))
            end,
        }
        s:Init(get(), lo, hi, hi - lo, formatters)
        s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
            v = math.max(lo, math.min(hi, math.floor(v + 0.5)))
            if v ~= get() then set(v) end
        end, s)
        s.Refresh = function() s:SetValue(get()) end
        return s
    end
    local f = ns.CreateNumberStepper(parent, "", width, lo, hi, get, set)
    return f
end

-- Blizzard's dropdown button (WowStyle1DropdownTemplate). nil if missing.
function ns.CreateDropdown(parent, width)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if not ok or not dd then
        return nil
    end
    dd:SetWidth(width)
    return dd
end

-- The game's red cross in f's top right corner. Its template has a level of
-- its own: under a frame of the map's, drawn far above, it would be hidden.
function ns.CreateClose(f, size, x, y, onClick)
    local b = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    b:SetSize(size, size)
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", x, y)
    b:SetFrameLevel(f:GetFrameLevel() + 5)
    b:SetScript("OnClick", onClick)
    return b
end

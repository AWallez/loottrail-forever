local ADDON, ns = ...
local L = ns.L

-- The LootTrail window, built like the game's Options window (Blizzard_
-- SettingsPanel.xml): SettingsFrameTemplate with its translucent background,
-- the inner frame, the category list on the left, Close at the bottom right;
-- and Forever's side tabs on the right edge. Over the pages, on every tab:
-- Back and Forward, and the box that searches everything (a page's own box,
-- at the end of its title's line, filters that page: UI.lua).

local FRAME_NAME = "LootTrailForeverMainFrame"
local WIDTH, HEIGHT = 780, 600
local MIN_W, MIN_H = 700, 460
local MAX_W, MAX_H = 1300, 1100
-- The Options window's own geometry.
local INNER_X, INNER_TOP, INNER_BOTTOM = 17, -64, 40
local NAV_X, NAV_TOP, NAV_W, NAV_BOTTOM = 18, -76, 199, 46
local CONTENT_X, CONTENT_TOP, CONTENT_RIGHT, CONTENT_BOTTOM = NAV_X + NAV_W + 16, -76, -24, 46
local NAV_HEADER_H, NAV_ENTRY_H, NAV_GAP = 30, 26, 18
-- Two pages have no side tab: the search opens from the box over the pages,
-- the history from the "Recent" list of the Loot tab's left column.
-- Their pictures: ns.TAB_ICONS (UI.lua).
local TABS = { { key = "home" }, { key = "loot" }, { key = "wish" }, { key = "places" }, { key = "rares" }, { key = "map" }, { key = "settings" } }

local W = {}

local frame, chrome, ui, nav, navChild, navBar, contentArea, footer, search
local sideTabs, panes, paneObjs, navButtons, insets = {}, {}, {}, {}, {}
local currentTab = "loot"
local quiet = false -- no open / close sound while the window is rebuilt
local suspended = false -- hidden by a fight, to bring back (Combat.lua)

-- Back and Forward, as a browser's. A step is a tab and all its page showed:
-- { tab, key, state, followed }. A pane gives what to keep with obj.State()
-- and shows it again with obj.Restore(state); obj.Where() tells its pages
-- apart (the Loot tab's), obj.Label(state) names one.
local STEPS = 50
local BLANK = "loot:" -- the Loot tab before its first page: nothing to go back to
local back, ahead = {}, {}
local backBtn, aheadBtn
local stepping = false -- inside a step: what it does by the way is no other step
local followed = false -- the page shown only followed the target

local function playSound(kit)
    if SOUNDKIT and SOUNDKIT[kit] and PlaySound then
        PlaySound(SOUNDKIT[kit])
    end
end

-- A framed area whose background follows the opacity setting. Blizzard's
-- inset edge stays hidden (ApplyOpacity): the darkened ground gets the grey
-- edge of the Places cards and the painted band instead, so every page's
-- area ends on a clean line; the darkening keeps inside its round corners.
local INSET_PAD = 3

function ns.NewInset(parent)
    local inset = ns.CreateWithTemplate("Frame", parent, { "InsetFrameTemplate" })
    insets[#insets + 1] = inset
    local edge = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    edge:SetAllPoints(inset)
    if edge.SetBackdrop then
        edge:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = INSET_PAD, right = INSET_PAD, top = INSET_PAD, bottom = INSET_PAD },
        })
        edge:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
    end
    inset.edge = edge
    if inset.Bg then
        inset.Bg:ClearAllPoints()
        inset.Bg:SetPoint("TOPLEFT", inset, "TOPLEFT", INSET_PAD, -INSET_PAD)
        inset.Bg:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -INSET_PAD, INSET_PAD)
    end
    return inset
end

-- ---------------------------------------------------------------------------
-- Inner frame: Blizzard's Options_InnerFrame art, cut in nine so it follows
-- the window size while its left column (list and divider) keeps its width.
-- ---------------------------------------------------------------------------

local INNER_LEFT, INNER_EDGE = 216, 32 -- atlas x of the divider's end; border

local function buildInnerFrame(parent)
    local f = CreateFrame("Frame", nil, parent)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("Options_InnerFrame")
    if not info or not info.width or info.width <= INNER_LEFT + INNER_EDGE then
        -- No art: a plain inset and a line between the list and the page.
        local inset = ns.NewInset(f)
        inset:SetAllPoints(f)
        local line = f:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.18)
        line:SetWidth(1)
        line:SetPoint("TOPLEFT", f, "TOPLEFT", INNER_LEFT - 16, -8) -- where the art draws its own
        line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", INNER_LEFT - 16, 8)
        return f
    end
    local file = info.file or info.filename
    local W, H = info.width, info.height
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local function u(x) return l + (r - l) * x / W end
    local function v(y) return t + (b - t) * y / H end
    local cols = { { 0, INNER_LEFT }, { INNER_LEFT, W - INNER_EDGE }, { W - INNER_EDGE, W } }
    local rows = { { 0, INNER_EDGE }, { INNER_EDGE, H - INNER_EDGE }, { H - INNER_EDGE, H } }
    for ri, row in ipairs(rows) do
        for ci, col in ipairs(cols) do
            local tex = f:CreateTexture(nil, "BORDER")
            tex:SetTexture(file)
            tex:SetTexCoord(u(col[1]), u(col[2]), v(row[1]), v(row[2]))
            -- horizontal extent
            if ci == 1 then
                tex:SetPoint("LEFT", f, "LEFT", 0, 0)
                tex:SetWidth(INNER_LEFT)
            elseif ci == 2 then
                tex:SetPoint("LEFT", f, "LEFT", INNER_LEFT, 0)
                tex:SetPoint("RIGHT", f, "RIGHT", -INNER_EDGE, 0)
            else
                tex:SetPoint("RIGHT", f, "RIGHT", 0, 0)
                tex:SetWidth(INNER_EDGE)
            end
            -- vertical extent
            if ri == 1 then
                tex:SetPoint("TOP", f, "TOP", 0, 0)
                tex:SetHeight(INNER_EDGE)
            elseif ri == 2 then
                tex:SetPoint("TOP", f, "TOP", 0, -INNER_EDGE)
                tex:SetPoint("BOTTOM", f, "BOTTOM", 0, INNER_EDGE)
            else
                tex:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
                tex:SetHeight(INNER_EDGE)
            end
        end
    end
    return f
end

-- The same art without the left column, for a window of one list (the
-- farm window): its right part stretched, the left border the right one
-- mirrored. Without the art: a plain inset.
function ns.PlainInnerFrame(parent)
    local f = CreateFrame("Frame", nil, parent)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("Options_InnerFrame")
    if not info or not info.width or info.width <= INNER_LEFT + INNER_EDGE then
        local inset = ns.NewInset(f)
        inset:SetAllPoints(f)
        return f
    end
    local file = info.file or info.filename
    local W, H = info.width, info.height
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local function u(x) return l + (r - l) * x / W end
    local function v(y) return t + (b - t) * y / H end
    local cols = { { W, W - INNER_EDGE }, { INNER_LEFT, W - INNER_EDGE }, { W - INNER_EDGE, W } }
    local rows = { { 0, INNER_EDGE }, { INNER_EDGE, H - INNER_EDGE }, { H - INNER_EDGE, H } }
    for ri, row in ipairs(rows) do
        for ci, col in ipairs(cols) do
            local tex = f:CreateTexture(nil, "BORDER")
            tex:SetTexture(file)
            tex:SetTexCoord(u(col[1]), u(col[2]), v(row[1]), v(row[2])) -- the first column reversed
            if ci == 1 then
                tex:SetPoint("LEFT", f, "LEFT", 0, 0)
                tex:SetWidth(INNER_EDGE)
            elseif ci == 2 then
                tex:SetPoint("LEFT", f, "LEFT", INNER_EDGE, 0)
                tex:SetPoint("RIGHT", f, "RIGHT", -INNER_EDGE, 0)
            else
                tex:SetPoint("RIGHT", f, "RIGHT", 0, 0)
                tex:SetWidth(INNER_EDGE)
            end
            if ri == 1 then
                tex:SetPoint("TOP", f, "TOP", 0, 0)
                tex:SetHeight(INNER_EDGE)
            elseif ri == 2 then
                tex:SetPoint("TOP", f, "TOP", 0, -INNER_EDGE)
                tex:SetPoint("BOTTOM", f, "BOTTOM", 0, INNER_EDGE)
            else
                tex:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
                tex:SetHeight(INNER_EDGE)
            end
        end
    end
    return f
end

-- The divider's line, as the art draws it (measured in game: 1.7 pixels of a
-- light tan, a third opaque, from just under the inner frame's top border to
-- its bottom one), in a frame the caller centres on its x, as tall as the
-- inner frame: the right side of the column of the left list's scroll bar.
-- A copy cut from the art itself would not do: drawn over the inner frame,
-- its half-transparent fill doubles into a dark band. Without the art: the
-- thin gold line the divider then is.
local function dividerLine(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(2)
    local line = f:CreateTexture(nil, "ARTWORK")
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("Options_InnerFrame")
    if info and info.width and info.width > INNER_LEFT + INNER_EDGE then
        line:SetColorTexture(0.89, 0.67, 0.45, 0.3)
        line:SetWidth(1.7)
        line:SetPoint("TOP", f, "TOP", 0, -2)
        line:SetPoint("BOTTOM", f, "BOTTOM", 0, 2)
    else
        line:SetColorTexture(1, 0.82, 0, 0.18)
        line:SetWidth(1)
        line:SetPoint("TOP", f, "TOP", 0, -8)
        line:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    end
    return f
end

-- ---------------------------------------------------------------------------
-- Left column, as the Options window's category list
-- ---------------------------------------------------------------------------

local openTab, selectTab

-- A title folds what is under it, up to the next one, when it gives itself a
-- name (fold): kept by tab. A title with its own key folds by itself (the map's
-- parts, the followed items).
local function foldTitles(items)
    local out, shut = {}, false
    for _, it in ipairs(items) do
        if it.kind == "header" then
            if it.fold then
                it.key = "fold:" .. currentTab .. ":" .. it.fold
                it.folded = ns.db.navFold[it.key:sub(6)] == true
            end
            shut = it.fold ~= nil and it.folded
            out[#out + 1] = it
        elseif not shut then
            out[#out + 1] = it
        end
    end
    return out
end

local function onNavClick(item)
    local obj = paneObjs[currentTab]
    local fold = item.kind == "header" and item.fold and item.key:sub(6)
    if fold then
        ns.db.navFold[fold] = not ns.db.navFold[fold] or nil
    elseif obj and obj.OnNav then
        obj.OnNav(item.key)
    end
    W.RefreshNav()
end

-- An entry's tooltip (item.tip), its box (item.check: on or off) and its
-- right-click menu (the pane's OnNavCheck and OnNavMenu).
local function navEnter(self)
    local it = self.item
    if not it then return end
    if not it.tip then -- a name the column cuts: whole
        local fs = self.label
        if not (it.key and fs.IsTruncated and fs:IsTruncated()) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(it.text or "", 1, 1, 1)
        GameTooltip:Show()
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText((it.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), 1, 1, 1)
    GameTooltip:AddLine(it.tip, nil, nil, nil, true)
    GameTooltip:Show()
end

-- The column scrolls when its entries do not fit (a short window, many farm
-- lists or settings): the wheel over it, or the game's own scroll bar. The
-- list keeps its look: the bar comes with a column of its own, between the
-- divider and a second line like it (navEdge), and the page on the right
-- moves over by as much, keeping its distance to the line on its left; with
-- nothing to scroll, both go. nav is the scroll frame, navChild holds the
-- entries.
local DIVIDER_X = INNER_X + INNER_LEFT - 16    -- the art's divider line (measured in game)
local NAV_COL_W = 24                           -- from the divider to the second line
local NAV_SHIFT = NAV_COL_W                    -- how far the page moves over
local NAV_BAR_X = DIVIDER_X + NAV_COL_W / 2    -- the bar's middle, halfway between the two lines
local NAV_EDGE_X = DIVIDER_X + NAV_COL_W       -- the second line
local navSync = false   -- the bar is being set from the column: no echo back
local navEdge           -- the second line, right of the bar
local navOver           -- whether the bar's column is there

-- The column at v (clamped), its bar following.
local function setNavScroll(v)
    if not (nav and navBar) then return end
    local range = math.max(0, (navChild:GetHeight() or 0) - (nav:GetHeight() or 0))
    v = math.max(0, math.min(range, v or 0))
    nav:SetVerticalScroll(v)
    -- the bar: its range and value, its thumb's size, its arrows greyed at
    -- either end
    navSync = true
    navBar:SetMinMaxValues(0, range)
    navBar:SetValue(v)
    navSync = false
    if navBar.SetThumbRatio then
        local seen = nav:GetHeight() or 0
        navBar:SetThumbRatio(seen > 0 and seen / (seen + range) or 1)
    end
    if navBar.ScrollUpButton then
        navBar.ScrollUpButton:SetEnabled(v > 0)
        navBar.ScrollDownButton:SetEnabled(v < range)
    end
end

-- Whether the entries fit: if not, the bar and its column show, and the
-- page moves over. After a new list of entries, and when the window's
-- height changes.
local function fitNav()
    if not (nav and navBar and navEdge) then return end
    local seen = nav:GetHeight() or 0
    local total = navChild:GetHeight() or 0
    local over = seen > 0 and total > seen + 0.5
    if over ~= navOver then
        navOver = over
        contentArea:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_X + (over and NAV_SHIFT or 0), CONTENT_TOP)
    end
    navEdge:SetShown(over)
    navBar:SetShown(over)
    setNavScroll(nav:GetVerticalScroll())
end

local function navWheel(_, delta)
    setNavScroll((nav:GetVerticalScroll() or 0) - delta * NAV_ENTRY_H * 2)
end

local function navButton(i)
    local b = navButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, navChild)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.hl = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    if ns.SetAtlas(b.hl, "Options_List_Hover", true) then
        b.hl:SetPoint("LEFT", b, "LEFT", 0, 0)
    else
        b.hl:SetAllPoints()
        ns.SetBand(b.hl, 1, 1, 1, 0.08)
    end
    b.toggle = b:CreateTexture(nil, "ARTWORK")
    b.toggle:SetSize(14, 14)
    b.label = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.check = CreateFrame("CheckButton", nil, b, "UICheckButtonTemplate")
    b.check:SetSize(22, 22)
    b.check:SetPoint("RIGHT", b, "RIGHT", -2, 0)
    if b.check.Text then b.check.Text:SetText("") end
    b.check:SetScript("OnClick", function(self)
        local obj = paneObjs[currentTab]
        local it = b.item
        -- a box that stands for several: from "some", all of them
        if it and obj and obj.OnNavCheck then obj.OnNavCheck(it.key, it.check ~= true and it.check ~= "all") end
        ns.SetCheckState(self, it and it.check) -- until the column is drawn again
    end)
    b.check:SetScript("OnEnter", function() navEnter(b) end)
    b.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.check:Hide()
    b.push = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
    b.push:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.push:SetSize(NAV_W - 20, 22)
    b.push:SetScript("OnClick", function() if b.item then onNavClick(b.item) end end)
    b.push:SetScript("OnEnter", function() navEnter(b) end)
    b.push:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.push:Hide()
    b:SetScript("OnClick", function(self, mouseButton)
        if not self.item then return end
        if mouseButton == "RightButton" then
            local obj = paneObjs[currentTab]
            if obj and obj.OnNavMenu then
                GameTooltip:Hide()
                obj.OnNavMenu(self.item.key, self)
            end
            return
        end
        onNavClick(self.item)
    end)
    b:SetScript("OnEnter", navEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.LightOnHover(b, b.hl)
    navButtons[i] = b
    return b
end

-- An entry's + or -, its right side at x from the entry's `side`; none when it
-- does not fold.
local function foldMark(b, folded, side, x)
    b.toggle:SetShown(folded ~= nil)
    if folded == nil then return end
    b.toggle:SetTexture(folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    b.toggle:ClearAllPoints()
    b.toggle:SetPoint("RIGHT", b, side, x, 0)
end

-- items: { kind = "header", text, fold, boxes, key, folded, check, tip } (fold: foldTitles; boxes: its
-- entries have some, its +/- goes on the left; key and folded: a click on it runs the pane's
-- OnNav; check: a box for all its entries) | { kind = "button", key, text, tip }
-- (a button: a click runs the pane's OnNav) | { key, text, folded = bool|nil, active, indent,
-- check = bool or a state (ns.SetCheckState), dim (ticked, but something hides it) }
function W.RefreshNav()
    if not frame then return end
    local obj = paneObjs[currentTab]
    local items = foldTitles(obj and obj.NavItems and obj.NavItems() or {})
    local y = 0
    for i, it in ipairs(items) do
        local b = navButton(i)
        b.item = it
        b:ClearAllPoints()
        b.label:ClearAllPoints()
        b.bg:ClearAllPoints()
        b.push:SetShown(it.kind == "button")
        if it.kind == "button" then
            b:SetPoint("TOPLEFT", navChild, "TOPLEFT", 0, y)
            b:SetSize(NAV_W, NAV_ENTRY_H)
            b:EnableMouse(false)
            b.bg:Hide()
            b.toggle:Hide()
            b.check:Hide()
            b.push:SetText(it.text)
            y = y - NAV_ENTRY_H
        elseif it.kind == "header" then
            if i > 1 then y = y - NAV_GAP end
            b:SetPoint("TOPLEFT", navChild, "TOPLEFT", 0, y)
            b:SetSize(NAV_W, NAV_HEADER_H)
            b:EnableMouse(it.folded ~= nil)
            if ns.SetAtlas(b.bg, "Options_CategoryHeader_1", true) then
                b.bg:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
            else
                b.bg:SetAllPoints()
                b.bg:SetColorTexture(0.35, 0.22, 0.1, 0.7)
            end
            b.bg:Show()
            -- with a box for all its entries, over theirs: its +/- goes to the left
            local boxed = it.check ~= nil
            local left = it.folded ~= nil and (boxed or it.boxes)
            foldMark(b, it.folded, left and "LEFT" or "RIGHT", left and 24 or -10)
            b.check:SetShown(boxed)
            if boxed then
                ns.SetCheckState(b.check, it.check)
                b.check:SetAlpha(1)
            end
            b.label:SetFontObject(_G.GameFontHighlightMedium or GameFontHighlightLarge)
            b.label:SetPoint("LEFT", b, "LEFT", left and 29 or 12, -1)
            b.label:SetPoint("RIGHT", b, "RIGHT", (boxed or it.folded ~= nil) and -28 or -6, 0)
            y = y - NAV_HEADER_H - 4
        else
            b:SetPoint("TOPLEFT", navChild, "TOPLEFT", 0, y)
            b:SetSize(NAV_W, NAV_ENTRY_H)
            b:EnableMouse(true)
            if it.active and ns.SetAtlas(b.bg, "Options_List_Active", true) then
                b.bg:SetPoint("LEFT", b, "LEFT", 0, 0)
                b.bg:Show()
            else
                b.bg:Hide()
            end
            -- text close to the edge; room for the +/- of a foldable entry
            local x = (it.folded ~= nil and 26 or 12) + (it.indent or 0)
            foldMark(b, it.folded, "LEFT", x - 4)
            -- folded sections are greyed, as in the list
            b.label:SetFontObject(it.active and GameFontHighlight
                or ((it.folded or it.dim) and GameFontDisable) or GameFontNormal)
            b.label:SetPoint("LEFT", b, "LEFT", x, 0)
            if it.check ~= nil then
                ns.SetCheckState(b.check, it.check)
                b.check:SetAlpha(it.dim and 0.45 or 1)
                b.check:Show()
                b.label:SetPoint("RIGHT", b, "RIGHT", -28, 0)
            else
                b.check:Hide()
                b.label:SetPoint("RIGHT", b, "RIGHT", -6, 0)
            end
            y = y - NAV_ENTRY_H
        end
        local text = it.kind == "button" and "" or it.text
        -- on the gold of the entry shown, white: an item's blue or grey is lost there
        if it.active then text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
        b.label:SetText(text)
        b:Show()
    end
    for i = #items + 1, #navButtons do
        navButtons[i]:Hide()
    end
    -- as tall as its entries: the column scrolls when they do not fit
    navChild:SetHeight(math.max(1, -y))
    fitNav()
end

-- ---------------------------------------------------------------------------
-- History tab
-- ---------------------------------------------------------------------------

local GetItemIconByID = C_Item and C_Item.GetItemIconByID
local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID
local history
local historySearch = ""

function ns.Ago(t)
    local d = time() - (t or 0)
    if d < 60 then
        return L.AGO_NOW
    elseif d < 3600 then
        return L.AGO_MIN:format(math.floor(d / 60))
    elseif d < 86400 then
        return L.AGO_HOUR:format(math.floor(d / 3600))
    end
    return date(L.DATE_FMT, t)
end
local ago = ns.Ago

-- Plain name of a subject (no colour), or nil when not loaded yet.
function ns.SubjectName(s)
    local d, db = ns.data, ns.db
    if s.kind == "item" then
        return ns.ItemName(s.id) or (d.itemNames and d.itemNames[s.id]) or ns.Sources.Name("item", s.id)
            or (d.partNames and d.partNames[s.id])
    end
    if s.kind == "zone" then -- fishing
        return ns.AreaName(s.id)
    end
    if s.kind == "place" then -- a dungeon or raid
        return ns.MapName(s.id)
    end
    if s.kind == "area" then -- a zone
        return ns.AreaName(s.id)
    end
    if s.kind == "object" then
        -- the name seen on its tooltip, else the English one, else the id
        return s.name or (db.objectNames and db.objectNames[s.id]) or ns.ObjectLocalName(s.id)
            or (d.objectNames and d.objectNames[s.id]) or ns.Sources.Name("object", s.id)
            or L.OBJECT_NAME:format(s.id)
    end
    -- creatures: the name seen on a tooltip, else the game's, else the
    -- English one, else the id
    return s.name or ns.CreatureName(s.id) or (d.creatureNames and d.creatureNames[s.id])
        or ns.Sources.Name("npc", s.id) or L.NPC_NAME:format(s.id)
end

function ns.SubjectLabel(s)
    if s.kind == "item" then
        local name = ns.SubjectName(s)
        if not name then
            return "|cff808080" .. L.UNKNOWN_ITEM:format(s.id) .. "|r"
        end
        local q = GetItemQualityByID and GetItemQualityByID(s.id)
        return (q and ns.QualityHex(q) or "") .. name .. "|r"
    end
    return ns.SubjectName(s)
end

-- Icon for a subject: an item icon, or a function drawing a portrait (only
-- when the row changes: drawing a portrait renders the model).
function ns.SubjectIcon(s)
    if s.kind == "item" then
        return GetItemIconByID and GetItemIconByID(s.id) or nil
    end
    if s.kind == "object" then
        return ns.ObjectIcon(s.id)
    end
    if s.kind == "zone" then
        return "Interface\\Icons\\Trade_Fishing"
    end
    if s.kind == "place" then
        return ns.PLACE_ICON
    end
    if s.kind == "area" then
        return ns.ZONE_ICON
    end
    return function(tex)
        if tex.portraitKey == s.id then return true end
        local ok = ns.SetNpcPortrait(tex, s.id)
        tex.portraitKey = ok and s.id or nil
        return ok
    end
end

-- "Contains", for the pages' filters: whatever the case and the accents.
function ns.Matches(text, query)
    if not query or query == "" then return true end
    if not text then return false end
    return ns.Fold(text):find(ns.Fold(query), 1, true) ~= nil
end

-- The history by day, after Polestar's lists (GPL-3.0; the code is ours):
-- "Today", "Yesterday", then the weekday and the date over each day's
-- pages; each page on two lines, its name over what and where it is.
local function dayKey(t) return date("%Y-%m-%d", t) end

local function dayText(t)
    local key = dayKey(t)
    if key == dayKey(time()) then return L.DAY_TODAY end
    if key == dayKey(time() - 86400) then return L.DAY_YESTERDAY end
    local name = L.WEEKDAYS[tonumber(date("%w", t)) + 1] or ""
    local day = date(L.DATE_FMT, t)
    if time() - t < 6 * 86400 then
        return (name:sub(1, 1):upper() .. name:sub(2)) .. " " .. day
    end
    return day
end

-- Under a page's name: a creature's place and level, a chest's kind and
-- place, an item's type, a place's type and levels.
local function historyDetails(d)
    if d.kind == "npc" then
        local parts = {}
        parts[#parts + 1] = ns.PlaceText("npc", d.id)
        parts[#parts + 1] = ns.NpcLevelText(d.id)
        return table.concat(parts, " · ")
    elseif d.kind == "object" then
        local parts = { ns.ObjectFacts(d.id) }
        parts[#parts + 1] = ns.PlaceText("object", d.id)
        return table.concat(parts, " · ")
    elseif d.kind == "item" then
        local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInfo then
            local _, itemType, subType = getInfo(d.id)
            if itemType and subType and subType ~= itemType then return itemType .. " · " .. subType end
            return itemType or ""
        end
        return ""
    elseif d.kind == "place" or d.kind == "area" then
        local parts = {}
        parts[#parts + 1] = ns.PlaceTypeText(d)
        parts[#parts + 1] = ns.PlaceLevelText(d)
        return table.concat(parts, " · ")
    end
    return ""
end

local function isPage(d)
    return d.kind ~= "header" and d.kind ~= "note" and d.kind ~= "day"
end

local function historyRow(row, d)
    if d.kind == "header" then
        ns.RowAsHeader(row, d.text, ns.db.collapsed[d.key] == true, GameFontNormal)
    elseif d.kind == "note" then
        ns.RowAsText(row, d.text, GameFontDisableSmall, 22)
    elseif d.kind == "day" then
        ns.RowAsText(row, d.text, GameFontNormalSmall, 22)
    else
        -- an item: the border of its quality (anything else: bronze, or a ring);
        -- on the right the hour, or "5 min ago" within the last hour
        local q = d.kind == "item" and ((GetItemQualityByID and GetItemQualityByID(d.id)) or 1) or nil
        local when = (time() - (d.t or 0) < 3600) and ago(d.t) or date("%H:%M", d.t or 0)
        ns.RowAsEntry2(row, ns.SubjectIcon(d), ns.SubjectLabel(d), historyDetails(d),
            "|cff9d9d9d" .. when .. "|r", q, 22)
    end
end

local function historyEnter(row)
    local s = row.item
    if not s or not isPage(s) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if s.kind == "item" then
        GameTooltip:SetItemByID(s.id)
    elseif ns.IsPlace(s) then
        GameTooltip:AddLine(ns.SubjectLabel(s), 1, 1, 1)
        local details = historyDetails(s)
        if details ~= "" then GameTooltip:AddLine(details, 0.8, 0.8, 0.8, true) end
    else
        GameTooltip:AddLine(ns.SubjectLabel(s), 1, 1, 1)
        local what = s.kind == "npc" and ns.NpcLevelText(s.id) or (s.kind == "object" and ns.ObjectFacts(s.id, nil, true))
        if what then
            GameTooltip:AddLine(what, 0.8, 0.8, 0.8)
        end
        local place = ns.PlaceText(s.kind, s.id, "all")
        if place then
            GameTooltip:AddLine(place, 0.8, 0.8, 0.8, true)
        end
    end
    if s.t then GameTooltip:AddLine(date(L.DATE_FMT, s.t) .. " " .. date("%H:%M", s.t), 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(L.HIST_CLICK, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- Rows of the history list (both styles), filtered by `search`.
function ns.HistoryRows(search)
    local data = {}
    local function section(key, titleFmt, list)
        local shown = {}
        for _, s in ipairs(list) do
            if ns.Matches(ns.SubjectName(s), search) then
                shown[#shown + 1] = s
            end
        end
        data[#data + 1] = { kind = "header", key = key, text = titleFmt:format(#shown) }
        if ns.db.collapsed[key] then return end
        if #shown == 0 then
            data[#data + 1] = { kind = "note", text = L.HIST_EMPTY }
        end
        -- a title over each day (the list goes newest first)
        local lastDay
        for _, s in ipairs(shown) do
            local day = dayKey(s.t or 0)
            if day ~= lastDay then
                data[#data + 1] = { kind = "day", text = dayText(s.t or 0) }
                lastDay = day
            end
            data[#data + 1] = s
        end
    end
    section("h:viewed", L.HIST_VIEWED, ns.db.history)
    section("h:recent", L.HIST_RECENT, ns.db.recent)
    return data
end

local function refreshHistory(keepOffset)
    history:SetData(ns.HistoryRows(historySearch), keepOffset)
    W.RefreshNav()
end

local function toggleHistory(key)
    ns.db.collapsed[key] = not (ns.db.collapsed[key] == true) or nil
    refreshHistory(true)
    if not ns.db.collapsed[key] then
        for i, d in ipairs(history.data) do
            if d.key == key then
                history:ScrollTo(i - 1)
                break
            end
        end
    end
end

local function historyClick(row)
    local s = row.item
    if not s or s.kind == "note" or s.kind == "day" then return end
    if s.kind == "header" then
        toggleHistory(s.key)
        return
    end
    GameTooltip:Hide()
    ns.OpenWindow({ kind = s.kind, id = s.id, name = s.name })
end

local function buildHistoryPane(pane)
    local header = ns.CreatePageHeader(pane)
    header:SetTitle(L.TAB_HISTORY)
    header.sub:SetText(L.HIST_SUB)
    header:SetButton(L.HIST_CLEAR, ns.ClearHistory)
    header:SetFilter(L.FILTER_HISTORY, function(text)
        historySearch = text
        refreshHistory()
    end)
    local inset = ns.NewInset(pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 8))
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    history = ns.CreateScrollList(inset, {
        name = "LootTrailForeverHistoryScrollBar",
        rowHeight = 20,
        rightWidth = 96,
        -- a page: its name over its place and level
        units = function(d) return isPage(d) and 2 or 1 end,
        striped = isPage,
        setRow = historyRow,
        onEnter = historyEnter,
        onLeave = function() GameTooltip:Hide() end,
        onClick = historyClick,
    })
    history.frame:SetPoint("TOPLEFT", 8, -6)
    history.frame:SetPoint("BOTTOMRIGHT", -24, 6)

    paneObjs.history = {
        header = header,
        OnSelect = function() refreshHistory() end,
        State = function() return { query = historySearch, offset = history.offset } end,
        Restore = function(state)
            historySearch = state.query or ""
            header.filter:Fill(historySearch)
            history.offset = state.offset or 0
            refreshHistory(true)
        end,
        NavItems = function()
            local db = ns.db
            return {
                { kind = "header", fold = "history", text = L.TAB_HISTORY },
                { key = "h:viewed", text = L.HIST_VIEWED:format(#db.history), folded = db.collapsed["h:viewed"] == true },
                { key = "h:recent", text = L.HIST_RECENT:format(#db.recent), folded = db.collapsed["h:recent"] == true },
            }
        end,
        OnNav = toggleHistory,
    }
end

-- ---------------------------------------------------------------------------
-- Settings tab
-- ---------------------------------------------------------------------------

local function buildSettingsPane(pane)
    local header = ns.CreatePageHeader(pane)
    local body = CreateFrame("Frame", nil, pane)
    body:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 6))
    body:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    -- Save sits under the page, in the window's bottom band (right side),
    -- so it never covers a setting; it shows with this tab only.
    local page = ns.BuildSettings(body, 0, function(button)
        button:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -26, 11)
    end)
    local current = "all"

    local function show(key)
        current = key
        page.Show(key)
        local label = L.SET_ALL_PAGE
        for _, s in ipairs(page.sections) do
            if s.key == key then label = s.label end
        end
        header:SetTitle(label)
        header.sub:SetText(key == "all" and L.SETTINGS_SUB or "")
    end
    header:SetButton(L.RESET, function()
        page.Reset(current)
    end)
    local query = ""
    local function filter(text)
        query = text
        page.Search(text)
    end
    header:SetFilter(L.FILTER_SETTINGS, filter)
    show("all")

    paneObjs.settings = {
        header = header,
        State = function() return { current = current, query = query } end,
        Restore = function(state)
            header.filter:Fill(state.query)
            filter(state.query or "")
            show(state.current or "all")
        end,
        IsDirty = page.IsDirty,
        NavItems = function()
            local items = {
                { kind = "header", fold = "settings", text = L.TAB_SETTINGS },
                { key = "all", text = L.SET_ALL_PAGE, active = (current == "all") },
            }
            for _, s in ipairs(page.sections) do
                items[#items + 1] = { key = s.key, text = s.label, active = (s.key == current) }
            end
            return items
        end,
        OnNav = show,
    }
end

-- ---------------------------------------------------------------------------
-- Opacity, title, tabs
-- ---------------------------------------------------------------------------

-- The game's background art is translucent by design. One scale covers it:
--   0 .. 50  : the art fades in, from invisible to the game's translucency;
--   50 .. 100: a solid backing under the art fills in, up to opaque.
-- A window's frame art (chrome) at the opacity setting; returns the art's
-- share (0 to 1), for what else the window draws. The farm window's too.
function ns.ChromeOpacity(chrome)
    local v = math.max(0, math.min(100, ns.db.opacity or 50))
    local art = math.min(1, v / 50)
    local a = math.max(0, (v - 50) / 50)
    local bg = chrome.Bg or chrome.Background
    if bg and bg.SetAlpha then bg:SetAlpha(art) end
    local backing = chrome.lfBacking
    if not backing then
        local host = chrome.Bg or chrome
        backing = host:CreateTexture(nil, "BACKGROUND", nil, -8)
        backing:SetColorTexture(0.06, 0.05, 0.04, 1)
        if chrome.Bg then
            backing:SetAllPoints(chrome.Bg)
        else
            backing:SetPoint("TOPLEFT", chrome, "TOPLEFT", 7, -18)
            backing:SetPoint("BOTTOMRIGHT", chrome, "BOTTOMRIGHT", -3, 3)
        end
        chrome.lfBacking = backing
    end
    backing:SetAlpha(a)
    backing:SetShown(a > 0)
    return art
end

function W.ApplyOpacity()
    if ns.Farm and ns.Farm.ApplyOpacity then ns.Farm.ApplyOpacity() end
    if not frame then return end
    local art = ns.ChromeOpacity(chrome)
    for _, inset in ipairs(insets) do
        if inset.Bg then inset.Bg:SetAlpha(0.35 * art) end
        if inset.NineSlice then inset.NineSlice:Hide() end
    end
end

local function updateHeader()
    if not frame then return end
    local t = chrome.NineSlice and chrome.NineSlice.Text
    if t then
        t:SetText(ns.TITLE)
    elseif chrome.SetTitle then
        chrome:SetTitle(ns.TITLE)
    end
    footer:SetText((currentTab == "loot" or currentTab == "home") and ns.Sources.FooterText() or "")
end

-- Show a tab; with `state` (its obj.State()), as it was then.
openTab = function(key, state)
    local previous = currentTab
    currentTab = key
    -- the window's box shows what the Search tab found; elsewhere it waits,
    -- empty, for another search
    if search and previous == "search" and key ~= "search" then
        search:Fill("")
        search:ClearFocus()
    end
    for k, t in pairs(sideTabs) do
        if t.SetChecked then t:SetChecked(k == key) end
    end
    for k, pane in pairs(panes) do
        pane:SetShown(k == key)
    end
    local obj = paneObjs[key]
    if state and obj and obj.Restore then
        obj.Restore(state)
    elseif obj and obj.OnSelect then
        obj.OnSelect()
    end
    updateHeader()
    -- another tab's list starts at its top
    if nav and previous ~= key then nav:SetVerticalScroll(0) end
    W.RefreshNav()
end

selectTab = function(key)
    ns.Step(function() openTab(key) end)
end

-- ---------------------------------------------------------------------------
-- Back and Forward
-- ---------------------------------------------------------------------------

local function whereNow()
    local obj = paneObjs[currentTab]
    return currentTab .. (obj and obj.Where and (":" .. obj.Where()) or "")
end

local function snapshot()
    local obj = paneObjs[currentTab]
    return { tab = currentTab, key = whereNow(), followed = followed,
        state = obj and obj.State and obj.State() or nil }
end

local function keep(stack, step)
    if step.key == BLANK then return end
    stack[#stack + 1] = step
    if #stack > STEPS then table.remove(stack, 1) end
end

local function updateSteps()
    if not backBtn then return end
    backBtn:SetEnabled(#back > 0)
    aheadBtn:SetEnabled(#ahead > 0)
end

-- Run change(), which may show another tab or page: Back then returns to
-- what was shown before it, as it was. follow: the page only follows the
-- target; the ones that follow in a row are a single step.
function ns.Step(change, follow)
    if stepping or not frame then return change() end
    local from = snapshot()
    stepping = true
    local ok, err = pcall(change)
    stepping = false
    local to = whereNow()
    if to ~= from.key then
        if not (follow and followed) then
            keep(back, from)
            wipe(ahead)
        end
        followed = follow == true
        -- the target is again the page that was being read: nothing to undo
        local last = back[#back]
        if followed and last and last.key == to then
            followed = last.followed
            table.remove(back)
        end
    end
    updateSteps()
    if not ok then error(err, 0) end
end

local function go(from, to)
    local step = table.remove(from)
    if not step then return end
    keep(to, snapshot())
    stepping = true
    local ok, err = pcall(openTab, step.tab, step.state or {})
    stepping = false
    followed = step.followed
    updateSteps()
    if not ok then error(err, 0) end
end

function ns.GoBack() go(back, ahead) end
function ns.GoForward() go(ahead, back) end
-- Is there a step that way (-1: Back, 1: Forward)?
function ns.CanGo(dir) return #(dir < 0 and back or ahead) > 0 end

-- A step's button, over the left column: where it leads on its tooltip.
local function stepButton(dir, text, run)
    local b = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
    b:SetSize((NAV_W - 5) / 2, 22)
    b:SetText(text)
    b:SetScript("OnClick", function()
        GameTooltip:Hide()
        run()
    end)
    b:SetScript("OnEnter", function(self)
        local stack = dir < 0 and back or ahead
        local step = stack[#stack]
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(text, 1, 1, 1)
        if step then
            local obj = paneObjs[step.tab]
            local label = step.state and obj and obj.Label and obj.Label(step.state)
            GameTooltip:AddLine(label or L["TAB_" .. step.tab:upper()], 0.8, 0.8, 0.8)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- a disabled button still shows its tooltip
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    return b
end

local function buildSideTabs()
    local prev
    for _, info in ipairs(TABS) do
        local label = L["TAB_" .. info.key:upper()]
        local ok, t = pcall(CreateFrame, "Frame", nil, frame, "LargeSideTabButtonTemplate")
        if ok and t then
            if t.Icon then
                t.Icon:SetTexture(ns.TAB_ICONS[info.key])
                t.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            end
            if t.SetFillToInterior then t:SetFillToInterior(true) end
            t.tooltipText = label
            if t.SetCustomOnMouseUpHandler then
                t:SetCustomOnMouseUpHandler(function(_, button, upInside)
                    if button == "LeftButton" and upInside then selectTab(info.key) end
                end)
            else
                t:SetScript("OnMouseUp", function() selectTab(info.key) end)
            end
        else
            t = CreateFrame("Button", nil, frame)
            t:SetSize(40, 40)
            local icon = t:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            icon:SetTexture(ns.TAB_ICONS[info.key])
            t:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            t:SetScript("OnClick", function() selectTab(info.key) end)
        end
        if prev then
            t:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -2)
        else
            t:SetPoint("TOPLEFT", frame, "TOPRIGHT", -2, -60)
        end
        sideTabs[info.key] = t
        prev = t
    end
end

-- ---------------------------------------------------------------------------
-- Frame
-- ---------------------------------------------------------------------------

local function savePlace()
    local p, _, rp, x, y = frame:GetPoint()
    ns.db.mainPos = { p, rp, x, y }
    ns.db.mainSize = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
end

-- Another size (db.mainScale; old: the one before): the point it is held by
-- stays where it is, its place being kept in its own scale.
function ns.ApplyScale(old)
    local now, pos = ns.db.mainScale or 100, ns.db.mainPos
    if pos then
        local k = (old or 100) / now
        pos[3], pos[4] = (pos[3] or 0) * k, (pos[4] or 0) * k
    end
    if not frame then return end
    frame:SetScale(now / 100)
    if pos then
        frame:ClearAllPoints()
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    end
end

ns.OnWindowsBack(function()
    ns.db.mainPos, ns.db.mainSize = nil, nil
    if not frame then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER")
    frame:SetSize(WIDTH, HEIGHT)
end)

local function newPane(key)
    local pane = CreateFrame("Frame", nil, contentArea)
    pane:SetAllPoints(contentArea)
    pane:Hide()
    panes[key] = pane
    return pane
end

-- A tab's page, built by build(pane), which returns its object (NavItems,
-- OnNav...). Protected: a page that fails is reported (/loottrail error)
-- and stays empty, the others and the tabs are built all the same.
local function buildPane(key, build)
    local pane = newPane(key)
    ns.Safe(function()
        local obj = build(pane)
        if obj then paneObjs[key] = obj end
    end, "Main.lua (" .. key .. ")")()
end

local function createFrame()
    frame = CreateFrame("Frame", FRAME_NAME, UIParent)
    local size = ns.db.mainSize
    if size then
        frame:SetSize(math.max(MIN_W, size[1]), math.max(MIN_H, size[2]))
    else
        frame:SetSize(WIDTH, HEIGHT)
    end
    frame:SetScale((ns.db.mainScale or 100) / 100)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
    end
    frame:EnableMouse(true)
    frame:Hide()
    if not tContains(UISpecialFrames, FRAME_NAME) then
        tinsert(UISpecialFrames, FRAME_NAME) -- Escape closes it
    end

    local pos = ns.db.mainPos
    if pos then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER")
    end

    chrome = ns.CreateWithTemplate("Frame", frame, {
        "SettingsFrameTemplate", "ButtonFrameTemplate", "BasicFrameTemplateWithInset",
    })
    chrome:SetAllPoints(frame)
    local x = chrome.ClosePanelButton or chrome.CloseButton
    if x then
        x:SetScript("OnClick", function() frame:Hide() end)
    end

    local inner = buildInnerFrame(frame)
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", INNER_X, INNER_TOP)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INNER_X, INNER_BOTTOM)
    inner:SetFrameLevel(chrome:GetFrameLevel() + 5)

    -- Everything else sits above the frame art.
    ui = CreateFrame("Frame", nil, frame)
    ui:SetAllPoints(frame)
    ui:SetFrameLevel(frame:GetFrameLevel() + 20)

    local drag = CreateFrame("Frame", nil, ui)
    drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, 0)
    drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -34, 0)
    drag:SetHeight(24)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        savePlace()
    end)

    -- over the left column: Back and Forward
    backBtn = stepButton(-1, L.NAV_BACK, ns.GoBack)
    backBtn:SetPoint("TOPLEFT", frame, "TOPLEFT", NAV_X, -35)
    aheadBtn = stepButton(1, L.NAV_FORWARD, ns.GoForward)
    aheadBtn:SetPoint("LEFT", backBtn, "RIGHT", 5, 0)
    updateSteps()

    -- over the page: the box that searches everything. Typing in it opens
    -- the Search tab, whatever the page.
    search = ns.NewSearchBox(ui, 240)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_X + 6, -36)
    search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -26, -36)
    search:SetHint(L.SEARCH_HINT)
    frame.search = search
    search:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.TAB_SEARCH, 1, 1, 1)
        GameTooltip:AddLine(L.SEARCH_BOX_TIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    search:HookScript("OnLeave", function() GameTooltip:Hide() end)
    search.onText = function(text)
        local obj = paneObjs.search
        if not obj then return end
        if currentTab == "search" then
            obj.OnSearch(text)
        elseif text ~= "" then
            ns.Step(function() openTab("search", { query = text }) end)
        end
    end
    -- the keyboard in the results: up and down choose, Enter opens
    pcall(search.HookScript, search, "OnArrowPressed", function(_, key)
        local obj = paneObjs.search
        if obj and currentTab == "search" then obj.OnArrow(key) end
    end)
    search:HookScript("OnEnterPressed", function()
        local obj = paneObjs.search
        if not obj then return end
        if currentTab == "search" then obj.OnEnterKey() else selectTab("search") end
    end)

    contentArea = CreateFrame("Frame", nil, ui)
    contentArea:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_X, CONTENT_TOP)
    contentArea:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", CONTENT_RIGHT, CONTENT_BOTTOM)

    -- the left column: a scroll frame (it clips what does not fit)
    nav = CreateFrame("ScrollFrame", nil, ui)
    nav:SetPoint("TOPLEFT", frame, "TOPLEFT", NAV_X, NAV_TOP)
    nav:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", NAV_X, NAV_BOTTOM)
    nav:SetWidth(NAV_W)
    navChild = CreateFrame("Frame", nil, nav)
    navChild:SetSize(NAV_W, 1)
    nav:SetScrollChild(navChild)
    nav:EnableMouseWheel(true)
    -- its bar: the game's minimal one, as every list of the window
    -- (ns.MinimalScrollBar, UI.lua); on a client without its art, the older
    -- one with arrows, or a plain slider with the game's knob.
    navBar = ns.MinimalScrollBar(ui)
    if navBar then
        navBar:SetPoint("TOP", frame, "TOPLEFT", NAV_BAR_X, NAV_TOP - ns.SCROLLBAR_ARROW_H)
        navBar:SetPoint("BOTTOM", frame, "BOTTOMLEFT", NAV_BAR_X, NAV_BOTTOM + ns.SCROLLBAR_ARROW_H)
    else
        -- It needs a global name: its arrows are named after it.
        local ok, bar = pcall(CreateFrame, "Slider", "LootTrailForeverNavScrollBar", ui, "UIPanelScrollBarTemplate")
        if ok and bar and bar.ScrollUpButton then
            navBar = bar
            navBar:SetPoint("TOP", frame, "TOPLEFT", NAV_BAR_X, NAV_TOP - 16)
            navBar:SetPoint("BOTTOM", frame, "BOTTOMLEFT", NAV_BAR_X, NAV_BOTTOM + 16)
        else
            navBar = CreateFrame("Slider", nil, ui)
            navBar:SetOrientation("VERTICAL")
            navBar:SetWidth(16)
            navBar:SetPoint("TOP", frame, "TOPLEFT", NAV_BAR_X, NAV_TOP)
            navBar:SetPoint("BOTTOM", frame, "BOTTOMLEFT", NAV_BAR_X, NAV_BOTTOM)
            local track = navBar:CreateTexture(nil, "BACKGROUND")
            track:SetAllPoints()
            track:SetColorTexture(0, 0, 0, 0.3)
            local thumb = navBar:CreateTexture(nil, "OVERLAY")
            thumb:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
            thumb:SetSize(16, 24)
            navBar:SetThumbTexture(thumb)
        end
    end
    navBar.scrollStep = NAV_ENTRY_H * 2 -- a chevron click: two entries, as a wheel notch
    navBar:SetValueStep(1)
    navBar:SetMinMaxValues(0, 0)
    navBar:SetValue(0)
    navBar:EnableMouseWheel(true)
    navBar:SetScript("OnMouseWheel", navWheel)
    navBar:SetScript("OnValueChanged", function(_, v)
        if not navSync then setNavScroll(v) end
    end)
    -- the wheel over the column: two entries a notch; a new height: do the
    -- entries still fit?
    nav:SetScript("OnMouseWheel", navWheel)
    nav:HookScript("OnSizeChanged", fitNav)
    -- the bar's column: the divider on its left, a copy on its right
    navEdge = dividerLine(ui)
    navEdge:SetPoint("TOP", frame, "TOPLEFT", NAV_EDGE_X, INNER_TOP)
    navEdge:SetPoint("BOTTOM", frame, "BOTTOMLEFT", NAV_EDGE_X, INNER_BOTTOM)
    navEdge:Hide()
    navBar:Hide()
    navOver = false


    footer = ui:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 24, 22)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 22)
    footer:SetJustifyH("LEFT")
    footer:SetWordWrap(false)

    local grip = CreateFrame("Button", nil, ui)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then frame:StartSizing("BOTTOMRIGHT") end
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        savePlace()
    end)

    -- Tabs first: a page that fails to build never takes them away
    buildSideTabs()
    buildPane("home", ns.BuildHomePane)
    buildPane("loot", function(p)
        ns.BuildLootPane(p)
        return ns.LootPane
    end)
    buildPane("search", ns.BuildSearchPane)
    buildPane("places", ns.BuildPlacesPane)
    buildPane("wish", ns.BuildWishPane)
    buildPane("rares", ns.BuildRaresPane)
    buildPane("map", ns.BuildMapPane)
    buildPane("history", buildHistoryPane)   -- these two set paneObjs themselves
    buildPane("settings", buildSettingsPane)

    frame:SetScript("OnShow", function() if not quiet then playSound("IG_CHARACTER_INFO_OPEN") end end)
    frame:SetScript("OnHide", function() if not quiet then playSound("IG_CHARACTER_INFO_CLOSE") end end)
    W.ApplyOpacity()
    updateHeader()
    return frame
end

-- ---------------------------------------------------------------------------
-- Public (called through Window.lua, which picks the style)
-- ---------------------------------------------------------------------------

-- Show the window on `tab`; `before` runs once the frames exist.
function W.Show(tab, before)
    suspended = false -- the player's own opening: nothing to bring back
    local wasShown = frame and frame:IsShown()
    if not frame then
        createFrame()
    end
    if not wasShown then
        ns.Loot.TakeRecentSnapshot()
    end
    ns.Step(function()
        if before then
            before()
        end
        frame:Show()
        -- its first opening, on no page in particular: the first steps
        tab = tab or not (before or ns.db.welcomed) and "home" or currentTab
        openTab(tab)
        if tab == "loot" and not before then
            ns.Loot.EnsureSubject()
        end
    end)
end

-- The addon's language changed (Settings.lua): the window is built again
-- in it, on the same tab, open if it was. The old frames stay hidden.
function W.Rebuild()
    if not frame then return end
    local shown, tab = frame:IsShown(), currentTab
    quiet = true
    frame:Hide()
    frame, chrome, ui, nav, contentArea, footer, search, backing = nil, nil, nil, nil, nil, nil, nil, nil
    navChild, navBar, navEdge, navOver, backBtn, aheadBtn = nil, nil, nil, nil, nil, nil
    sideTabs, panes, paneObjs, navButtons, insets = {}, {}, {}, {}, {}
    if shown then
        W.Show(tab)
    end
    quiet = false
end

function W.CurrentTab()
    return currentTab
end

-- A tab's page (its Restore, its header...), once the window is built.
function ns.MainPane(key)
    return paneObjs[key]
end

-- True when `f` is this window or one of its children.
function W.IsOwnFrame(f)
    if not frame then return false end
    for _ = 1, 25 do
        if not f then return false end
        if f == frame then return true end
        f = f.GetParent and f:GetParent()
    end
    return false
end

function W.Hide()
    if frame then
        frame:Hide()
    end
end

-- Off the screen for a fight, without a sound: true when it was open. Not
-- over settings waiting to be saved: hiding them would ask about them.
function W.Suspend()
    if not (frame and frame:IsShown()) then return false end
    local obj = paneObjs.settings
    if currentTab == "settings" and obj and obj.IsDirty and obj.IsDirty() then return false end
    local owner = GameTooltip.GetOwner and GameTooltip:GetOwner()
    if owner and W.IsOwnFrame(owner) then GameTooltip:Hide() end
    quiet = true
    frame:Hide()
    quiet = false
    suspended = true
    return true
end

-- Back as it was, unless the player opened it meanwhile.
function W.Resume()
    if not (suspended and frame) then return end
    suspended = false
    quiet = true
    frame:Show()
    quiet = false
    if currentTab == "loot" then ns.Loot.Changed(true) end -- names may have arrived
end

function W.IsShowing(tab)
    return frame and frame:IsShown() and (not tab or currentTab == tab) or false
end

function W.RefreshHistory()
    if W.IsShowing("history") then
        refreshHistory(true)
    end
end

-- The window's search box, for the Search tab: the text it shows (this runs
-- no search), and the keyboard in it.
function W.SetSearchText(text)
    if search then search:Fill(text) end
end

function W.FocusSearch()
    if search and search.SetFocus then search:SetFocus() end
end

-- The addon's window API.
ns.ShowMain = W.Show
ns.RebuildMain = W.Rebuild
ns.HideMain = W.Hide
ns.Sources.OnChange(function() updateHeader() end) -- the databases in use, under the Loot tab
ns.SuspendMain = W.Suspend
ns.ResumeMain = W.Resume
ns.IsMainShowing = W.IsShowing
ns.RefreshMain = W.RefreshHistory
ns.RefreshNav = W.RefreshNav
ns.ApplyOpacity = W.ApplyOpacity
ns.IsOwnFrame = W.IsOwnFrame
ns.SetSearchText = W.SetSearchText
ns.FocusSearch = W.FocusSearch

function ns.ToggleMain(tab)
    if W.IsShowing(tab) then
        W.Hide()
    else
        W.Show(tab)
    end
end

-- What the other keys do (Bindings.xml; the window's own: Loot.lua; the farm
-- windows': FarmWindow.lua). None has a key until the player gives it one.
local KEYS = {
    search = function()
        ns.ShowMain()
        ns.FocusSearch()
    end,
    wish = function() ns.ToggleMain("wish") end,
    follow = function() ns.FollowFromContext() end,
    map = function() ns.ToggleMain("map") end,
    points = function()
        local Y = ns.Layers
        Y.Hide(not ns.db.mapHide)
        if ns.db.mapHide then
            ns.Print(L.MAP_HIDDEN_SAY)
            return
        end
        for _, key in ipairs(Y.Keys()) do
            if Y.IsOn(key) and Y.HasAny(key) then
                ns.Print(L.MAP_SHOWN_SAY)
                return
            end
        end
        ns.Print(L.MAP_NOTHING_SAY)
    end,
    route = function() ns.Routes.Command() end,
    pause = function() ns.Routes.PauseKey() end,
}
-- Once the key is over, or its letter would be written in the box it opens.
function LootTrailForever_Key(what)
    if KEYS[what] and ns.db then C_Timer.After(0, ns.Safe(KEYS[what], "Main.lua (key)")) end
end

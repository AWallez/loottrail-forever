local ADDON, ns = ...
local L = ns.L

-- The Places tab, laid out after Polestar's dungeon home (GPL-3.0): the
-- left column (where you are, the places for your level, every place; the
-- zones by level band; the dungeons, raids and battlegrounds apart), and the
-- places as cards two to a row:
-- the zone's painting on top (a dungeon's framed on its entrance, with a
-- marker; MapArt.lua), the name on the painting, under it the facts (levels,
-- where, what it holds) and chips (your level, tough, you are here), and
-- on the painting's corner the followed items found there. A click opens the place's page in the Loot tab; only the cards in view get their
-- painting, the others as they scroll in. The search box looks among all
-- places by name.

local ART_H, CARD_H, GAP, PAD = 72, 116, 12, 3
local BAND_H = 28
local ZOOM_ZONE, ZOOM_ENTRANCE = 1.25, 2.1
local SHOTS_MOST, SHOTS_TIP = 5, 8 -- followed items shown on a card, named in its tooltip
local BANDS = { { 1, 10 }, { 10, 20 }, { 20, 30 }, { 30, 40 }, { 40, 50 }, { 50, 60 } }

local function capital(t)
    return t and (t:sub(1, 1):upper() .. t:sub(2)) or nil
end

-- A place's row (the Search tab): its name, its type or its continent
-- greyed, its levels on the right.
function ns.SetPlaceRow(row, d)
    local s = { kind = d.kind, id = d.id }
    local name = d.name or ns.SubjectName(s) or "?"
    local t = ns.PlaceTypeText(s)
    local text = t and (name .. " |cff808080(" .. t .. ")|r") or name
    ns.RowAsEntry(row, ns.SubjectIcon(s), text, "|cffa0a0a0" .. (ns.PlaceLevelText(s) or "") .. "|r")
end

-- Its tooltip lines (GameTooltip already owned). `d.where`: its zone or
-- continent, `d.marks`: its card's chips ("You are here"...).
function ns.PlaceRowEnter(d)
    local s = { kind = d.kind, id = d.id }
    GameTooltip:AddLine(d.name or ns.SubjectName(s) or "?", 1, 1, 1)
    local t = capital(ns.PlaceTypeText(s))
    if t and d.where and d.where ~= t and d.where ~= ns.PlaceTypeText(s) then t = t .. " · " .. d.where end
    if d.marks and d.marks ~= "" then GameTooltip:AddLine(d.marks, 1, 0.82, 0) end
    if t then GameTooltip:AddLine(t, 0.8, 0.8, 0.8, true) end
    local lvl = ns.PlaceLevelText(s)
    if lvl then GameTooltip:AddLine(lvl, 0.8, 0.8, 0.8) end
    local counts = ns.PlaceCountsText(s)
    if counts ~= "" then GameTooltip:AddLine(counts, 0.8, 0.8, 0.8, true) end
    local items = ns.Wish.InPlace(s) or {}
    if #items > 0 then
        GameTooltip:AddLine(L.PLACE_FOLLOWED, 1, 0.82, 0)
        for i = 1, math.min(SHOTS_TIP, #items) do ns.Wish.TipItem(items[i]) end
        if #items > SHOTS_TIP then
            GameTooltip:AddLine(ns.CountText("MORE_COUNT", #items - SHOTS_TIP), 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddLine(L.PLACE_CLICK, 0.6, 0.6, 0.6)
end

-- ---------------------------------------------------------------------------
-- The places: what each is, where it suits best, how it fits the player
-- ---------------------------------------------------------------------------

local function isRaid(s) return s.kind == "place" and ns.MapTypeText(s.id) == L.PLACE_RAID end
local function isBattleground(s) return s.kind == "place" and ns.MapTypeText(s.id) == L.PLACE_BATTLEGROUND end
local function isDungeon(s) return s.kind == "place" and not isRaid(s) and not isBattleground(s) end

local function bestAt(s)
    local lo, hi = ns.PlaceLevels(s)
    return lo and math.floor((lo + hi) / 2) or nil
end

-- "yours": around the player's level; "tough": above it; nil: not for now.
local function fit(s, level)
    local lo, hi = ns.PlaceLevels(s)
    if not lo then return nil end
    if level < lo - 3 or level > hi + 2 then return nil end
    return (bestAt(s) > level + 3) and "tough" or "yours"
end

local function playerLevel()
    local l = UnitLevel and UnitLevel("player")
    if ns.issecret(l) or type(l) ~= "number" or l < 1 then return 1 end
    return l
end

-- The zones and dungeons around a level (the player's), the closest first,
-- the tough ones last; added to out.
function ns.PlacesForLevel(level, out)
    level, out = level or playerLevel(), out or {}
    local rank = {}
    for _, s in ipairs(ns.EveryPlace()) do
        local f = not isRaid(s) and not isBattleground(s) and fit(s, level)
        if f then
            out[#out + 1] = s
            rank[s] = { f == "tough" and 1 or 0, math.abs(bestAt(s) - level) }
        end
    end
    table.sort(out, function(a, b)
        local ra, rb = rank[a], rank[b]
        if ra[1] ~= rb[1] then return ra[1] < rb[1] end
        if ra[2] ~= rb[2] then return ra[2] < rb[2] end
        return (ns.SubjectName(a) or "") < (ns.SubjectName(b) or "")
    end)
    return out
end

local function bandOf(s)
    local lo = ns.PlaceLevels(s)
    if not lo then return #BANDS end
    return math.max(1, math.min(#BANDS, math.floor(lo / 10) + 1))
end

-- The zone map and point a place's painting frames: a zone whole, a dungeon
-- on its entrance (Data/Maps.lua); nil without one.
local function painting(s)
    local m, x, y, how = ns.MapArt.PlaceSpot(s)
    if m then return m, x, y, how == "zone" and ZOOM_ZONE or ZOOM_ENTRANCE, how == "entrance" end
end

-- Where a place is: a dungeon's zone (its entrance's map), a zone's continent.
local function whereText(s)
    if s.kind == "place" then
        local m = painting(s)
        if m and C_Map and C_Map.GetMapInfo then
            local ok, info = pcall(C_Map.GetMapInfo, m)
            if ok and info and info.name then return info.name end
        end
        return capital(ns.PlaceTypeText(s))
    end
    return ns.PlaceTypeText(s)
end

-- ---------------------------------------------------------------------------
-- Cards
-- ---------------------------------------------------------------------------

-- A followed item on a card: its tooltip, who gives it there; a click, its page.
local function shotEnter(self)
    local e = self.item
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(e.id)
    GameTooltip:AddLine(L.PLACE_SHOT:format(ns.FormatPct(e.p), ns.SubjectName(e.src) or "?") .. ns.Wish.WayText(e),
        0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L.CLICK_ITEM_PAGE, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function shotClick(self, button)
    local e = self.item
    if not e then return end
    if ns.Wish.IsClick(button) then -- follow it, or stop
        ns.Wish.Toggle(e.id)
        return
    end
    if ns.Wish.ItemMenu(self, e.id, button) then return end
    GameTooltip:Hide()
    ns.OpenWindow({ kind = "item", id = e.id })
end

local function newCard(parent, onClick)
    local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
    card:SetHeight(CARD_H)
    if card.SetBackdrop then
        card:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        card:SetBackdropColor(0.04, 0.04, 0.05, 0.75)
        card:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
    end
    -- the painting, and what stands in without one
    card.art = ns.MapArt.Create(card, 100, ART_H)
    card.art.frame:SetPoint("TOPLEFT", PAD, -PAD)
    card.blank = card:CreateTexture(nil, "ARTWORK")
    card.blank:SetPoint("TOPLEFT", PAD, -PAD)
    card.blank:SetHeight(ART_H)
    card.blank:SetColorTexture(0.11, 0.12, 0.14, 1)
    card.blankIcon = card:CreateTexture(nil, "ARTWORK", nil, 1)
    card.blankIcon:SetSize(34, 34)
    card.blankIcon:SetPoint("CENTER", card.blank, "CENTER", 0, 6)
    card.blankIcon:SetAlpha(0.35)
    -- over the painting (a frame above it: the painting is a frame too)
    card.over = CreateFrame("Frame", nil, card)
    card.over:SetPoint("TOPLEFT", PAD, -PAD)
    card.over:SetHeight(ART_H)
    card.over:SetFrameLevel(card.art.frame:GetFrameLevel() + 3)
    card.fade = card.over:CreateTexture(nil, "ARTWORK")
    card.fade:SetPoint("BOTTOMLEFT")
    card.fade:SetPoint("BOTTOMRIGHT")
    card.fade:SetHeight(math.floor(ART_H * 0.62))
    card.fade:SetColorTexture(1, 1, 1, 1)
    if card.fade.SetGradient and CreateColor then
        card.fade:SetGradient("VERTICAL", CreateColor(0.04, 0.04, 0.05, 0.9), CreateColor(0.04, 0.04, 0.05, 0))
    else
        card.fade:SetColorTexture(0.04, 0.04, 0.05, 0.5)
    end
    card.marker = card.over:CreateTexture(nil, "OVERLAY")
    card.marker:SetSize(18, 18)
    card.marker:Hide()
    card.name = card.over:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.name:SetPoint("BOTTOMLEFT", 9, 7)
    card.name:SetPoint("RIGHT", -9, 0)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.name:SetShadowColor(0, 0, 0, 1)
    card.name:SetShadowOffset(1, -1)
    card.items = CreateFrame("Frame", nil, card.over) -- the followed items, on its corner
    card.items:SetPoint("TOPRIGHT", -8, -7)
    card.items:SetSize(1, 26)
    -- under it: the facts, and the chips on their right
    card.facts = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.facts:SetPoint("TOPLEFT", 12, -(PAD + ART_H + 8))
    card.facts:SetJustifyH("LEFT")
    card.facts:SetJustifyV("TOP")
    card.facts:SetTextColor(0.78, 0.78, 0.78)
    card.facts:SetSpacing(2)
    if card.facts.SetMaxLines then card.facts:SetMaxLines(2) end
    card.chip1 = ns.NewChip(card)
    card.chip2 = ns.NewChip(card)

    card:SetScript("OnEnter", function(self)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.76, 0.22, 1) end
        if not self.place then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        ns.PlaceRowEnter({ kind = self.place.kind, id = self.place.id, name = self.name:GetText(),
            where = whereText(self.place), marks = self.marks })
        GameTooltip:Show()
    end)
    card:SetScript("OnLeave", function(self)
        if self.SetBackdropBorderColor then
            local h = self.isHere
            self:SetBackdropBorderColor(h and 1 or 0.35, h and 0.82 or 0.35, h and 0 or 0.35, 1)
        end
        GameTooltip:Hide()
    end)
    ns.SetHover(card, 0.08, 3)
    card:SetScript("OnClick", onClick)
    return card
end

-- A card's words and chips (cheap: every card in the list). known: the page
-- says already that it is for the player's level.
local function fillCard(card, s, level, here, cw, known)
    card.place = s
    card.paintKey = nil
    card.name:SetText(ns.SubjectName(s) or "?")
    local facts = {}
    facts[#facts + 1] = ns.PlaceLevelText(s)
    facts[#facts + 1] = whereText(s)
    local counts = ns.PlaceCountsText(s)
    if counts ~= "" then facts[#facts + 1] = counts end
    -- chips, right of the facts: you are here, then your level / tough
    -- (inside a dungeon, its wing unknown: each of them)
    card.isHere = here and here.kind == s.kind
        and (here.id == s.id or (s.kind == "place" and here.id == ns.WingMap(s.id))) or false
    local right = 10
    local function chip(c, text, r, g, b)
        local w = ns.SetChip(c, text, r, g, b, true)
        if w > 0 then
            c:ClearAllPoints()
            c:SetPoint("TOPRIGHT", card, "TOPRIGHT", -right, -(PAD + ART_H + 7))
            right = right + w + 6
        end
    end
    local f = fit(s, level)
    local marks = {}
    if card.isHere then marks[#marks + 1] = L.CHIP_HERE end
    if known and f == "yours" then f = nil end
    if f then marks[#marks + 1] = f == "yours" and L.CHIP_YOUR_LEVEL or L.CHIP_TOUGH end
    card.marks = table.concat(marks, " · ")
    if card.isHere then
        chip(card.chip1, L.CHIP_HERE, 1, 0.82, 0)
    else
        chip(card.chip1, nil)
    end
    if f == "yours" then
        chip(card.chip2, L.CHIP_YOUR_LEVEL, 0.25, 1, 0.25)
    elseif f == "tough" then
        chip(card.chip2, L.CHIP_TOUGH, 1, 0.5, 0.25)
    else
        chip(card.chip2, nil)
    end
    card.facts:SetWidth(math.max(60, cw - 12 - right - 4))
    card.facts:SetText(table.concat(facts, " · "))
    ns.RowShots(card.items, ns.Wish.InPlace(s), { room = cw * 0.6, most = SHOTS_MOST, right = 0,
        onEnter = shotEnter, onClick = shotClick })
    if card.SetBackdropBorderColor then
        local h = card.isHere
        card:SetBackdropBorderColor(h and 1 or 0.35, h and 0.82 or 0.35, h and 0 or 0.35, 1)
    end
end

-- A card's painting (dear: only the cards in view).
local function paintCard(card, cw)
    local s = card.place
    if not s then return end
    local key = s.kind .. s.id .. ":" .. cw
    if card.paintKey == key then return end
    card.paintKey = key
    local w = cw - 2 * PAD
    ns.MapArt.Resize(card.art, w, ART_H)
    card.blank:SetWidth(w)
    card.over:SetWidth(w)
    local m, x, y, zoom, entrance = painting(s)
    local painted = m and ns.MapArt.Paint(card.art, m, x, y, zoom)
    card.art.frame:SetShown(painted and true or false)
    card.blank:SetShown(not painted)
    card.blankIcon:SetShown(not painted)
    card.blankIcon:SetTexture(ns.SubjectIcon(s))
    card.marker:Hide()
    if painted and entrance then
        local atlas = ns.MapArt.PlaceMarker(s)
        local ok = card.marker.SetAtlas and pcall(card.marker.SetAtlas, card.marker, atlas)
        if not ok then card.marker:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull") end
        card.marker:ClearAllPoints()
        card.marker:SetPoint("CENTER", card.over, "TOPLEFT", card.art.pointX, -card.art.pointY)
        card.marker:Show()
    end
end

-- ---------------------------------------------------------------------------
-- The pane
-- ---------------------------------------------------------------------------

function ns.BuildPlacesPane(pane)
    local current = "level" -- the left column's choice
    local query = ""
    local cards, heads, entries = {}, {}, {}
    local cardW = 200

    local header = ns.CreatePageHeader(pane)
    header:SetTitle(L.TAB_PLACES)

    local inset = ns.NewInset(pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 8))
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)

    local scroll = ns.NewScrollFrame(inset, "LootTrailForeverPlacesScroll", 40)
    scroll:SetPoint("TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local note = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 4, -4)
    note:SetJustifyH("LEFT")

    local function onClick(card)
        if not card.place then return end
        GameTooltip:Hide()
        ns.OpenWindow({ kind = card.place.kind, id = card.place.id })
    end

    -- What a left column key lists: { place } and, under "all", headings
    -- ({ head = text }) between them: the zones' level bands, then the
    -- dungeons, raids and battlegrounds. Returns the header's subtitle.
    local function build(key, out)
        out = out or entries
        wipe(out)
        local level = playerLevel()
        local all = ns.EveryPlace()
        local q = (ns.Fold(query):gsub("^%s+", ""):gsub("%s+$", ""))
        if q ~= "" and out == entries then
            for _, s in ipairs(all) do
                if ns.Fold(ns.SubjectName(s) or ""):find(q, 1, true) then out[#out + 1] = s end
            end
            return ns.CountText("PLACES_FOUND", #out)
        end
        if key == "level" then
            ns.PlacesForLevel(level, out)
            return ns.CountText("PLACES_SUB_YOU", #out, level)
        end
        if key == "gives" then
            for _, s in ipairs(all) do
                if ns.Wish.InPlace(s) then out[#out + 1] = s end
            end
            return ns.CountText("PLACES_SUB_GIVES", #out)
        end
        local GROUPS = { dungeon = isDungeon, raid = isRaid, battleground = isBattleground }
        if GROUPS[key] then
            for _, s in ipairs(all) do
                if GROUPS[key](s) then out[#out + 1] = s end
            end
            return ns.CountText("PLACES_SUB", #out)
        end
        local only = key:match("^b(%d)$")
        only = only and tonumber(only)
        local n = 0
        for b = 1, #BANDS do
            if not only or only == b then
                local first = true
                for _, s in ipairs(all) do
                    if s.kind == "area" and bandOf(s) == b then
                        if first and not only then
                            out[#out + 1] = { head = L.PLACES_BAND_HEAD:format(BANDS[b][1], BANDS[b][2]) }
                            first = false
                        end
                        out[#out + 1] = s
                        n = n + 1
                    end
                end
            end
        end
        if not only then
            for _, g in ipairs({ { isDungeon, L.PLACE_DUNGEONS }, { isRaid, L.PLACE_RAIDS },
                { isBattleground, L.PLACE_BATTLEGROUNDS } }) do
                local first = true
                for _, s in ipairs(all) do
                    if g[1](s) then
                        if first then
                            out[#out + 1] = { head = g[2] }
                            first = false
                        end
                        out[#out + 1] = s
                        n = n + 1
                    end
                end
            end
        end
        return ns.CountText("PLACES_SUB", n)
    end

    -- The cards in view (and one row past it) get their painting.
    local function paintVisible()
        local top = scroll:GetVerticalScroll() or 0
        local view = scroll:GetHeight() or 0
        for _, card in ipairs(cards) do
            if card:IsShown() and card.y and card.y < top + view + CARD_H and card.y + CARD_H > top - CARD_H then
                paintCard(card, cardW)
            end
        end
    end

    local function layout()
        local width = math.max(240, (scroll:GetWidth() or 480) - 2)
        local cols
        cols, cardW = ns.CardColumns(width, GAP)
        content:SetWidth(width)
        local level, here = playerLevel(), ns.CurrentPlace()
        local y, col, nCard, nHead = 0, 0, 0, 0
        for _, e in ipairs(entries) do
            if e.head then
                if col > 0 then y, col = y + CARD_H + GAP, 0 end
                nHead = nHead + 1
                local h = heads[nHead]
                if not h then
                    h = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                    h:SetJustifyH("LEFT")
                    heads[nHead] = h
                end
                h:SetText(e.head)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -(y + 6))
                h:Show()
                y = y + BAND_H
            else
                nCard = nCard + 1
                local card = cards[nCard]
                if not card then
                    card = newCard(content, onClick)
                    cards[nCard] = card
                end
                card:SetWidth(cardW)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", content, "TOPLEFT", col * (cardW + GAP), -y)
                card.y = y
                fillCard(card, e, level, here, cardW, current == "level" and query == "")
                card:Show()
                if col == cols - 1 then
                    y, col = y + CARD_H + GAP, 0
                else
                    col = 1
                end
            end
        end
        if col > 0 then y = y + CARD_H + GAP end
        for i = nCard + 1, #cards do cards[i]:Hide() end
        for i = nHead + 1, #heads do heads[i]:Hide() end
        content:SetHeight(math.max(1, y))
        note:SetShown(nCard == 0)
        paintVisible()
    end

    local function show()
        header.sub:SetText(build(current))
        note:SetText(query ~= "" and L.SEARCH_NONE:format(query) or L.PLACES_NONE)
        scroll:SetVerticalScroll(0)
        layout()
        ns.RefreshNav()
    end

    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * (CARD_H + GAP))))
    end)
    scroll:HookScript("OnVerticalScroll", paintVisible)
    scroll:SetScript("OnSizeChanged", function()
        if pane:IsShown() then layout() end
    end)

    header:SetFilter(L.FILTER_PLACES, function(text)
        query = text
        show()
    end)

    -- followed, let go, or the search index ready: what they give changed
    ns.Wish.OnChange(function()
        if not pane:IsVisible() then return end
        if current == "gives" then
            show()
        else
            layout()
            ns.RefreshNav()
        end
    end)

    -- How many places a left column key lists (its count in the column).
    local counted = {}
    local function countOf(key)
        build(key, counted)
        local n = 0
        for _, e in ipairs(counted) do if not e.head then n = n + 1 end end
        return n
    end

    return {
        header = header,
        OnSelect = function() show() end,
        State = function()
            return { current = current, query = query, scroll = scroll:GetVerticalScroll() }
        end,
        Restore = function(state)
            current, query = state.current or current, state.query or ""
            header.filter:Fill(query)
            show()
            scroll:SetVerticalScroll(state.scroll or 0)
        end,
        NavItems = function()
            local items = {}
            local here = ns.CurrentPlace()
            if here then
                items[#items + 1] = { kind = "header", fold = "here", text = L.NAV_HERE }
                items[#items + 1] = { key = "here", text = ns.SubjectName(here), tip = L.PLACE_CLICK }
            end
            local function item(key, label)
                local n = countOf(key)
                if n > 0 then
                    items[#items + 1] = { key = key, text = L.SEARCH_CAT_COUNT:format(label, n),
                        active = query == "" and current == key }
                end
            end
            items[#items + 1] = { kind = "header", fold = "places", text = L.TAB_PLACES }
            item("level", L.PLACES_FOR_YOU)
            item("gives", L.RARES_GIVES)
            item("all", L.PLACES_ALL)
            items[#items + 1] = { kind = "header", fold = "bands", text = L.PLACES_BANDS }
            for b = 1, #BANDS do item("b" .. b, L.PLACES_BAND:format(BANDS[b][1], BANDS[b][2])) end
            items[#items + 1] = { kind = "header", fold = "instances", text = L.PLACES_INSTANCES }
            item("dungeon", L.PLACE_DUNGEONS)
            item("raid", L.PLACE_RAIDS)
            item("battleground", L.PLACE_BATTLEGROUNDS)
            return items
        end,
        OnNav = function(key)
            if key == "here" then
                local here = ns.CurrentPlace()
                if here then ns.OpenWindow(here) end
                return
            end
            current, query = key, "" -- a filter covers every place: off, for the key's cards
            header.filter:Fill("")
            show()
        end,
    }
end

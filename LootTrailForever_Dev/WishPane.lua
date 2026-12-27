local ADDON, ns = ...
local L = ns.L

-- The Followed tab: every followed item with its best source for the
-- character, the way Polestar's search ranks its sources (GPL-3.0; the code
-- is ours; Wishlist.lua's W.Best: the likeliest, weighed by how near). As
-- rows in two groups: what to go and get (the source, where and how far, its
-- chance, Go there), what to craft (the profession, what it takes as
-- icons). A farm list's own items show as cards too: on top, the painting of
-- where the source is (MapArt.lua). A click opens the item's page, Alt-click
-- stops following it, right-click puts it in the player's farm lists. The
-- creatures followed come after them, or alone (the left column).
-- The left column picks all of them, those in no list, or one list, and
-- switches the lists on and off (Wishlist.lua), one by one or all at once. A
-- list's page has what the tooltips show, as boxes (ListBoxes.lua), over its
-- own items (ListAdd.lua puts some in it), and the tooltip it makes beside
-- the window. The default list, for when no other is on, has no items.
-- Many items: the page's filter, a sort.

local ART_H, CARD_H, GAP, PAD = 72, 116, 12, 3
local ROW_H, ROW_GAP, ROW_ICON, ROW_TEXT, TITLE_H = 42, 3, 30, 44, 27 -- the rows, their groups' titles
local GetItemQualityByID = (C_Item and C_Item.GetItemQualityByID) or GetItemQualityByID
local ZOOM_ZONE, ZOOM_POINT = 1.25, 2.1
local ICON = 26
local MARKER = 18
local TIP_ITEMS = 6 -- followed items named in a creature's tooltip
local SPOT_ATLASES = { "Waypoint-MapPin-Untracked", "Waypoint-MapPin-Tracked" }

-- ---------------------------------------------------------------------------
-- What a card says
-- ---------------------------------------------------------------------------

-- How the source gives the item, in a few words.
local function wayText(best)
    if best.way == "vendor" then return L.WAY_VENDOR end
    if best.way == "quest" then return L.WAY_QUEST end
    if best.way == "use" then
        return L.USE_WITH:format(ns.SubjectName({ kind = "item", id = best.tool })
            or L.UNKNOWN_ITEM:format(best.tool))
    end
    if best.way == "pickpocket" then return L.TIP_PICKPOCKET end
    if best.way == "skinning" then return L.TIP_SKINNING end
    if best.kind == "object" then
        local t = ns.ObjectKindText(best.id)
        return t and t:lower() or nil
    end
    return L.WAY_LOOT
end

-- The chance, with its "1 in N" when the settings show it.
local function chanceText(p, thin)
    local odds = ns.db.showOdds ~= false and ns.FormatOdds(p) or nil
    local pct = ns.FormatPct(p)
    return (thin and (ns.THIN_COLOR .. pct .. "|r") or pct) .. (odds and (" (" .. odds .. ")") or "")
end

local function mapInfo(m)
    if not (m and C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, m)
    return ok and type(info) == "table" and info or nil
end

-- The player's zone map (a cave or a district: its zone too).
local function playerMaps()
    local out = {}
    if not (C_Map and C_Map.GetBestMapForUnit) then return out end
    local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or ns.issecret(m) or type(m) ~= "number" then return out end
    out[m] = true
    local info = mapInfo(m)
    if info and info.parentMapID then out[info.parentMapID] = true end
    return out
end

-- Where a creature or a chest is, on its entry: its painting, the place it is
-- in (a key and a name), whether the player is there.
local function locate(e, kind, id, here, mine)
    local m, x, y, how, marker = ns.MapArt.Spot(kind, id)
    e.spot = m and { map = m, x = x, y = y, how = how, marker = marker } or nil
    local inst = ns.PlaceOf(kind, id)
    if marker == "spot" then
        local info = mapInfo(m)
        e.placeKey, e.placeName = "m" .. m, info and info.name or ns.PlaceText(kind, id)
        e.here = mine[m] or false
    elseif inst then
        e.placeKey, e.placeName = "p" .. inst, ns.MapName(inst)
        e.here = here and here.kind == "place" and ns.PlaceIn(kind, id, here.id) or false
    else
        local z = ns.PlaceZones(kind, id)[1]
        if z then
            e.placeKey, e.placeName = "z" .. tostring(z.key), z.name
        else
            e.placeKey, e.placeName = "?", L.WISH_NOWHERE
        end
    end
end

-- An entry per followed item: its best source, where it is, how far.
local function entryOf(item, here, mine)
    local e = { item = item, name = ns.SubjectName({ kind = "item", id = item }) or "" }
    local best = ns.Wish.Best(item, here)
    e.best = best
    -- what has no creature nor chest to go to: professions, bags, fishing...
    e.others, e.count = ns.OtherWays(item)
    e.craft = ns.ItemCrafts(item)[1]
    if best then e.count = e.count + best.count end
    if not best then
        e.placeKey, e.placeName = "?", L.WISH_NOWHERE
        return e
    end
    locate(e, best.kind, best.id, here, mine)
    e.dist = best.dist
    return e
end

-- An entry per followed creature, and per creature or chest of a list
-- (sub: what it is). quality: its rank, for that sort (a boss, a rare elite,
-- a rare, an elite, the others).
local RANK_ORDER = { [3] = 4, [2] = 3, [4] = 2, [1] = 1 }
local function subEntryOf(kind, id, here, mine)
    local info = kind == "npc" and ns.NpcInfo(id)
    local dist = ns.Guide.Distance(kind, id)
    local e = { sub = { kind = kind, id = id }, name = ns.SubjectName({ kind = kind, id = id }) or "?",
        quality = info and RANK_ORDER[info.rank] or 0,
        added = kind == "npc" and tonumber(ns.db.wishNpcs[id]) or 0,
        dist = dist and math.floor(dist + 0.5) or nil }
    e[kind] = id
    locate(e, kind, id, here, mine)
    return e
end

-- What it is, in a few words: "Level 20-21 elite", "Chest · Locked:
-- lockpicking 70 to 150" (a list has the chest whatever its lock).
local function subText(s)
    if s.kind == "npc" then return ns.NpcLevelText(s.id) end
    local lock = ns.LockText(ns.Layers.Group(s.id).ids, true)
    return ns.ObjectKindText(s.id) .. (lock and (" · " .. lock) or "")
end

-- For the farm windows' columns (FarmWindow.lua): an item's entry (mine:
-- playerMaps(), worked out once for many items), how its source gives it.
function ns.WishEntry(item, here, mine)
    return entryOf(item, here, mine or playerMaps())
end
ns.WishPlayerMaps = playerMaps
ns.WishWayText = wayText

-- Where you are first, then the nearest, then by name.
local function before(a, b)
    if (a.here and 1 or 0) ~= (b.here and 1 or 0) then return a.here and true or false end
    local da, db = a.dist or math.huge, b.dist or math.huge
    if da ~= db then return da < db end
    return a.name < b.name
end

-- ---------------------------------------------------------------------------
-- Cards
-- ---------------------------------------------------------------------------

local function setMarker(t, name)
    for _, a in ipairs(name == "spot" and SPOT_ATLASES or { name }) do
        if ns.SetAtlas(t, a) then
            local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a)
            local w = MARKER
            if info and info.width and info.height and info.height > 0 then
                w = math.floor(MARKER * info.width / info.height + 0.5)
            end
            t:SetSize(w, MARKER)
            return
        end
    end
    t:SetTexture("Interface\\Common\\FavoritesIcon")
    t:SetTexCoord(0, 1, 0, 1)
    t:SetSize(MARKER, MARKER)
end

-- The best source in words: "Name · how · chance".
local function sourceText(e)
    local best = e.best
    local words = { "|cffffffff" .. (ns.SubjectName({ kind = best.kind, id = best.id }) or "?") .. "|r" }
    words[#words + 1] = wayText(best)
    if best.kind == "object" then words[#words + 1] = ns.LockText(best.id) end
    local own = best.way == "skinning" or best.way == "pickpocket"
    local entry = ns.LootEntry(own and best.way or best.kind, best.id, e.item)
    words[#words + 1] = chanceText(best.p, entry and entry.thin) .. ns.RateMark(entry)
    return table.concat(words, " · ")
end

-- Where it is: "Place · 340 yards · also crafted: Tailoring (175) · 3 other
-- sources".
local function whereText(e)
    local where = { e.placeName }
    if e.dist then where[#where + 1] = ns.AwayText(e.dist) end
    local others = e.count - 1
    local craft = ns.ItemCrafts(e.item)[1]
    if craft then -- sure, whatever the chance above
        where[#where + 1] = L.WISH_ALSO:format(ns.CraftText(craft))
        others = others - 1
    end
    if others == 1 then
        where[#where + 1] = L.WISH_OTHER1
    elseif others > 1 then
        where[#where + 1] = L.WISH_OTHERS:format(others)
    end
    return table.concat(where, " · ")
end

-- With no creature nor chest to go to: the surest other way, then what it
-- takes, or the next way.
local function otherTexts(e)
    local first, second = e.others[1], e.others[2]
    if not first then return ns.Wish.OnlyFriends(e.item) and L.WISH_FRIENDS or L.WISH_NO_SOURCE, "" end
    return "|cffffffff" .. first.text .. "|r", first.more or (second and second.text) or ""
end

-- A followed creature's: its level, where it is, what it gives of the followed
-- items.
local function subTip(e)
    local s = e.sub
    GameTooltip:AddLine(e.name, 1, 1, 1)
    if e.here then GameTooltip:AddLine(L.CHIP_HERE, 1, 0.82, 0) end
    local level = subText(s)
    if level then GameTooltip:AddLine(level, 0.8, 0.8, 0.8, true) end
    local place = ns.PlaceText(s.kind, s.id, "all") or e.placeName
    if not place:find(e.placeName, 1, true) then place = e.placeName .. ", " .. place end -- as on its row
    local where = { place }
    if e.dist then where[2] = ns.AwayText(e.dist) end
    GameTooltip:AddLine(table.concat(where, " · "), 0.8, 0.8, 0.8, true)
    ns.Wish.TipGiven(s.kind, s.id, TIP_ITEMS)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(s.kind == "npc" and L.SEARCH_CLICK_LOOT or L.SEARCH_CLICK_CONTENTS, 0.6, 0.6, 0.6)
    if ns.Guide.Has(s.kind, s.id) then GameTooltip:AddLine(L.GO_CLICK, 0.6, 0.6, 0.6) end
    GameTooltip:AddLine(s.kind == "npc" and L.WISH_TIP_RIGHT_NPC or L.WISH_TIP_RIGHT_OBJECT, 0.6, 0.6, 0.6)
    local click = s.kind == "npc" and ns.Wish.ClickText()
    if click then
        GameTooltip:AddLine((ns.Wish.IsNpc(s.id) and L.WISH_TIP_ALT or L.WISH_CLICK):format(click), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

-- The tooltip says all the card does, whole: a narrow window cuts it.
local function cardEnter(self)
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.76, 0.22, 1) end
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if e.sub then return subTip(e) end
    GameTooltip:AddLine(ns.SubjectLabel({ kind = "item", id = e.item }))
    if e.here then GameTooltip:AddLine(L.CHIP_HERE, 1, 0.82, 0) end
    if e.best then
        GameTooltip:AddLine(sourceText(e), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(whereText(e), 0.8, 0.8, 0.8, true)
    elseif not e.others[1] then
        GameTooltip:AddLine(ns.Wish.OnlyFriends(e.item) and L.WISH_FRIENDS or L.WISH_NO_SOURCE, 0.8, 0.8, 0.8, true)
    end
    ns.AddOtherWays(e.item, 4)
    local learn = e.craft and ns.CraftLearn(e.craft)
    if learn then GameTooltip:AddLine((learn:gsub("^%l", string.upper)), 0.8, 0.8, 0.8, true) end
    local luck = ns.Stats.LuckText(e.item)
    if luck then GameTooltip:AddLine(luck, 0.8, 0.8, 0.8, true) end
    if e.best then GameTooltip:AddLine(L.WISH_TIP_BEST, 0.62, 0.62, 0.62, true) end
    local names = ns.Wish.ListNames(e.item)
    GameTooltip:AddLine(names and L.WISH_TIP_LISTS:format(names) or L.WISH_TIP_NO_LIST, 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.WISH_TIP_CLICK, 0.6, 0.6, 0.6)
    GameTooltip:AddLine(L.WISH_TIP_RIGHT, 0.6, 0.6, 0.6)
    local click = ns.Wish.ClickText()
    if click then
        GameTooltip:AddLine((ns.Wish.Is(e.item) and L.WISH_TIP_ALT or L.WISH_CLICK):format(click), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function cardLeave(self)
    if self.SetBackdropBorderColor then
        local h = self.entry and self.entry.here
        self:SetBackdropBorderColor(h and 1 or 0.35, h and 0.82 or 0.35, h and 0 or 0.35, 1)
    end
    GameTooltip:Hide()
end

local function itemClick(owner, item, mouseButton)
    GameTooltip:Hide()
    if ns.Wish.IsClick(mouseButton) then
        ns.Wish.Toggle(item)
        return
    end
    if ns.Wish.ItemMenu(owner, item, mouseButton) then return end
    if mouseButton ~= "LeftButton" then return end
    if IsModifiedClick and IsModifiedClick("CHATLINK") then
        local _, link = ns.GetItemInfo(item)
        if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
        return
    end
    ns.OpenWindow({ kind = "item", id = item })
end

local function subClick(owner, e, mouseButton)
    GameTooltip:Hide()
    local s = e.sub
    if IsControlKeyDown() and ns.Guide.Has(s.kind, s.id) then
        ns.Guide.Go(s.kind, s.id, e.name)
    elseif s.kind == "npc" and ns.Wish.IsClick(mouseButton) then
        ns.Wish.ToggleNpc(s.id)
    elseif mouseButton == "RightButton" then
        ns.Wish.SubjectMenu(owner, s, mouseButton)
    else
        ns.OpenWindow({ kind = s.kind, id = s.id })
    end
end

local function cardClick(self, mouseButton)
    local e = self.entry
    if not e then return end
    if e.sub then return subClick(self, e, mouseButton) end
    itemClick(self, e.item, mouseButton)
end

local function goEnter(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self:GetText(), 1, 1, 1)
    GameTooltip:AddLine(self.tip, nil, nil, nil, true)
    GameTooltip:Show()
end

local function newCard(parent)
    local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
    card:SetHeight(CARD_H)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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
    card.marker:Hide()
    -- the item on the painting: its icon in its quality's border, its name
    card.icon = card.over:CreateTexture(nil, "OVERLAY")
    card.icon:SetSize(ICON, ICON)
    card.icon:SetPoint("BOTTOMLEFT", 8, 7)
    card.iconBorder = card.over:CreateTexture(nil, "OVERLAY", nil, 1)
    card.name = card.over:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.name:SetPoint("LEFT", card.icon, "RIGHT", 7, 0)
    card.name:SetPoint("RIGHT", -9, 0)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.name:SetShadowColor(0, 0, 0, 1)
    card.name:SetShadowOffset(1, -1)
    card.chip = ns.NewChip(card.over)
    card.chip:SetPoint("TOPRIGHT", -6, -5)
    -- under it: the source, how, its chance; where, how far; Go there
    card.line1 = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.line1:SetPoint("TOPLEFT", 12, -(PAD + ART_H + 9))
    card.line1:SetJustifyH("LEFT")
    card.line1:SetWordWrap(false)
    card.line1:SetTextColor(0.78, 0.78, 0.78)
    card.line2 = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.line2:SetPoint("TOPLEFT", card.line1, "BOTTOMLEFT", 0, -4)
    card.line2:SetJustifyH("LEFT")
    card.line2:SetWordWrap(false)
    card.line2:SetTextColor(0.6, 0.6, 0.6)
    card.go = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
    card.go:SetSize(90, 20)
    card.go:SetPoint("BOTTOMRIGHT", -9, 9)
    card.go:SetScript("OnEnter", goEnter)
    card.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
    card.go:Hide()

    card:SetScript("OnEnter", cardEnter)
    card:SetScript("OnLeave", cardLeave)
    ns.SetHover(card, 0.08, 3)
    card:SetScript("OnClick", cardClick)
    return card
end

-- Go there: a waypoint to its nearest spawn; in a dungeon: its page. For the
-- window's rows too (Loot.lua).
local function setGo(go, best)
    go:Hide()
    local name = ns.SubjectName({ kind = best.kind, id = best.id }) or "?"
    local inst = ns.PlaceOf(best.kind, best.id)
    if ns.Guide.Has(best.kind, best.id) then
        go:SetText(L.GO)
        go.tip = L.GO_TIP
        go:SetScript("OnClick", function() ns.Guide.Go(best.kind, best.id, name) end)
        go:Show()
    elseif inst then
        go:SetText(L.PLACE_GO)
        go.tip = L.PLACE_GO_TIP:format(ns.MapName(inst) or "?")
        go:SetScript("OnClick", function() ns.OpenWindow({ kind = "place", id = inst }) end)
        go:Show()
    end
    if go:IsShown() then
        go:SetWidth(math.max(80, (go:GetFontString():GetStringWidth() or 0) + 26))
    end
end
ns.SetGo = setGo

-- A card's words, icon and button (cheap: every card in the list).
local function fillCard(card, e, cw)
    card.entry = e
    card.paintKey = nil
    local s = { kind = "item", id = e.item }
    card.name:SetText(ns.SubjectLabel(s))
    card.icon:SetTexture(ns.SubjectIcon(s) or "Interface\\Icons\\INV_Misc_QuestionMark")
    ns.SetItemBorder(card.iconBorder, card.icon, (GetItemQualityByID and GetItemQualityByID(e.item)) or 1)
    ns.SetChip(card.chip, e.here and L.CHIP_HERE or nil, 1, 0.82, 0)
    local best = e.best
    local go = card.go
    go:Hide()
    if best then
        card.line1:SetText(sourceText(e))
        card.line2:SetText(whereText(e))
        setGo(go, best)
    else
        local line1, line2 = otherTexts(e)
        card.line1:SetText(line1)
        card.line2:SetText(line2)
    end
    local room = cw - 12 - (go:IsShown() and (go:GetWidth() + 16) or 10)
    card.line1:SetWidth(math.max(60, room))
    card.line2:SetWidth(math.max(60, room))
    if card.SetBackdropBorderColor then
        local h = e.here
        card:SetBackdropBorderColor(h and 1 or 0.35, h and 0.82 or 0.35, h and 0 or 0.35, 1)
    end
end

-- A card's painting (dear: only the cards in view).
local function paintCard(card, cw)
    local e = card.entry
    if not e then return end
    local key = e.item .. ":" .. cw .. ":" .. (e.spot and (e.spot.map .. "," .. e.spot.x .. "," .. e.spot.y) or "")
    if card.paintKey == key then return end
    card.paintKey = key
    local w = cw - 2 * PAD
    ns.MapArt.Resize(card.art, w, ART_H)
    card.blank:SetWidth(w)
    card.over:SetWidth(w)
    local sp = e.spot
    local painted = sp and ns.MapArt.Paint(card.art, sp.map, sp.x, sp.y,
        sp.how == "zone" and ZOOM_ZONE or ZOOM_POINT) or false
    card.art.frame:SetShown(painted)
    card.blank:SetShown(not painted)
    card.marker:Hide()
    if painted and sp.marker then
        local px, py = card.art.pointX, card.art.pointY
        if px >= MARKER and px <= w - MARKER and py >= MARKER / 2 and py <= ART_H - MARKER / 2 then
            setMarker(card.marker, sp.marker)
            card.marker:ClearAllPoints()
            card.marker:SetPoint("CENTER", card.over, "TOPLEFT", px, -py)
            card.marker:Show()
        end
    end
end

-- ---------------------------------------------------------------------------
-- Rows: an item to go and get (who gives it, where, its chance, Go there),
-- one to craft (the profession, what it takes as icons), or a creature (its
-- level, where, Go there)
-- ---------------------------------------------------------------------------

local function newRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    ns.SetBand(row.bg, 0, 0, 0, 0.28)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_ICON, ROW_ICON)
    row.iconBorder = row:CreateTexture(nil, "OVERLAY")
    row.go = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.go:SetSize(90, 20)
    row.go:SetPoint("RIGHT", -8, 0)
    row.go:SetScript("OnEnter", goEnter)
    row.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.go:Hide()
    row.rate = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.rate:SetJustifyH("RIGHT")
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", ROW_TEXT, -6)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.lists = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.lists:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.lists:SetJustifyH("LEFT")
    row.lists:SetWordWrap(false)
    row.lists:SetTextColor(0.5, 0.5, 0.5)
    row.line1 = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.line1:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", ROW_TEXT, 6)
    row.line1:SetJustifyH("LEFT")
    row.line1:SetWordWrap(false)
    row.line1:SetTextColor(0.63, 0.63, 0.63)
    row:SetScript("OnEnter", cardEnter)
    row:SetScript("OnLeave", cardLeave)
    ns.SetHover(row)
    row:SetScript("OnClick", cardClick)
    return row
end

-- The best source without its chance (it has its own place): "Name · how ·
-- place · 340 yards · 3 other sources"; how only when it is not plain loot.
local function rowText(e)
    local best = e.best
    local words = { "|cffffffff" .. (ns.SubjectName({ kind = best.kind, id = best.id }) or "?") .. "|r" }
    local how = wayText(best)
    if how ~= L.WAY_LOOT then words[2] = how end
    if best.kind == "object" then words[#words + 1] = ns.LockText(best.id) end
    words[#words + 1] = whereText(e)
    return table.concat(words, " · ")
end

-- The best source's chance, as on the loot's rows ("1 in 9  11 %"; the
-- share alone in a narrow window).
local function rateText(e, narrow)
    local best = e.best
    local own = best.way == "skinning" or best.way == "pickpocket"
    local entry = ns.LootEntry(own and best.way or best.kind, best.id, e.item)
    local thin = entry and entry.thin
    if narrow then return (thin and (ns.THIN_COLOR .. ns.FormatPct(best.p) .. "|r") or ns.FormatPct(best.p)) .. ns.RateMark(entry) end
    return ns.FormatChance(best.p, false, thin) .. ns.RateMark(entry)
end

local function partClick(self, mouseButton)
    itemClick(self, self.item.id, mouseButton)
end

-- A creature's row, or a chest's.
local function fillSubRow(row, e, w)
    row.entry = e
    local size = math.floor(ROW_ICON * (ns.RING_FIT or 0.81) + 0.5)
    row.icon:SetSize(size, size)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", 6 + (ROW_ICON - size) / 2, 0)
    row.icon:SetTexCoord(0, 1, 0, 1)
    local draw = ns.SubjectIcon(e.sub)
    if type(draw) ~= "function" then -- an object's: square, in its frame
        row.icon.portraitKey = nil
        row.icon:SetSize(ROW_ICON, ROW_ICON)
        row.icon:SetPoint("LEFT", 6, 0)
        row.icon:SetTexture(draw)
        ns.SetItemBorder(row.iconBorder, row.icon, "frame")
    else
        if not draw(row.icon) then -- no portrait known
            row.icon.portraitKey = nil
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        if ns.DrawRing then ns.DrawRing(row.iconBorder, row.icon, size) end
    end
    row.name:SetText(e.name)
    ns.RowShots(row, nil)
    row.rate:SetText("")
    setGo(row.go, e.sub)
    local words = { e.placeName }
    local level = subText(e.sub)
    if level then table.insert(words, 1, "|cffffffff" .. level .. "|r") end
    if e.dist then words[#words + 1] = ns.AwayText(e.dist) end
    if e.here then table.insert(words, 1, "|cffffd100" .. L.CHIP_HERE .. "|r") end
    row.line1:SetText(table.concat(words, " · "))
    return w - 8
end

-- A row's words, icons and button. grouped: its title says it is crafted.
-- Returns where its texts may go to.
local function fillRow(row, e, w, grouped)
    if e.sub then return fillSubRow(row, e, w) end
    row.entry = e
    row.icon.portraitKey = nil
    row.icon:SetSize(ROW_ICON, ROW_ICON)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", 6, 0)
    local s = { kind = "item", id = e.item }
    row.icon:SetTexture(ns.SubjectIcon(s) or "Interface\\Icons\\INV_Misc_QuestionMark")
    ns.SetItemBorder(row.iconBorder, row.icon, (GetItemQualityByID and GetItemQualityByID(e.item)) or 1)
    row.name:SetText(ns.SubjectLabel(s))
    ns.RowShots(row, nil)
    row.go:Hide()
    row.rate:SetText("")
    local right = w - 8 -- where the texts end
    local line
    if e.best then
        line = rowText(e)
        setGo(row.go, e.best)
        row.rate:SetText(rateText(e, w < 430))
    elseif e.craft then
        line = "|cffffffff" .. (grouped and "%s" or L.WAY_CRAFT):format(ns.CraftText(e.craft)) .. "|r"
        local learn = ns.CraftLearn(e.craft)
        if learn then line = line .. " · " .. learn end
        local parts = {}
        for i, p in ipairs(e.craft.parts) do
            parts[i] = { kind = "part", id = p.id, n = p.n, count = p.n, star = ns.Wish.Is(p.id) }
        end
        local _, taken = ns.RowShots(row, parts, { right = 8, room = w * 0.5,
            onEnter = ns.ItemRowEnter, onClick = partClick })
        right = right - (taken and taken + 6 or 0)
    else
        local line1, line2 = otherTexts(e)
        line = line1 .. (line2 ~= "" and (" · " .. line2) or "")
    end
    if e.here then line = "|cffffd100" .. L.CHIP_HERE .. "|r · " .. line end
    row.line1:SetText(line)
    return right
end

-- Once every row is filled: the chances in one column, left of the widest
-- button, and the texts up to it.
local function alignRow(row, right, goW)
    if row.entry.sub then
        right = right - goW - 12
    elseif row.entry.best then
        right = right - goW - 12
        row.rate:ClearAllPoints()
        row.rate:SetPoint("RIGHT", row, "LEFT", right, 0)
        right = right - math.ceil(row.rate:GetStringWidth() or 0) - 12
    end
    local room = math.max(60, right - ROW_TEXT)
    row.line1:SetWidth(room)
    local name = math.min(room, math.ceil(row.name:GetUnboundedStringWidth() or room) + 1)
    row.name:SetWidth(name)
    -- its lists, in grey after its name
    row.lists:SetText(row.entry.item and ns.Wish.ListNames(row.entry.item) or "")
    row.lists:SetWidth(math.max(1, room - name - 8))
    row.lists:SetShown(room - name - 8 > 30)
end

-- A title over a group of rows: "To go and get (3)", a gold line under it.
local function newTitle(parent)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(TITLE_H)
    t.text = t:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    t.text:SetPoint("TOPLEFT", 2, -3)
    t.line = t:CreateTexture(nil, "ARTWORK")
    t.line:SetColorTexture(1, 0.82, 0, 0.18)
    t.line:SetHeight(1)
    t.line:SetPoint("BOTTOMLEFT", 0, 5)
    t.line:SetPoint("BOTTOMRIGHT", 0, 5)
    return t
end

-- ---------------------------------------------------------------------------
-- The pane
-- ---------------------------------------------------------------------------

local SORTS = { "near", "name", "quality", "type", "added" }
local VIEWS = { "cards", "rows" }

local function idOf(e) return e.item or e.sub.id end

local function sortOf(mode)
    if mode == "name" then
        return function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return idOf(a) < idOf(b)
        end
    elseif mode == "quality" then
        return function(a, b)
            if a.quality ~= b.quality then return a.quality > b.quality end
            if a.name ~= b.name then return a.name < b.name end
            return idOf(a) < idOf(b)
        end
    elseif mode == "type" then
        return function(a, b)
            local ta, tb = ns.ItemClass(a.item).name or "", ns.ItemClass(b.item).name or ""
            if ta ~= tb then return ta < tb end
            if a.name ~= b.name then return a.name < b.name end
            return a.item < b.item
        end
    elseif mode == "added" then
        return function(a, b)
            if a.added ~= b.added then return a.added > b.added end
            return idOf(a) < idOf(b)
        end
    end
    return before -- "near": where you are, then the nearest
end

function ns.BuildWishPane(pane)
    local W = ns.Wish
    -- the left column's choice: "all", "npcs" (the creatures alone), "none" (in
    -- no list), "l:<list key>" or "every" (the lists on together: to read,
    -- nothing to change)
    local current = "all"
    local query = ""
    local entries, npcs, objects, cards, rows, titles = {}, {}, {}, {}, {}, {}
    -- a list's page: choosing what to put in it (ListAdd.lua)
    local adding, add, addBox, setAdding = false, nil, nil, nil
    local cardW = 200
    local queued = false

    local header = ns.CreatePageHeader(pane)
    header:SetTitle(L.TAB_WISH)

    -- the bar under the title of a list's page: what to do with the list
    local bar = CreateFrame("Frame", nil, pane)
    bar:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 6))
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -(ns.PAGE_HEADER_H + 6))
    bar:SetHeight(26)

    local inset = ns.NewInset(pane)
    local function placeInset(withBar)
        bar:SetShown(withBar)
        inset:ClearAllPoints()
        inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + (withBar and 38 or 8)))
        inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    end
    placeInset(false)

    local scroll = ns.NewScrollFrame(inset, "LootTrailForeverWishScroll", 40)
    scroll:SetPoint("TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local note = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    note:SetPoint("TOPLEFT", 4, -4)
    note:SetJustifyH("LEFT")
    note:SetJustifyV("TOP")
    note:SetTextColor(0.7, 0.7, 0.7)

    local function listOf(key)
        if key == W.EVERY then return W.Every() end
        local k = key and key:match("^l:(.+)$")
        return k and W.GetList(k) or nil
    end

    local boxes = ns.NewListBoxes(content)
    local preview = ns.NewTipPreview(pane)

    -- The items the left column and the page's filter ask for (cheap: names
    -- and lists only), then an entry for each (its best source: dearer).
    local function wanted()
        local list = listOf(current)
        local out = {}
        for _, id in ipairs(list and W.ItemsOf(list) or W.List()) do
            local ok = current ~= "none" or #W.ListsOf(id) == 0
            if ok and query ~= "" then ok = ns.Matches(ns.ItemName(id) or "", query) end
            if ok then out[#out + 1] = id end
        end
        return out
    end

    -- How the page is sorted: creatures alone have no type.
    local function sortKey()
        local m = ns.db.wishSort or "near"
        return current == "npcs" and m == "type" and "name" or m
    end

    local function build()
        wipe(entries)
        wipe(npcs)
        wipe(objects)
        if current ~= "npcs" and not ns.Search.IsIndexed() then return false end
        local here, mine = ns.CurrentPlace(), playerMaps()
        local function add(out, kind, id)
            local e = subEntryOf(kind, id, here, mine)
            if ns.Matches(e.name, query) or ns.Matches(e.placeName, query) then out[#out + 1] = e end
        end
        for _, id in ipairs((current == "all" or current == "npcs") and W.Npcs() or {}) do add(npcs, "npc", id) end
        local list = listOf(current)
        for id in pairs(list and list.npcs or {}) do add(npcs, "npc", id) end
        for id in pairs(list and list.objects or {}) do add(objects, "object", id) end
        local order = sortOf(sortKey() == "type" and "name" or sortKey())
        table.sort(npcs, order)
        table.sort(objects, order)
        if current == "npcs" then return true end
        local added = ns.db.wishlist or {}
        for _, item in ipairs(wanted()) do
            local e = entryOf(item, here, mine)
            e.quality = (GetItemQualityByID and GetItemQualityByID(item)) or 1
            e.added = tonumber(added[item]) or 0
            entries[#entries + 1] = e
        end
        table.sort(entries, sortOf(ns.db.wishSort))
        return true
    end

    -- cards on a list's page alone, when the player likes them there
    local function rowsView()
        return ns.db.wishView == "rows" or not listOf(current)
    end

    -- The groups of the rows: a list's items as they come; else those to go
    -- and get, those to craft, those nobody knows where to find, and the
    -- creatures.
    local function groups(list)
        if list then
            return { { entries = rowsView() and entries or {} }, { title = L.LIST_GROUP_NPCS, entries = npcs },
                { title = L.LIST_GROUP_OBJECTS, entries = objects } }
        end
        local get, craft, none = {}, {}, {}
        for _, e in ipairs(entries) do
            local g = (e.best and get) or (e.craft and craft) or (e.others[1] and get) or none
            g[#g + 1] = e
        end
        return { { title = L.WISH_GROUP_GET, entries = get }, { title = L.WISH_GROUP_CRAFT, entries = craft },
            { title = L.WISH_GROUP_NONE, entries = none }, { title = L.WISH_GROUP_NPCS, entries = npcs } }
    end

    -- Returns the height under the rows.
    local function layoutRows(list, width, y)
        local n, nt, goW = 0, 0, 0
        local ends = {}
        for _, g in ipairs(groups(list)) do
            if g.title and #g.entries > 0 then
                nt = nt + 1
                local t = titles[nt] or newTitle(content)
                titles[nt] = t
                if nt > 1 then y = y + 8 end
                t.text:SetText(g.title:format(#g.entries))
                t:SetWidth(width)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                t:Show()
                y = y + TITLE_H
            end
            for _, e in ipairs(g.entries) do
                n = n + 1
                local row = rows[n] or newRow(content)
                rows[n] = row
                row:SetWidth(width)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                ends[n] = fillRow(row, e, width, g.title ~= nil)
                if row.go:IsShown() then goW = math.max(goW, row.go:GetWidth() or 0) end
                row:Show()
                y = y + ROW_H + ROW_GAP
            end
        end
        for i = 1, n do alignRow(rows[i], ends[i], goW) end
        for i = n + 1, #rows do rows[i]:Hide() end
        for i = nt + 1, #titles do titles[i]:Hide() end
        return y
    end

    local function paintVisible()
        if rowsView() then return end
        local top = scroll:GetVerticalScroll() or 0
        local view = scroll:GetHeight() or 0
        for _, card in ipairs(cards) do
            if card:IsShown() and card.y and card.y < top + view + CARD_H and card.y + CARD_H > top - CARD_H then
                paintCard(card, cardW)
            end
        end
    end

    local placeMenus -- where the sort and the view go (below)
    local function layout()
        local width = math.max(240, (scroll:GetWidth() or 480) - 2)
        content:SetWidth(width)
        local y = 0
        local list = listOf(current)
        if list then
            y = boxes.Layout(list, width, query, #entries)
            placeMenus(list, width)
        else
            boxes.Hide()
        end
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -(y + 4))
        note:SetWidth(width - 8)
        -- no items of its own, and none to add there: nothing to say
        local empty = #entries + #npcs + #objects == 0 and not (list and (list.key == W.BASE or list.set and next(list.items) == nil))
        note:SetShown(empty)
        if empty then y = y + (note:GetStringHeight() or 12) + 12 end
        if rowsView() then
            for _, card in ipairs(cards) do card:Hide() end
            y = layoutRows(list, width, y)
        else
            local cols
            cols, cardW = ns.CardColumns(width, GAP)
            local col = 0
            for i, e in ipairs(entries) do
                local card = cards[i]
                if not card then
                    card = newCard(content)
                    cards[i] = card
                end
                card:SetWidth(cardW)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", content, "TOPLEFT", col * (cardW + GAP), -y)
                card.y = y
                fillCard(card, e, cardW)
                card:Show()
                if col == cols - 1 then
                    y, col = y + CARD_H + GAP, 0
                else
                    col = 1
                end
            end
            if col > 0 then y = y + CARD_H + GAP end
            for i = #entries + 1, #cards do cards[i]:Hide() end
            y = layoutRows(list, width, y) -- its creatures and chests have rows
        end
        content:SetHeight(math.max(1, y))
        paintVisible()
    end
    boxes.onFold = layout

    -- The title's line: what the page shows, and how many.
    local function subText()
        local list = listOf(current)
        local n = #entries
        local count = n == 1 and L.WISH_COUNT1 or L.WISH_COUNT:format(n)
        if list and list.set then
            return L.LISTS_EVERY_SUB:format(W.ActiveNames(3) or L.LIST_BASE, W.Contents(list))
        elseif list then
            return L.WISH_SUB_LIST:format(list.key == W.BASE and L.LIST_BASE_SUB or L.LIST_ONE, W.Contents(list),
                W.Applies(list) and L.LIST_ON or L.LIST_OFF)
        elseif current == "none" then
            return L.WISH_SUB_NONE:format(count)
        elseif #npcs > 0 and n == 0 then
            return ns.CountText("WISH_SUB_NPCS", #npcs)
        elseif #npcs > 0 then
            return L.WISH_SUB_BOTH:format(count, (#npcs == 1 and L.COUNT_NPC or L.COUNT_NPCS):format(#npcs))
        end
        return n == 1 and L.WISH_SUB1 or L.WISH_SUB:format(n)
    end

    -- on a list's page: "Add items", its farm window, its points on the map;
    -- the default list's: "As at the start" (below)
    local addBtn, farmBtn, mapBtn, resetBtn
    local sortDD, viewDD
    local function menuText(kind, v) return L["WISH_" .. kind .. "_" .. v:upper()] end

    -- The sort is on the title's line, but on a list's page: there, with the
    -- view, it is on the title of the items it sorts.
    placeMenus = function(list, width)
        local head = list and boxes.heads and boxes.heads.own
        local on = not adding and (not list or next(list.items) ~= nil and head ~= nil and head:IsShown())
        if sortDD then sortDD:OverrideText(menuText("SORT", sortKey())) end
        if not list then
            if viewDD then viewDD:Hide() end
            header:SetMenu(on and sortDD or nil)
            return
        end
        header:SetMenu(nil)
        local after
        for _, dd in ipairs({ viewDD or sortDD, viewDD and sortDD or nil }) do
            dd:SetShown(on)
            if on then
                dd:SetParent(content)
                dd:SetFrameLevel(head:GetFrameLevel() + 5)
                dd:ClearAllPoints()
                dd:SetPoint("RIGHT", after or head, after and "LEFT" or "RIGHT", after and -6 or 0, 0)
                after = dd
            end
        end
    end

    -- What a list's page has of its own: its name, its button to switch it on
    -- or off, and the rows to add from in place of its cards.
    local function dress(list)
        local base = list ~= nil and list.key == W.BASE
        local own = list ~= nil and not base and not list.set -- one of the player's
        if not own then adding = false end
        header:SetTitle(adding and L.LIST_ADD_TITLE:format(list.name) or list and list.name or L.TAB_WISH)
        header:SetFilter(not adding and L.FILTER_WISH or nil)
        if base and not W.Applies(list) then
            header:SetButton(L.LIST_BASE_USE, W.AllOff, L.LIST_BASE_USE_TIP)
        elseif own and not adding then
            header:SetButton(list.on and L.LIST_TURN_OFF or L.LIST_TURN_ON, function()
                W.SetActive(list.key, not list.on)
            end, L.LIST_TURN_TIP)
        else
            header:SetButton(nil)
        end
        if not add then return end
        placeInset(own or base)
        addBtn:SetShown(own)
        addBtn:SetText(adding and L.LIST_ADD_DONE or L.LIST_ADD)
        addBtn:ClearAllPoints()
        addBtn:SetPoint(adding and "RIGHT" or "LEFT", bar, adding and "RIGHT" or "LEFT", 0, 0)
        farmBtn:SetShown((own or base) and not adding)
        farmBtn:ClearAllPoints()
        farmBtn:SetPoint("LEFT", own and addBtn or bar, own and "RIGHT" or "LEFT", own and 8 or 0, 0)
        mapBtn:SetShown(own and not adding)
        resetBtn:SetShown(base)
        addBox:SetShown(adding)
        if adding or not list then placeMenus(list) end -- on a list's page, once its boxes are laid out
        scroll:SetShown(not adding)
        if scroll.ScrollBar then scroll.ScrollBar:SetShown(not adding) end -- not its child
        if not adding then
            add.Hide()
        elseif add.frame:IsShown() and add.key == list.key then
            add.Refresh()
        else
            add.Show(list.key)
        end
    end

    local function show(keepScroll)
        if current == "npcs" and #W.Npcs() == 0 then current = "all" end -- the last one let go
        if current ~= "all" and current ~= "npcs" and current ~= "none" and not listOf(current) then
            current = "all"
        end
        local list = listOf(current)
        dress(list)
        if adding then
            header.sub:SetText(L.LIST_ADD_SUB)
            preview.Hide()
            ns.RefreshNav()
            return
        end
        local ready = build()
        if not ready then
            header.sub:SetText(list and subText() or "")
            note:SetText(L.SOURCES_PREPARING)
            ns.Search.WhenIndexed(function()
                if pane:IsShown() then show() end
            end)
        elseif not list and not (ns.db.wishlist and next(ns.db.wishlist)) and #W.Npcs() == 0 then
            header.sub:SetText("")
            note:SetText(L.WISH_NONE:format(W.HowText()))
        else
            header.sub:SetText(subText())
            if #entries + #npcs + #objects == 0 then
                if query ~= "" and not (list and next(list.items) == nil) then
                    local both = not list and current ~= "none" and #W.Npcs() > 0
                    note:SetText((both and L.FILTER_NONE or L.WISH_NO_MATCH):format(query))
                elseif list then
                    note:SetText(L.LIST_EMPTY)
                else
                    note:SetText(L.LISTS_ALL_PLACED)
                end
            end
        end
        if not keepScroll then scroll:SetVerticalScroll(0) end
        layout()
        if list then preview.Show(list) else preview.Hide() end
        ns.RefreshNav()
    end

    -- the window back on this page (after a fight): its preview too
    pane:HookScript("OnShow", function()
        C_Timer.After(0, function()
            local list = not adding and pane:IsVisible() and listOf(current)
            if list then preview.Show(list) end
        end)
    end)

    -- many changes in a row (a list switched on: lists, then who gives
    -- what): one refresh, where the page was
    local function refreshSoon()
        if queued or not pane:IsShown() then return end
        queued = true
        C_Timer.After(0, function()
            queued = false
            if pane:IsShown() then show(true) end
        end)
    end

    -- names have loaded (Tooltip.lua): a list's boxes and preview have some
    ns.RefreshListPage = function()
        if listOf(current) then refreshSoon() end
    end

    sortDD = ns.CreateDropdown(pane, 150)
    if sortDD then
        sortDD:SetupMenu(function(_, root)
            if root.CreateTitle then root:CreateTitle(L.WISH_SORT) end
            for _, m in ipairs(SORTS) do
                if not (current == "npcs" and m == "type") then
                    root:CreateRadio(menuText("SORT", m), function(x) return sortKey() == x end,
                        function(x)
                            ns.db.wishSort = x
                            show()
                        end, m)
                end
            end
        end)
    end
    viewDD = ns.CreateDropdown(content, 110)
    if viewDD then
        viewDD:Hide()
        viewDD:SetupMenu(function(_, root)
            if root.CreateTitle then root:CreateTitle(L.WISH_VIEW) end
            for _, v in ipairs(VIEWS) do
                root:CreateRadio(menuText("VIEW", v), function(x) return (ns.db.wishView or "cards") == x end,
                    function(x)
                        ns.db.wishView = x
                        viewDD:OverrideText(menuText("VIEW", x))
                        show(true)
                    end, v)
            end
        end)
    end

    -- The bar's buttons. tip(): what its tooltip says, or nil for none.
    local function barButton(text, least, tip, onClick)
        local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        b:SetText(text)
        b:SetSize(math.max(least, (b:GetFontString():GetStringWidth() or 0) + 26), 22)
        b:SetScript("OnEnter", function(self)
            local said = tip()
            if not said then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, 1, 1, 1)
            GameTooltip:AddLine(said, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", onClick)
        b:Hide()
        return b
    end
    -- what to put in it (ListAdd.lua), in place of the cards; the same button ends it
    addBtn = barButton(L.LIST_ADD, 140, function() return not adding and L.LIST_ADD_TIP or nil end)
    farmBtn = barButton(L.LIST_FARM, 130, function()
        local list = listOf(current)
        return list and (list.key == W.BASE and L.LIST_FARM_BASE_TIP or W.ForItems(list) and L.LIST_FARM_TIP
            or L.LIST_FARM_LIVE_TIP)
    end, function()
        local list = listOf(current)
        if list then ns.Farm.OpenFor(list.key) end
    end)
    mapBtn = barButton(L.LIST_ON_MAP, 80, function() return L.LIST_ON_MAP_TIP end, function()
        local list = listOf(current)
        if list then ns.OpenMapPane("l:" .. list.key) end
    end)
    mapBtn:SetPoint("LEFT", farmBtn, "RIGHT", 8, 0)
    resetBtn = barButton(L.LIST_RESET, 140, function() return L.LIST_RESET_TIP end, function() W.ResetBase() end)
    resetBtn:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    addBox = ns.NewSearchBox(bar, 260)
    addBox:SetPoint("LEFT", bar, "LEFT", 6, 0)
    addBox:Hide()
    add = ns.NewListAdd(inset, addBox)
    addBox:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then
            self:SetText("")
        else
            setAdding(false)
        end
    end)
    addBtn:SetScript("OnClick", function()
        GameTooltip:Hide()
        setAdding(not adding)
    end)

    setAdding = function(on)
        on = on and listOf(current) ~= nil or false
        if on == adding then return end
        adding = on
        show()
    end

    local function refreshBar()
        if viewDD then viewDD:OverrideText(menuText("VIEW", ns.db.wishView or "cards")) end
    end

    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local step = rowsView() and (ROW_H + ROW_GAP) * 2 or (CARD_H + GAP)
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * step)))
    end)
    scroll:HookScript("OnVerticalScroll", paintVisible)
    scroll:SetScript("OnSizeChanged", function()
        if pane:IsShown() then layout() end
    end)

    -- followed or let go, lists changed, or a new zone: the best sources change
    W.OnChange(refreshSoon)
    W.OnListsChange(refreshSoon)
    local events = ns.Guard(CreateFrame("Frame"), "WishPane.lua")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", refreshSoon)

    -- The left column: all, in no list, then the lists, each with its box.
    local function listMenu(l, owner)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        local key = l.key
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(l.name)
            if key == W.BASE then
                root:CreateButton(L.LIST_FARM, function() ns.Farm.OpenFor(key) end)
                root:CreateButton(L.LIST_RESET, function() W.ResetBase() end)
                return
            end
            root:CreateCheckbox(L.LIST_ACTIVE, function()
                local x = W.GetList(key)
                return x ~= nil and x.on
            end, function()
                local x = W.GetList(key)
                if x then W.SetActive(key, not x.on) end
            end)
            root:CreateButton(L.LIST_ONLY_THIS, function() W.Only(key) end)
            root:CreateButton(L.LIST_FARM, function() ns.Farm.OpenFor(key) end)
            root:CreateButton(L.LIST_ON_MAP, function() ns.OpenMapPane("l:" .. key) end)
            root:CreateDivider()
            root:CreateButton(L.LIST_RENAME, function() W.AskRename(key) end)
            root:CreateButton(L.LIST_DELETE, function() W.AskDelete(key) end)
        end)
    end

    header:SetFilter(L.FILTER_WISH, function(text)
        query = text
        show()
    end)

    -- a list's page asked from elsewhere (the farm window): its tab opening
    -- next (OnSelect) shows it
    ns.WishOpenList = function(key)
        if listOf("l:" .. key) then current, adding = "l:" .. key, false end
    end

    return {
        OnSelect = function()
            refreshBar()
            show()
        end,
        header = header,
        State = function()
            return { current = current, query = query, scroll = scroll:GetVerticalScroll() }
        end,
        Restore = function(state)
            current, query, adding = state.current or current, state.query or "", false
            header.filter:Fill(query)
            refreshBar()
            show()
            scroll:SetVerticalScroll(state.scroll or 0)
        end,
        NavItems = function()
            local items = {}
            local all = W.List()
            local n = #W.Npcs()
            items[#items + 1] = { kind = "header", fold = "followed", boxes = true, text = L.TAB_WISH }
            items[#items + 1] = { key = "all", text = L.WISH_ALL:format(#all + n), active = current == "all" }
            if n > 0 then
                items[#items + 1] = { key = "npcs", text = L.WISH_NPCS:format(n), active = current == "npcs" }
            end
            local lists = W.Lists()
            if #lists > 0 then
                local loose = 0
                for _, id in ipairs(all) do
                    if #W.ListsOf(id) == 0 then loose = loose + 1 end
                end
                items[#items + 1] = { key = "none", text = L.WISH_LOOSE:format(loose), active = current == "none" }
            end
            items[#items + 1] = { kind = "header", fold = "lists", boxes = true, text = L.NAV_LISTS }
            local base = "l:" .. W.BASE
            items[#items + 1] = { key = base, text = L.LIST_BASE, active = current == base,
                check = W.Applies(W.Base()), tip = L.NAV_BASE_TIP }
            if #lists > 0 then
                local on = 0
                for _, l in ipairs(lists) do on = on + (l.on and 1 or 0) end
                items[#items + 1] = { key = W.EVERY, text = L.SEARCH_CAT_COUNT:format(L.LISTS_EVERY, on),
                    active = current == W.EVERY, tip = L.NAV_EVERY_TIP }
                items[#items + 1] = { kind = "button", key = "tick",
                    text = on == #lists and L.LISTS_UNTICK or L.LISTS_TICK, tip = L.LISTS_TICK_TIP }
            end
            for _, l in ipairs(lists) do
                local n = W.CountAll(l)
                items[#items + 1] = { key = "l:" .. l.key, text = n > 0 and L.SEARCH_CAT_COUNT:format(l.name, n) or l.name,
                    active = current == "l:" .. l.key, check = l.on, tip = L.NAV_LIST_TIP }
            end
            if #lists < W.MAX_LISTS then
                items[#items + 1] = { key = "new", text = "|cff9d9d9d+ " .. L.LIST_NEW .. "|r", tip = L.NAV_NEW_TIP }
            end
            return items
        end,
        OnNav = function(key)
            if key == "new" then
                -- of chosen items: what to put in it
                W.NewMenu(pane, function(k, items)
                    current, adding = "l:" .. k, items == true
                    show()
                end)
                return
            elseif key == "tick" then
                W.SetEvery(W.ActiveState() ~= "all")
                return
            end
            if key ~= current then adding = false end
            current = key
            show()
        end,
        OnNavCheck = function(key, on)
            local l = listOf(key)
            if l then W.SetActive(l.key, on) end
        end,
        OnNavMenu = function(key, owner)
            local l = listOf(key)
            if l and not l.set then listMenu(l, owner) end
        end,
    }
end

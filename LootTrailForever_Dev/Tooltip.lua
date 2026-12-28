local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

local MAX_LINES = 100 -- never more items than this, held key or not

-- Tooltips currently showing our lines.
local shown = setmetatable({}, { __mode = "k" })

-- What the last tooltip was about, for the loot window.
ns.lastSubject = nil

-- Keys held over a tooltip, any key the player picks: "show more" (Ctrl by
-- default) and "where to get it" (Alt by default, on any item).
local MODIFIERS = {
    ALT = IsAltKeyDown,
    CTRL = IsControlKeyDown,
    SHIFT = IsShiftKeyDown,
}

-- A key or a combination ("CTRL", "CTRL-SHIFT", "ALT-F"): every part down.
local function keyHeld(key)
    if not key or key == "NONE" then return false end
    for part in key:gmatch("[^%-]+") do
        local isDown = MODIFIERS[part]
        if isDown then
            if not isDown() then return false end
        else
            if not IsKeyDown then return false end
            local ok, down = pcall(IsKeyDown, part)
            if not (ok and down) then return false end
        end
    end
    return true
end

-- Each shortcut has two keys, as in the game's key bindings: the first one
-- set (for the hints), and whether either is held.
local function isSet(key) return key and key ~= "NONE" end

local function firstKey(a, b)
    if isSet(a) then return a end
    if isSet(b) then return b end
    return nil
end

local function moreKey(db) return firstKey(db.tipMoreKey, db.tipMoreKey2) end

local function hasMoreKey(db)
    return moreKey(db) ~= nil
end

local function moreHeld(db)
    return keyHeld(db.tipMoreKey) or keyHeld(db.tipMoreKey2)
end

local function sourceKey(db)
    return db.tipSources and firstKey(db.tipSourceKey, db.tipSourceKey2) or nil
end

local function hasSourceKey(db)
    return sourceKey(db) ~= nil
end

local function sourceHeld(db)
    return hasSourceKey(db) and (keyHeld(db.tipSourceKey) or keyHeld(db.tipSourceKey2))
end

-- Which watched keys are down, as one number (the watcher compares it).
local function keyState(db)
    return (moreHeld(db) and 1 or 0) + (sourceHeld(db) and 2 or 0)
end

-- "Ctrl-Maj", "Alt-F": each part in the player's language.
function ns.MoreKeyName(key)
    key = key or "NONE"
    if key == "NONE" then return L.KEY_NONE end
    local NAMES = { ALT = L.KEY_ALT, CTRL = L.KEY_CTRL, SHIFT = L.KEY_SHIFT }
    local parts = {}
    for part in key:gmatch("[^%-]+") do
        parts[#parts + 1] = NAMES[part] or (GetBindingText and GetBindingText(part)) or part
    end
    return table.concat(parts, "-")
end

-- Order of the tooltip's items (Settings > Tooltip > Sort).
local COMPARE = {
    chance = function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end,
    quality = function(a, b)
        if a.quality ~= b.quality then return a.quality > b.quality end
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end,
    name = function(a, b)
        local na, nb = ns.ItemName(a.id) or ("\255" .. a.id), ns.ItemName(b.id) or ("\255" .. b.id)
        if na ~= nb then return na < nb end
        return a.id < b.id
    end,
    type = function(a, b)
        local ta, tb = ns.ItemClass(a.id).name, ns.ItemClass(b.id).name
        if ta ~= tb then return ta < tb end
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end,
    priority = function(a, b) return ns.Prio.Less(a, b) end,
}

-- The names of a tooltip's items all start at the same place: a blank of the
-- right width before each chance (a transparent corner of our own picture).
local BLANK = "|TInterface\\AddOns\\" .. ADDON .. "\\Media\\Diamond:1:%d:0:0:64:64:0:2:0:2|t"
local gauge
local function widthOf(text)
    if not gauge then gauge = CreateFrame("Frame"):CreateFontString(nil, "ARTWORK", "GameTooltipText") end
    -- the font of the tooltip's own lines: an interface addon may change it
    local line = GameTooltipTextLeft2
    local file, size, flags
    if line and line.GetFont then file, size, flags = line:GetFont() end
    if file and size and size > 0 then pcall(gauge.SetFont, gauge, file, size, flags or "") end
    gauge:SetText(text)
    return gauge:GetStringWidth() or 0
end
-- chances: as they will be written; back: { a chance = what goes before it }.
local function blanks(chances)
    local wide, out = 0, {}
    for _, c in ipairs(chances) do
        out[c] = out[c] or widthOf(c)
        wide = math.max(wide, out[c])
    end
    for c, w in pairs(out) do
        local n = math.floor(wide - w + 0.5)
        out[c] = n > 0 and BLANK:format(n) or ""
    end
    return out
end
local function chanceOf(e) return ns.FormatPct(e.p) .. ns.RateMark(e) end

-- The chance comes first, so the numbers are easy to scan.
-- What goes next to each chance in the tooltips (setting tipExtra).
local function showOdds(db) return db.tipExtra == nil or db.tipExtra == "both" or db.tipExtra == "odds" end
local function showOwn(db) return db.tipExtra == nil or db.tipExtra == "both" or db.tipExtra == "own" end

-- own: the player's counts for this item ("you: 1 of 150"), or nil; strong:
-- it counts now (followed, or of the lists on).
-- blank: what lines its chance up with the others (blanks).
local function itemLine(e, db, questActive, own, strong, blank)
    local name = ns.ItemName(e.id)
    local text
    if name then
        text = ns.QualityHex(e.quality) .. name .. "|r"
    elseif ns.failed[e.id] then
        text = "|cff808080" .. L.UNKNOWN_ITEM:format(e.id) .. "|r"
    else
        text = "|cff808080" .. L.LOADING:format(e.id) .. "|r"
    end
    if ns.Wish.Is(e.id) then text = ns.Wish.STAR .. " " .. text end
    if db.tipCounts and e.mx > 1 then
        text = text .. " |cffa0a0a0x" .. (e.mn == e.mx and e.mx or (e.mn .. "-" .. e.mx)) .. "|r"
    end
    if e.quest then
        text = text .. " " .. ns.QuestTag(e.id, questActive)
    end
    if e.cond then
        text = text .. " |cffa0a0a0*|r"
    end
    if e.extra then text = text .. ns.EXTRA_MARK end
    if e.way then text = text .. ns.Wish.WayText(e) end -- from its pockets, its skin
    -- what follows the chance ("1 in N", the player's counts) goes right,
    -- greyed and aligned: the name is no longer followed by brackets
    local extra = {}
    if showOdds(db) then extra[#extra + 1] = ns.FormatOdds(e.p) end
    if showOwn(db) then extra[#extra + 1] = own end
    extra[#extra + 1] = ns.Sources.Label(e) -- which database, when it is not the base
    -- the chance of what counts now stands out
    local color = e.thin and ns.THIN_COLOR or strong and "|cffffd100" or "|cffffffff"
    return "  " .. blank .. color .. ns.FormatPct(e.p) .. "|r" .. ns.RateMark(e) .. "  " .. text, table.concat(extra, " · ")
end

-- An item line: the chance and the name on the left, the details right.
local function addItemLine(tooltip, left, right)
    if right and right ~= "" then
        tooltip:AddDoubleLine(left, right, 1, 1, 1, 0.62, 0.62, 0.62)
    else
        tooltip:AddLine(left, 1, 1, 1)
    end
end

-- The addon's small logo before its titles: its lines at a glance.
local function titled(text)
    return "|T" .. ns.ICON_MAIN .. ":14:14:0:0|t " .. text
end

local watcher -- watches the held keys while our lines are shown

-- Nothing of ours in combat, when the player says so.
local function quiet(db)
    return db.combatTip and ns.inCombat
end

-- Our lines are on this tooltip: refresh it when a watched key changes.
local function watch(tooltip)
    shown[tooltip] = true
    local db = ns.db
    if watcher and (hasMoreKey(db) or hasSourceKey(db)) then
        watcher.state = keyState(db)
        watcher:Show()
    end
end

-- What shows is what the lists on take, or the default list (Wishlist.lua).
-- example: a list on its own, for the preview of its page (or W.Every).
local function render(tooltip, list, maxLines, header, subject, example)
    local db, Wish = ns.db, ns.Wish
    local set = example and (example.set or { example }) or nil
    local held = not example and moreHeld(db) -- more lines, of the same lists
    local apart = tooltip.apart -- written aside, for a creature the game hides (below)
    if apart then held = tooltip.more end
    local limit = math.min(MAX_LINES, held and math.max(maxLines, db.tipMoreLines) or maxLines)

    local own, active, worldCount = {}, {}, 0
    -- by priority: the groups folded or hidden wait for the "see more" key,
    -- and a world drop that has a place among the others is listed there; a
    -- list of the player's shows all it holds
    local chosen
    if example then chosen = example.key ~= Wish.BASE and not example.base else chosen = Wish.AnyActive() end
    local prio = db.tipSort == "priority"
    local fold = not held and not chosen
    local focus, later = prio and fold, 0
    local kind, sid = subject.kind, subject.id
    local from, named = Wish.WayOf(kind, sid), Wish.NamesWorld(set)
    local counted = {} -- [entry] = true: followed, or put in a list by the player
    local function add(e)
        local picked = Wish.Picks(e.id, set)
        if e.world and not picked and not named and not (prio and ns.Prio.Group(e) ~= "world") then
            worldCount = worldCount + 1 -- on their own line
        elseif fold and not picked and e.extra == "fold" then
            later = later + 1 -- what the source's first database does not name (Rules.lua)
        elseif focus and not picked and ns.Prio.State(ns.Prio.Group(e)) ~= "show" then
            later = later + 1
        else
            own[#own + 1] = e
            counted[e] = picked or nil
            active[e] = e.quest and ns.QuestState(e.id) == "active"
        end
    end
    for _, e in ipairs(list) do
        if Wish.Takes(e, from, set) then add(e) end
    end
    -- its pockets and its skin
    if kind == "npc" then
        for _, e in ipairs(Wish.WayLoot(sid, set)) do add(e) end
    end
    table.sort(own, COMPARE[db.tipSort] or COMPARE.chance)
    -- what counts first, so the limit never hides it
    if next(counted) then
        local first, rest = {}, {}
        for _, e in ipairs(own) do
            if counted[e] then first[#first + 1] = e else rest[#rest + 1] = e end
        end
        for _, e in ipairs(rest) do first[#first + 1] = e end
        own = first
    end
    -- the player's own counts, and what they saw that the database lacks
    local mine = showOwn(db) and ns.Stats.Get(kind, sid)
    local seen = {}
    if mine then
        local firsts = 0 -- followed ones first here too
        for _, x in ipairs(ns.Stats.Extra(kind, sid, list)) do
            if Wish.Picks(x.id, set) then
                counted[x] = true
                firsts = firsts + 1
                table.insert(seen, firsts, x)
            elseif Wish.Takes(x, from, set) then
                seen[#seen + 1] = x
            end
        end
    end
    local restCount = math.max(0, #own - limit) + later
    if not chosen and #own == 0 and #seen == 0 and later == 0 and worldCount == 0 then
        return
    end

    if not example and not apart then
        subject.time = GetTime()
        ns.lastSubject = subject
        if subject.kind == "object" and ns.Farm then ns.Farm.Seen(subject) end
    end

    if db.tipHeader then
        -- the lists' names: why the rest is not there
        if chosen then header = header .. " · " .. (example and not example.set and example.name or Wish.ActiveNames(2)) end
        tooltip:AddLine(titled(header), 1, 0.82, 0)
    end
    local more = #seen > 0 and math.min(#seen, math.max(3, limit - math.min(limit, #own))) or 0
    local chances = {}
    for i = 1, math.min(limit, #own) do chances[#chances + 1] = chanceOf(own[i]) end
    for i = 1, more do chances[#chances + 1] = chanceOf(seen[i]) end
    local before = blanks(chances)
    local hasCond, hasUnsure, hasThin, hasExtra = false, false, false, false
    for i = 1, math.min(limit, #own) do
        local e = own[i]
        local yours
        if e.statKind then
            yours = showOwn(db) and ns.Stats.Text(e.statKind, sid, e.id)
        else
            yours = mine and ns.Stats.Text(kind, sid, e.id)
        end
        addItemLine(tooltip, itemLine(e, db, active[e], yours or nil, counted[e], before[chanceOf(e)]))
        hasCond = hasCond or e.cond
        hasUnsure = hasUnsure or e.unsure
        hasThin = hasThin or e.thin
        hasExtra = hasExtra or e.extra
    end
    if #seen > 0 then
        if #own > 0 then tooltip:AddLine("  " .. L.STATS_SEEN, 0.75, 0.75, 0.75) end
        for i = 1, more do
            addItemLine(tooltip, itemLine(seen[i], db, false, ns.Stats.Text(kind, sid, seen[i].id),
                counted[seen[i]], before[chanceOf(seen[i])]))
        end
    end
    if chosen and #own == 0 and #seen == 0 and worldCount == 0 then
        tooltip:AddLine("  " .. (example and not example.set and L.TIP_LIST_NONE or L.TIP_LISTS_NONE), 0.62, 0.62, 0.62)
    end
    -- what is left, on one line: "+ 12 more items · World drops: 30 items"
    local rest = {}
    if db.tipRest and restCount > 0 then rest[#rest + 1] = ns.CountText("MORE_COUNT", restCount) end
    if worldCount > 0 then rest[#rest + 1] = ns.CountText("WORLD_COUNT", worldCount) end
    if #rest > 0 then
        tooltip:AddLine("  " .. table.concat(rest, " · "), 0.75, 0.75, 0.75)
    end
    if db.tipValue and not chosen then
        local v = ns.LootValue(list, kind, sid)
        if v > 0 then tooltip:AddLine("  " .. L.VALUE_SHORT:format(ns.MoneyText(v)), 0.75, 0.75, 0.75) end
    end
    if (hasCond or hasUnsure or hasThin or hasExtra) and db.tipLegend then
        local legend = {}
        if hasCond then legend[#legend + 1] = L.CONDITIONAL end
        if hasUnsure then legend[#legend + 1] = L.UNSURE_LEGEND end
        if hasThin then legend[#legend + 1] = L.THIN_LEGEND end
        if hasExtra then legend[#legend + 1] = L.EXTRA_LEGEND end
        tooltip:AddLine("  " .. table.concat(legend, " · "), 0.6, 0.6, 0.6)
    end
    -- the reminders, on one line: "Ctrl: more · Alt-L: see all"
    local hinted = false
    if db.tipHint and (restCount > 0 or worldCount > 0) then
        local hints = {}
        if restCount > 0 and not held and hasMoreKey(db) then
            hints[#hints + 1] = L.HINT_MORE_SHORT:format(ns.MoreKeyName(moreKey(db)))
        end
        hints[#hints + 1] = ns.OpenHintShort()
        tooltip:AddLine("  " .. table.concat(hints, " · "), 0.5, 0.5, 0.5)
        hinted = true
    end
    if not example and not apart then watch(tooltip) end
    tooltip:Show()
    return hinted -- the "see all" reminder is there
end

-- The tooltip of a creature or a chest as one list makes it (its page's
-- preview, ListBoxes.lua).
function ns.PreviewTip(tooltip, l, subject)
    tooltip:AddLine(ns.SubjectName(subject) or "?", 1, 1, 1)
    local drawn = render(tooltip, ns.GetLoot(subject) or {}, ns.db.creatureLines, L.LOOT, subject, l)
    if drawn == nil then tooltip:AddLine("  " .. L.TIP_LIST_NONE, 0.62, 0.62, 0.62) end
    tooltip:AddLine(l.set and L.LISTS_EVERY_PREVIEW or L.LIST_PREVIEW, 0.5, 0.5, 0.5)
    tooltip:Show()
end

-- "Where to get it", on any item while its key is held: where to farm it (the
-- first place of its page, Camps.lua), then its best sources (creatures,
-- chests, bags) with chance, level and place, then the level range of its
-- world drop (Search index, built at the first need).
local refreshTooltips

-- "Where to farm: The Arid Hills (Badlands)      27 creatures · 1 in 4", when
-- its page would open on it; while it is looked for, a line says so.
local function addPlace(tooltip, id)
    if not ns.Camps.First(id) then return end
    local res = ns.Camps.Get(id, true)
    if not res then
        tooltip:AddLine("  " .. L.FARM_PREPARING, 0.62, 0.62, 0.62)
        return
    end
    local e = ns.Camps.Top(res)
    if not e then return end
    local name = ns.Camps.Name(e)
    if e.zone and e.zone ~= name then name = name .. " (" .. e.zone .. ")" end
    local facts = ns.Camps.CountText(e)
    if not res.blind then facts = facts .. " · " .. ns.Camps.OddsText(e.p) end
    addItemLine(tooltip, "  |cffffd100" .. L.TIP_FARM .. "|r " .. name, facts)
end

-- The sources of an item as the player can use them: first the sure ones, then
-- those whose chance rests on a few loots only, last those friendly to the
-- character's side, whatever their chance.
local NPC_WAY = { npc = true, pickpocket = true, skinning = true }
local function usefulFirst(list)
    local out, few, friends = {}, {}, {}
    for _, src in ipairs(list) do
        local friend = NPC_WAY[src.kind] and ns.Camps.Friend(src.id) == true
        table.insert(friend and friends or src.few and few or out, src)
    end
    for _, src in ipairs(few) do out[#out + 1] = src end
    for _, src in ipairs(friends) do
        src.friend = true
        out[#out + 1] = src
    end
    return out
end

local function renderSources(tooltip, id)
    local db, Search = ns.db, ns.Search
    if not Search.IsIndexed() then
        tooltip:AddLine(L.SOURCES_PREPARING, 0.6, 0.6, 0.6)
        Search.WhenIndexed(function()
            refreshTooltips()
            if ns.RefreshSettingsPreview then ns.RefreshSettingsPreview() end
        end)
        return
    end
    local list, world = usefulFirst(Search.ItemSources(id)), Search.ItemWorld(id)
    local vendors, quests = ns.ItemVendors(id), ns.ItemQuests(id)
    local others = {}
    for _, c in ipairs(ns.ItemCrafts(id)) do others[#others + 1] = c end
    for _, w in ipairs(ns.ItemWays(id)) do others[#others + 1] = w end
    if #list == 0 and #world == 0 and #vendors == 0 and #quests == 0 and #others == 0 then
        tooltip:AddLine(L.TIP_NO_SOURCES, 0.6, 0.6, 0.6)
        return
    end
    tooltip:AddLine(titled(L.TIP_SOURCES), 1, 0.82, 0)
    addPlace(tooltip, id)
    local max = math.min(MAX_LINES, db.tipSourceLines or 10)
    local HOW = { pickpocket = L.TIP_PICKPOCKET, skinning = L.TIP_SKINNING, fishing = L.TIP_FISHING }
    local chances, entries = {}, {}
    for i = 1, math.min(max, #list) do
        entries[i] = ns.LootEntry(list[i].kind, list[i].id, id) or false
        chances[i] = ns.FormatPct(list[i].p) .. ns.RateMark(entries[i])
    end
    local before = blanks(chances)
    for i = 1, math.min(max, #list) do
        local src = list[i]
        local ref = { kind = (src.kind == "pickpocket" or src.kind == "skinning") and "npc"
            or (src.kind == "fishing" and "zone") or src.kind, id = src.id }
        local how = HOW[src.kind]
        if src.kind == "object" and ns.ObjectKind(src.id) ~= "chest" then
            how = ns.ObjectKindText(src.id) -- an herb or a vein, not a chest
        end
        local info = { src.friend and L.TIP_FRIEND or nil }
        info[#info + 1] = how
        if ref.kind == "npc" then info[#info + 1] = ns.NpcLevelText(ref.id) end
        if src.kind == "object" then info[#info + 1] = ns.LockText(src.id) end
        info[#info + 1] = ns.PlaceText(ref.kind, ref.id)
        if showOdds(db) then info[#info + 1] = ns.FormatOdds(src.p) end
        if showOwn(db) then info[#info + 1] = ns.Stats.Text(src.kind, src.id, id) end
        local entry = entries[i]
        -- its details right, greyed and aligned, as an item's (addItemLine)
        addItemLine(tooltip, "  " .. before[chances[i]] .. (entry and entry.thin and ns.THIN_COLOR or "|cffffffff") .. ns.FormatPct(src.p)
            .. "|r" .. ns.RateMark(entry) .. "  " .. ns.SubjectLabel(ref), table.concat(info, " · "))
    end
    if #list > max then
        tooltip:AddLine("  " .. ns.CountText("MORE_SOURCES", #list - max), 0.75, 0.75, 0.75)
    end
    -- vendors (how many, at what price) and quests (the first three)
    if #vendors > 0 then
        tooltip:AddLine("  " .. ns.CountText("TIP_VENDORS", #vendors, ns.CostText(id, ns.VendorOf(id), true)), 0.75, 0.75, 0.75)
    end
    for i = 1, math.min(3, #quests) do
        local q = quests[i]
        local status = ns.QuestStatus(q.quest)
        tooltip:AddLine("  " .. L.TIP_QUEST:format(ns.QuestTitle(q.quest), L["QUEST_ROLE_" .. q.role])
            .. (status and " · " .. status or ""), 0.75, 0.75, 0.75)
    end
    if #quests > 3 then
        tooltip:AddLine("  " .. ns.CountText("TIP_MORE_QUESTS", #quests - 3), 0.75, 0.75, 0.75)
    end
    -- made by a profession, with what; disenchanted, conjured...
    for i = 1, math.min(4, #others) do
        local w = others[i]
        local text = ns.OtherWayText(w)
        if w.p then text = text .. " · " .. ns.FormatPct(w.p) end
        tooltip:AddLine("  " .. text, 0.75, 0.75, 0.75)
        local parts = w.way == "craft" and ns.CraftParts(w) or ""
        if parts ~= "" then tooltip:AddLine("    " .. parts, 0.6, 0.6, 0.6) end
    end
    if #others > 4 then
        tooltip:AddLine("  " .. ns.CountText("MORE_SOURCES", #others - 4), 0.75, 0.75, 0.75)
    end
    local lmin, lmax = ns.WorldLevels(id)
    if lmin then
        tooltip:AddLine("  " .. L.TIP_WORLD_SOURCES:format(lmin, lmax), 0.75, 0.75, 0.75)
    end
end

-- The tooltip as the settings being changed make it (the preview of
-- Settings > Tooltip): over(key), a setting not saved yet, or nil. s: what it
-- is on, { kind, id, what }; what: "source" for "Where to get it".
local PREVIEW = {
    npc = { on = "tipCreature", lines = "creatureLines", title = "LOOT" },
    object = { on = "tipObject", lines = "containerLines", title = "CONTENTS" },
    item = { on = "tipContainer", lines = "containerLines", title = "CONTENTS" },
}
function ns.PreviewSettings(tooltip, s, over)
    local real = ns.db
    ns.db = setmetatable({}, { __index = function(_, k)
        local v = over(k)
        if v == nil then v = real[k] end
        return v
    end })
    local ok, err = pcall(function()
        local db = ns.db
        tooltip:AddLine(ns.SubjectName(s) or "?", 1, 1, 1)
        local drawn = false
        if s.what == "source" then
            if db.tipSources then drawn = renderSources(tooltip, s.id) ~= false end
        else
            local p = PREVIEW[s.kind]
            if db[p.on] then
                drawn = render(tooltip, ns.GetLoot(s) or {}, db[p.lines], L[p.title], s,
                    ns.Wish.Every() or ns.Wish.Base()) ~= nil
            end
        end
        if not drawn then tooltip:AddLine(L.SET_PREVIEW_NONE, 0.62, 0.62, 0.62, true) end
        tooltip:AddLine(L.SET_PREVIEW, 0.5, 0.5, 0.5)
        tooltip:Show()
    end)
    ns.db = real
    if not ok then error(err, 0) end
end

local function hasSources(id)
    local Search = ns.Search
    if not Search.IsIndexed() then return false end
    local own, world = Search.SourceCount(id)
    return own + world > 0
end

-- Item tooltips: containers (clams, lockboxes...), and "where to get it" on
-- any item while its key is held.
local function OnItem(tooltip, data)
    if tooltip.fillHidden then return tooltip.fillHidden() end -- one of HiddenPage.lua's
    local db = ns.db
    if not db or not db.enabled or quiet(db) then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    local id = data and data.id
    if issecret(id) or not id or type(id) ~= "number" then return end
    local list = db.tipContainer and ns.GetContainerLoot(id)
    local hinted = false
    if list then
        local subject = { kind = "item", id = id }
        hinted = render(tooltip, list, db.containerLines, L.CONTENTS, subject)
        -- Rows of our own window show item tooltips too: not a hover to log.
        local owner = tooltip.GetOwner and tooltip:GetOwner()
        if not (owner and ns.IsOwnFrame(owner)) then
            ns.PushHistory("recent", subject)
        end
    end
    if not ns.Search.IsIndexed() then
        ns.Search.WhenIndexed(function() end) -- sources ready for the next hover
    end
    local added = false
    local withSources = hasSources(id)
    local hints = {}
    -- followed: a star and a word, first on the reminders' line (no line
    -- of its own unless there is nothing else to say)
    if db.wishItemStars ~= false and ns.Wish.Is(id) then
        hints[#hints + 1] = ns.Wish.STAR .. " |cffffd100" .. L.WISH_FOLLOWED .. "|r"
    end
    if sourceHeld(db) then
        renderSources(tooltip, id)
        added = true
    elseif db.tipHint and hasSourceKey(db) and withSources then
        hints[#hints + 1] = L.HINT_SOURCES:format(ns.MoreKeyName(sourceKey(db)))
    end
    -- Any item with sources or contents: how to open its page.
    if db.tipHint and not hinted and (withSources or list) then
        hints[#hints + 1] = ns.OpenHintShort()
    end
    if #hints > 0 then
        tooltip:AddLine(table.concat(hints, " · "), 0.5, 0.5, 0.5)
        added = true
    end
    if hasSourceKey(db) then
        watch(tooltip)
    end
    if added or hasSourceKey(db) then
        tooltip:Show()
    end
end

local lastDebug
local function debugOnce(msg)
    if msg ~= lastDebug then
        lastDebug = msg
        ns.Debug(msg)
    end
end

-- What a creature or an object gives when an item is used on it (quests: a
-- jar filled on an ooze's corpse), as Questie shows its quest items: the
-- item, its quest state, and on the right the item to use. Shown like quest
-- drops (the boxes of the lists for the two kinds of quest items).
local function addUseLines(tooltip, kind, id, db)
    local gives = ns.UseGives(kind, id)
    if #gives == 0 then return end
    local added, from = false, ns.Wish.WayOf(kind, id)
    for _, g in ipairs(gives) do
        local active = ns.QuestState(g.item) == "active"
        if ns.Wish.Takes({ id = g.item, quest = true }, from) then
            if not added and not shown[tooltip] and not (tooltip.apart and #tooltip.lines > 0) then
                tooltip:AddLine(titled(L.LOOT), 1, 0.82, 0)
            end
            added = true
            local name = ns.ItemName(g.item) or L.LOADING:format(g.item)
            local _, _, quality = ns.GetItemInfo(g.item)
            local left = "  " .. ns.QualityHex(quality or 1) .. name .. "|r " .. ns.QuestTag(g.item, active)
            local tool = ns.ItemName(g.tool) or L.LOADING:format(g.tool)
            tooltip:AddDoubleLine(left, L.USE_WITH:format(tool), 1, 1, 1, 0.62, 0.62, 0.62)
        end
    end
    if added then
        if not tooltip.apart then shown[tooltip] = true end
        tooltip:Show()
    end
end

-- A creature's loot for its tooltip, and how many items its pockets and its
-- skin give; nil: nothing to list.
local function creatureList(npcId, db)
    local list = ns.GetCreatureLoot(npcId)
    -- not in classic-db (Forever's own creatures): what the player saw;
    -- or no loot but an item to use on it
    if not list and showOwn(db) and ns.Stats.Get("npc", npcId) then list = {} end
    if not list and #ns.UseGives("npc", npcId) > 0 then list = {} end
    -- or no loot, but pockets or a skin to show
    local ways = #ns.Wish.WayLoot(npcId)
    if not list and ways > 0 then list = {} end
    return list, ways
end

-- One grey line: no loot, only money, or a creature the database does not know.
local function noLootText(npcId)
    local state = ns.NpcLootState(npcId)
    return (state == "unknown" and L.TIP_LOOT_UNKNOWN) or (state == "money" and L.TIP_MONEY_ONLY) or L.TIP_NO_LOOT
end

local function creatureLines(tooltip, npcId, db, list, ways, subject)
    render(tooltip, list, db.creatureLines, (#list > 0 or ways > 0) and L.LOOT or L.STATS_HEADER, subject)
    addUseLines(tooltip, "npc", npcId, db)
end

-- ---------------------------------------------------------------------------
-- In a dungeon or raid the game hides which creature a unit is (its GUID and
-- its name are secret values). The tooltip of every creature of the instance
-- is written ahead, each as one text, and the game picks the one that has the
-- hidden name (ns.PickByName, Dungeon.lua). When it is none of them: the way
-- to the instance's page. Never marked as shown: nothing may rebuild this
-- tooltip later, the game would leave it empty.
-- ---------------------------------------------------------------------------

local function hex(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- What render writes on in place of a tooltip: the lines, as texts.
local function sheet(more)
    local t = { apart = true, more = more, lines = {} }
    function t:AddLine(text, r, g, b)
        if r and (r < 1 or g < 1 or b < 1) then text = hex(r, g, b) .. text .. "|r" end
        self.lines[#self.lines + 1] = text
    end
    -- no column on the right: one text has none
    function t:AddDoubleLine(left, right, _, _, _, r, g, b)
        self.lines[#self.lines + 1] = left .. "   " .. hex(r, g, b) .. right .. "|r"
    end
    function t:Show() end
    return t
end
ns.TipSheet = sheet

local function hiddenText(npcId, db, more)
    local t = sheet(more)
    local list, ways = creatureList(npcId, db)
    if list then
        creatureLines(t, npcId, db, list, ways, { kind = "npc", id = npcId })
    else
        t:AddLine(noLootText(npcId), 0.6, 0.6, 0.6)
    end
    return #t.lines > 0 and table.concat(t.lines, "\n") or nil
end

-- The instance's creatures, written a few per frame.
local SLICE, DELAY = 5, 0.5 -- creatures per frame; seconds after what makes them out of date
local NAMELESS, TRIES = 3, 5 -- seconds before the names the game did not know yet are asked again, how often
local ready = {} -- [false] and [true] (the "see more" key held): { map, rows = { { name, text } } }

local function startSheets(map, more)
    local ids = {}
    for id in pairs(ns.InstanceNpcs(map)) do ids[#ids + 1] = id end
    table.sort(ids)
    return { map = map, more = more, ids = ids, at = 0, rows = {}, named = {}, nameless = 0 }
end

-- The next n of them; true once there is none left.
local function writeSheets(b, n)
    for _ = 1, n do
        b.at = b.at + 1
        local id = b.ids[b.at]
        if not id then return true end
        local name = ns.CreatureName(id) -- the game's own word: it must be the very same
        local text = name and hiddenText(id, ns.db, b.more)
        local row = text and b.named[name]
        if not name then
            b.nameless = b.nameless + 1
        elseif row and not row.text:find(text, 1, true) then
            row.text = row.text .. "\n" .. text -- two creatures of one name
        elseif text and not row then
            b.named[name] = { name = name, text = text }
            b.rows[#b.rows + 1] = b.named[name]
        end
    end
end

local function hiddenRows(map, db)
    local more = moreHeld(db)
    local b = ready[more]
    if not b or b.map ~= map then
        b = startSheets(map, more)
        writeSheets(b, #b.ids)
        ready[more] = b
    end
    return b.rows
end

-- The tooltips it is on: { line, name, other }, what it takes to write the
-- text again in its place. The game may call twice for one.
local picked = setmetatable({}, { __mode = "k" })

-- Another text for the ones on screen (the key pressed or let go, a change):
-- on the line that is there, since the tooltip itself cannot be rebuilt.
local function rewriteShown()
    local db, map = ns.db, ns.InsideMap()
    if not (map and db and next(picked)) then return end
    local there = UnitExists("mouseover")
    if not issecret(there) and not there then return end -- left: the game is fading it out
    for tooltip, p in pairs(picked) do
        if p.line and tooltip:IsShown() then
            local ok, text = ns.PickByName(p.name, hiddenRows(map, db), p.other)
            if ok then
                p.line:SetText(text)
                tooltip:Show() -- its size
            end
        end
    end
end

-- Out of date (a quest, a name, a list, a setting): written again in a moment,
-- the ones there serve until then.
local writing, again, tries = false, false, 0
local function rewrite()
    if not ns.InsideMap() then
        ready, tries = {}, 0
        return
    end
    if writing then again = true return end
    writing, again = true, false
    local b, done = nil, {}
    local function step()
        local db, map = ns.db, ns.InsideMap()
        if not (map and db and db.enabled and db.tipCreature) then
            writing = false
            return
        end
        if b and b.map ~= map then b, done = nil, {} end
        b = b or startSheets(map, done[false] ~= nil)
        local ok, over = pcall(writeSheets, b, SLICE)
        if not ok then
            writing = false
            ns.Debug(tostring(over))
            return
        end
        if over then done[b.more] = b end
        if not over or (not b.more and hasMoreKey(db)) then -- then the ones for the key
            if over then b = nil end
            C_Timer.After(0, step)
            return
        end
        writing = false
        ready = done
        rewriteShown()
        if again then
            rewrite()
        elseif b.nameless > 0 and tries < TRIES then
            tries = tries + 1
            C_Timer.After(NAMELESS, rewrite)
        end
    end
    C_Timer.After(DELAY, step)
end
ns.Wish.OnChange(rewrite)

-- The name of the unit a tooltip is about, hidden or not: true and the name.
local function unitName(tooltip)
    local ok, name
    if TooltipUtil and TooltipUtil.GetDisplayedUnit then ok, name = pcall(TooltipUtil.GetDisplayedUnit, tooltip) end
    if not ok or (not issecret(name) and type(name) ~= "string") then ok, name = pcall(UnitName, "mouseover") end
    return ok and (issecret(name) or type(name) == "string"), name
end

local function lastLine(tooltip)
    local n = tooltip:NumLines()
    return tooltip.GetLeftLine and tooltip:GetLeftLine(n) or _G[tooltip:GetName() .. "TextLeft" .. n]
end

local function onHidden(tooltip, db)
    debugOnce(L.DBG_SECRET)
    if not db.tipCreature or picked[tooltip] then return end
    local isPlayer = UnitIsPlayer("mouseover")
    if not issecret(isPlayer) and isPlayer then return end -- one of the group
    local p = {}
    picked[tooltip] = p
    local place = db.tipHint and ns.CurrentPlace()
    local hint, how = place and L.HIDDEN_HINT:format(ns.SubjectName(place)), ns.OpenHint()
    local map = ns.InsideMap()
    local rows = map and hiddenRows(map, db)
    local named, name = unitName(tooltip)
    if named and rows and #rows > 0 then
        local grey = hex(0.5, 0.5, 0.5)
        local other = hint and grey .. hint:gsub(": ", ":\n", 1) .. "\n" .. how .. "|r" or nil
        local ok, text = ns.PickByName(name, rows, other)
        if ok then
            tooltip:AddLine(text, 1, 1, 1, false) -- the game shows the tooltip itself, once we are done
            local found, line = pcall(lastLine, tooltip)
            p.line, p.name, p.other = found and line or nil, name, other
            if p.line and hasMoreKey(db) then
                watcher.state = keyState(db)
                watcher:Show()
            end
            return
        end
    end
    if not hint then return end
    tooltip:AddLine(hint, 0.5, 0.5, 0.5, true)
    tooltip:AddLine(how, 0.5, 0.5, 0.5)
    tooltip:Show()
end

-- Unit tooltips: creatures. Secret values are checked before anything else
-- touches them.
local function OnUnit(tooltip, data)
    local db = ns.db
    if not db or not db.enabled or quiet(db) then return end
    if tooltip ~= GameTooltip then return end

    local guid = data and data.guid
    if issecret(guid) then
        onHidden(tooltip, db)
        return
    end
    local unit
    local ok, _, u = pcall(tooltip.GetUnit, tooltip)
    if ok and not issecret(u) and u then
        unit = u
    end
    if not guid and unit then
        guid = UnitGUID(unit)
        if issecret(guid) then
            onHidden(tooltip, db)
            return
        end
    end
    if not guid then
        if ok and issecret(u) then
            onHidden(tooltip, db)
        else
            debugOnce(L.DBG_NO_GUID)
        end
        return
    end

    local npcId, unitType = ns.NpcIdFromGUID(guid)
    if not npcId then
        debugOnce(L.DBG_NOT_NPC:format(tostring(unitType)))
        return
    end
    local name
    if unit then
        local n = UnitName(unit)
        if not issecret(n) and n then
            name = n
            -- transformed on the spot (a zapped giant): the creature it became
            local became = ns.TransformedCreature(npcId, n)
            if became then
                npcId = became
            else
                ns.RememberCreatureName(npcId, n)
            end
        end
    end
    local list, ways = creatureList(npcId, db)
    if not list then
        debugOnce(L.DBG_NO_DATA:format(npcId, name or "?"))
        -- not for the players' totems and guardians
        local mine = unit and UnitPlayerControlled(unit)
        if db.tipCreature and not issecret(mine) and not mine then
            tooltip:AddLine(noLootText(npcId), 0.6, 0.6, 0.6)
            tooltip:Show()
        end
        return
    end
    lastDebug = nil

    local subject = { kind = "npc", id = npcId, name = name }
    if db.tipCreature then creatureLines(tooltip, npcId, db, list, ways, subject) end
    ns.PushHistory("recent", subject)
end

-- The last chest name seen on a tooltip: when a chest opens a moment later,
-- that is its name in the player's language (ns.LearnObjectName).
local lastObject = { name = nil, time = 0 }
local LEARN_DELAY = 10 -- seconds between the tooltip and the loot window

-- World object tooltips: chests on the ground. Forever's tooltip gives no
-- id (only its lines): the chest is found by its name (ns.ObjectFromName).
-- A GUID or an id is still read first, should a client give one.
local function OnObject(tooltip, data)
    local db = ns.db
    if not db or not db.enabled or not db.tipObject or quiet(db) then return end
    if tooltip ~= GameTooltip or not data then return end
    local entry
    local guid = data.guid
    if not issecret(guid) and guid and type(guid) == "string" then
        local kind, _, _, _, _, id = strsplit("-", guid)
        if kind == "GameObject" then entry = tonumber(id) end
    end
    if not entry and not issecret(data.id) and data.id and type(data.id) == "number" then
        entry = data.id
    end
    local name
    local line = data.lines and data.lines[1]
    if line and not issecret(line.leftText) and line.leftText then
        name = line.leftText
        if name ~= lastObject.name or GetTime() - lastObject.time > 2 then ns.Guide.SawObject(name) end
        lastObject.name, lastObject.time = name, GetTime()
    end
    if not entry and name then
        entry = ns.ObjectFromName(name)
    end
    if not entry then
        debugOnce(L.DBG_OBJECT_UNKNOWN:format(name or "?"))
        return
    end
    local list = ns.GetObjectLoot(entry)
    if not list then
        debugOnce(L.DBG_NO_OBJECT:format(entry, name or "?"))
        return
    end
    lastDebug = nil
    if name then
        ns.RememberObjectName(entry, name) -- for search, in the player's language
    end
    local subject = { kind = "object", id = entry, name = name }
    render(tooltip, list, db.containerLines, L.CONTENTS, subject)
    addUseLines(tooltip, "object", entry, db)
    ns.PushHistory("recent", subject)
end

-- A loot window from a chest: the chest is named by the tooltip seen just
-- before (both events: an auto-loot addon may empty the window early).
local function learnObject()
    local name = lastObject.name
    if not name or GetTime() - lastObject.time > LEARN_DELAY then return end
    for slot = 1, GetNumLootItems() do
        local src = { GetLootSourceInfo(slot) }
        for i = 1, #src, 2 do
            local guid = src[i]
            if not issecret(guid) and guid and type(guid) == "string" then
                local kind, _, _, _, _, id = strsplit("-", guid)
                if kind == "GameObject" then
                    ns.LearnObjectName(tonumber(id), name)
                    lastObject.name = nil
                    return
                end
            end
        end
    end
end

function ns.TooltipShowsLoot(tt)
    return shown[tt] and tt:IsShown()
end

-- (declared above, for renderSources)
local function refreshShown()
    for tt in pairs(shown) do
        if tt:IsShown() and tt.RefreshData then
            pcall(tt.RefreshData, tt)
        end
    end
end

function refreshTooltips()
    rewrite()
    refreshShown()
end

ns.RefreshTooltips = refreshTooltips
ns.Camps.OnDone(function() -- "where to farm" is known: it was awaited on a tooltip
    if next(shown) then refreshTooltips() end
    if ns.RefreshSettingsPreview then ns.RefreshSettingsPreview() end
end)

-- Refresh tooltips and the window once item names have loaded, or when the
-- "show more" key changes.
local refreshQueued = false
local function refreshNow()
    refreshQueued = false
    refreshTooltips()
    if ns.RefreshWindow then
        ns.RefreshWindow()
    end
    if ns.RefreshTargetPanel then
        ns.RefreshTargetPanel()
    end
    if ns.RefreshListPage then ns.RefreshListPage() end -- its boxes, its preview
    if ns.RefreshSettingsPreview then ns.RefreshSettingsPreview() end
end

local function queueRefresh()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.1, refreshNow)
end

-- While our lines are shown, check the held keys ("show more", "where to
-- get it") ten times a second: any key can be picked, so the modifier
-- event alone is not enough.
watcher = ns.Guard(CreateFrame("Frame"), "Tooltip.lua")
watcher:Hide()
watcher.elapsed = 0
watcher:SetScript("OnUpdate", function(self, elapsed)
    if not next(shown) and not next(picked) then
        self:Hide()
        return
    end
    self.elapsed = self.elapsed + elapsed
    if self.elapsed < 0.1 then return end
    self.elapsed = 0
    local state = keyState(ns.db)
    if state ~= self.state then
        self.state = state
        refreshShown()
        rewriteShown()
    end
end)

local events = ns.Guard(CreateFrame("Frame"), "Tooltip.lua")
for _, ev in ipairs({ "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "QUEST_LOG_UPDATE",
    "PLAYER_ENTERING_WORLD", "LOOT_CLOSED" }) do
    pcall(events.RegisterEvent, events, ev)
end
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "QUEST_LOG_UPDATE" then
        rewrite()
        if next(shown) then queueRefresh() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "LOOT_CLOSED" then
        rewrite() -- another instance; the player's own counts
        return
    end
    if event == "LOOT_READY" or event == "LOOT_OPENED" then
        learnObject()
        return
    end
    -- ITEM_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED: itemID, success
    if type(arg1) == "number" and ns.pending[arg1] then
        ns.pending[arg1] = nil
        if arg2 == false then
            ns.failed[arg1] = true
        end
        queueRefresh()
    end
end)
for _, ev in ipairs({ "LOOT_READY", "LOOT_OPENED" }) do
    pcall(events.RegisterEvent, events, ev)
end

local function forget(tt)
    shown[tt], picked[tt] = nil, nil
end

for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt then
        tt:HookScript("OnHide", forget)
        if tt:HasScript("OnTooltipCleared") then
            tt:HookScript("OnTooltipCleared", forget)
        end
    end
end

-- the tooltip hooks, protected: an error never breaks the game's tooltip
OnItem, OnUnit, OnObject = ns.Safe(OnItem, "Tooltip.lua"), ns.Safe(OnUnit, "Tooltip.lua"),
    ns.Safe(OnObject, "Tooltip.lua")

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnit)
    if Enum.TooltipDataType.Object then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, OnObject)
    end
else
    -- Older tooltip API (fallback, should not be needed on 16001).
    local function itemFromTooltip(tt)
        local _, link = tt:GetItem()
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then OnItem(tt, { id = id }) end
    end
    local function unitFromTooltip(tt)
        local _, unit = tt:GetUnit()
        if unit then OnUnit(tt, { guid = UnitGUID(unit) }) end
    end
    GameTooltip:HookScript("OnTooltipSetItem", itemFromTooltip)
    GameTooltip:HookScript("OnTooltipSetUnit", unitFromTooltip)
    if ItemRefTooltip then
        ItemRefTooltip:HookScript("OnTooltipSetItem", itemFromTooltip)
    end
end

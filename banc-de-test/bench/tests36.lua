-- Thirty-sixth batch: the loot of a creature the game hides, in a dungeon (28/12).
-- A hidden value here refuses all but what the game allows: being joined to a
-- text, handed to its functions, shown.
local SECRETS = {}
local plainOf
local MT = {
    __concat = function(a, b) return HIDE(plainOf(a) .. plainOf(b)) end,
    __index = function() error("a hidden value was looked into") end,
    __eq = function() error("a hidden value was compared") end,
    __lt = function() error("a hidden value was compared") end,
    __add = function() error("a hidden value was counted with") end,
    __tostring = function() error("a hidden value was read") end,
}
function HIDE(v)
    local h = setmetatable({}, MT)
    SECRETS[h] = v
    return h
end
function plainOf(v) return SECRETS[v] == nil and v or SECRETS[v] end
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false }
HAS = {}
C_Item.GetItemCount = function(id) return HAS[id] or 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local sub = ({ [14047] = 5, [248825] = 6 })[id] -- a cloth, Forever's Fel Leather
    if sub then return id, "class7", "sub", "", 1, 7, sub end
    return instant(id)
end
LEVEL, RANKS, CLASS = 60, {}, "WARRIOR"
UnitLevel = function() return LEVEL end
UnitClass = function() return "Classe", CLASS end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = RANKS[line]
        return r and r > 0 and { rank = r, modifier = 0, maxRank = 300 } or nil
    end,
}
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local SIDE, SPAN = 2500, 40000
local function vec(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local function zoneBox(ui) -- 10000 + map * 1000 + i * 20 + j
    local n = ui - 10000
    local map = math.floor(n / 1000)
    n = n % 1000
    local i, j = math.floor(n / 20), n % 20
    return map, SPAN / 2 - i * SIDE, SPAN / 2 - j * SIDE
end
C_Map.GetMapPosFromWorldPos = function(map, v, ui)
    if map ~= 0 and map ~= 1 then return nil end
    if not ui then return 1414 + map, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    if ui < 10000 then return ui, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    local m, top, left = zoneBox(ui)
    if m ~= map then return nil end
    return ui, vec((left - v.y) / SIDE, (top - v.x) / SIDE)
end
C_Map.GetWorldPosFromMapPos = function(ui, v)
    if ui < 10000 then return nil end
    local m, top, left = zoneBox(ui)
    return m, vec(top - v.y * SIDE, left - v.x * SIDE)
end
C_Map.GetMapInfoAtPosition = function(ui, x, y)
    if ui ~= 1414 and ui ~= 1415 then return nil end
    local z = 10000 + (ui - 1414) * 1000 + math.floor(y * SPAN / SIDE) * 20 + math.floor(x * SPAN / SIDE)
    return C_Map.GetMapInfo(z)
end
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = m >= 10000 and 3 or 2, name = "Zone" .. m, parentMapID = m >= 10000 and 1414 or 947 } end
C_Map.GetBestMapForUnit = function() return 10000 end
AT = { x = -8010, y = -2120, map = 0 }
UnitPosition = function() if not AT then return nil end return AT.x, AT.y, 0, AT.map end
local ALT = false
IsAltKeyDown = function() return ALT end
issecretvalue = function(v) return rawequal(v, SECRET) or (type(v) == "table" and SECRETS[v] ~= nil) end
-- the game's functions: hidden in, hidden out
local calls = 0
local function through(fn)
    return function(...)
        calls = calls + 1
        local a, any = { ... }, false
        for i = 1, select("#", ...) do
            if type(a[i]) == "table" and SECRETS[a[i]] ~= nil then a[i], any = SECRETS[a[i]], true end
        end
        local v = fn(unpack(a, 1, select("#", ...)))
        if any then return HIDE(v) end
        return v
    end
end
C_Intl = {
    CompareStrings = through(function(a, b) return a == b and 0 or a < b and -1 or 1 end),
    IsNormalized = through(function(t) return not t:find("e\204\129", 1, true) end),
}
C_StringUtil = {
    TruncateWhenZero = through(function(n) n = math.floor(n) return n == 0 and "" or ("%d"):format(n) end),
    WrapString = through(function(t, a, b) return t == "" and "" or (a or "") .. t .. (b or "") end),
}
C_CurveUtil = { EvaluateColorValueFromBoolean = through(function(b, x, y) if b then return x end return y end) }
Enum.CollationStrength, Enum.NormalizationForm = { Identical = 4 }, { Nfc = 0 }
C_TooltipInfo = C_TooltipInfo or {}
C_TooltipInfo.GetHyperlink = function(link)
    local id = link:match("^unit:Creature%-0%-%d+%-%d+%-%d+%-(%d+)") or link:match("(%d+)%-%d+$")
    return id and { lines = { { leftText = "Créature " .. id } } } or nil
end
local INSIDE = 36 -- the Deadmines
IsInInstance = function() return INSIDE ~= nil, INSIDE and "party" or "none" end
GetInstanceInfo = function() return "", INSIDE and "party" or "none", 0, "", 0, 0, false, INSIDE or 0 end
local CTRL = false
IsControlKeyDown = function() return CTRL end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
local db, L = ns.db, ns.L
local pass, fail = 0, 0
local function ok(c, what) if c then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end end
local function has(s, w) return s:find(w, 1, true) ~= nil end

local ADDS, SHOWS = 0, 0
GameTooltip.AddLine = function(_, t) ADDS = ADDS + 1 TIPLINES[#TIPLINES + 1] = t end
GameTooltip.AddDoubleLine = function(_, a, b) ADDS = ADDS + 1 TIPLINES[#TIPLINES + 1] = a .. " / " .. b end
-- its last line, and what is written over it once it is there
local LINES = {}
GameTooltip.NumLines = function() return #TIPLINES end
GameTooltip.GetLeftLine = function(_, n)
    LINES[n] = LINES[n] or { SetText = function(_, t) TIPLINES[n] = t end }
    return LINES[n]
end
GameTooltip.IsShown = function() return true end
local function clear()
    for _, fn in ipairs({ GameTooltip.scripts and GameTooltip.scripts.OnTooltipCleared or false }) do if fn then fn(GameTooltip) end end
end
-- the tooltip over a creature the game hides, as the player sees it
local function hover(name, again)
    if not again then TIPLINES = {} ADDS = 0 clear() end
    UNITS.mouseover = { guid = HIDE("?"), name = HIDE(name) }
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    local out = {}
    for _, l in ipairs(TIPLINES) do out[#out + 1] = plainOf(l) end
    return table.concat(out, "\n")
end
local function seen(t) return (t:gsub("|c00000001|r", ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- 1. a boss of the Deadmines: its own loot, all of it hidden from the addon
local EDWIN, SMITE = 639, 646
ok(ns.InstanceNpcs(36)[EDWIN] and ns.InstanceNpcs(36)[SMITE], "both are in the Deadmines")
local function best(id)
    local top
    for _, e in ipairs(ns.GetCreatureLoot(id)) do if not e.world and not e.quest and (not top or e.p > top.p) then top = e end end
    return ns.ItemName(top.id)
end
local t = hover("Créature " .. EDWIN)
ok(ADDS == 1 and issecretvalue(TIPLINES[1]), "one line, that stays hidden: " .. ADDS)
ok(has(seen(t), L.LOOT) and has(seen(t), best(EDWIN)), "its loot: " .. seen(t):sub(1, 200))
ok(not has(t, best(SMITE)) and not has(seen(t), "Monstre caché"), "nobody else's, and no pointer to the page")
ok(select(2, t:gsub("|c0000000", "")) == 1, "one text alone came out")
ok(has(seen(hover("Créature " .. SMITE)), best(SMITE)), "another boss: his")
ok(ns.lastSubject == nil or ns.lastSubject.id ~= SMITE, "the addon does not know who it is")
-- the game may call twice for the same tooltip
hover("Créature " .. EDWIN)
hover("Créature " .. EDWIN, true)
ok(ADDS == 1, "called twice: said once: " .. ADDS)

-- 2. quest items say so, and follow the lists
do
    local quest, who
    for id in pairs(ns.InstanceNpcs(36)) do
        for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
            if e.quest and not quest and ns.ItemName(e.id) then quest, who = e, id end
        end
    end
    ok(quest ~= nil, "a quest item of the Deadmines")
    db.creatureLines = 40
    local state = ns.QuestState
    ns.QuestState = function(id) if quest and id == quest.id then return "active" end return state(id) end
    ns.RefreshTooltips() RunTimers(200)
    local text = seen(hover("Créature " .. who))
    ok(has(text, ns.ItemName(quest.id)), "on the creature that gives it: " .. ns.ItemName(quest.id))
    ns.QuestState = state
end

-- 3. somebody it does not know: the way to the instance's page
t = seen(hover("Personne"))
ok(has(t, "Monstre caché") and has(t, ns.OpenHint()) and not has(t, L.LOOT .. "\n"), "a name nobody has: " .. t)
db.tipHint = false
t = seen(hover("Personne"))
ok(t == "", "no reminders wanted: nothing: " .. t)
db.tipHint = true

-- 4. more lines with the key, held before or pressed while it shows
do
    db.creatureLines = 2
    ns.RefreshTooltips() RunTimers(200)
    local function lines(t) return select(2, seen(t):gsub("\n", "")) end
    local function there() return plainOf(TIPLINES[1]) end
    local less = lines(hover("Créature " .. EDWIN))
    ok(has(seen(there()), "Ctrl"), "it says the key: " .. seen(there()):sub(-120))
    CTRL = true
    local more = lines(hover("Créature " .. EDWIN))
    ok(more > less and not has(seen(there()), "Ctrl"), "held before: " .. less .. ", " .. more)
    CTRL = false
    hover("Créature " .. EDWIN)
    ok(lines(there()) == less, "let go: as before")
    local tick
    for _, f in ipairs(FRAMES) do
        if f.shown and f.elapsed and f.state ~= nil and f.scripts.OnUpdate then
            tick = function() f.scripts.OnUpdate(f, 1) end
        end
    end
    ok(tick ~= nil, "the keys are watched")
    if tick then
        CTRL = true tick()
        ok(lines(there()) == more and #TIPLINES == 1, "pressed while it shows: " .. lines(there()) .. " of " .. more)
        ok(issecretvalue(TIPLINES[1]) and has(seen(there()), best(EDWIN)), "still his, still hidden")
        CTRL = false tick()
        ok(lines(there()) == less, "let go while it shows")
        -- it is fading out: left alone
        UNITS.mouseover = nil
        CTRL = true tick()
        ok(lines(there()) == less, "the mouse has left: not touched")
        CTRL = false tick()
        clear() TIPLINES = {}
        CTRL = true tick() CTRL = false
        ok(#TIPLINES == 0, "cleared: forgotten")
    end
    db.creatureLines = 10
end

-- 5. one of the group, a reader outside, the options
UnitIsPlayer = function() return true end
ok(hover("Quelqu'un") == "", "a player of the group: nothing")
UnitIsPlayer = function() return HIDE(false) end
ok(has(seen(hover("Créature " .. SMITE)), best(SMITE)), "even that hidden: fine")
db.tipCreature = false
ok(hover("Créature " .. SMITE) == "", "no loot on creatures' tooltips: nothing")
db.tipCreature = true

-- 6. the texts are written ahead, a few per frame, and again after a change
do
    ns.RefreshTooltips()
    RunTimers(200)
    calls = 0
    local before = seen(hover("Créature " .. EDWIN))
    local n = 0
    for _ in pairs(ns.InstanceNpcs(36)) do n = n + 1 end
    ok(calls <= n * 9 + 5, "a hover asks the game little: " .. calls .. " calls for " .. n)
    db.tipHeader = false
    ns.RefreshTooltips()
    RunTimers(200)
    local after = seen(hover("Créature " .. EDWIN))
    ok(before:find("^%s*" .. L.LOOT) and not after:find("^%s*" .. L.LOOT .. "\n") and has(after, best(EDWIN)), "a setting changed: written again")
    db.tipHeader = true
    ns.RefreshTooltips()
    RunTimers(200)
    INSIDE = 48 -- Blackfathom Deeps
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
    RunTimers(200)
    ok(has(seen(hover("Créature " .. EDWIN)), "Monstre caché"), "another instance: he is not there")
    INSIDE = nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
    RunTimers(5)
    local text = hover("Créature " .. EDWIN)
    ok(not has(text, best(EDWIN)), "outside: not tried")
    INSIDE = 36
end

-- 7. a game that lacks the functions, or refuses: as before
do
    local kept = C_Intl
    C_Intl = nil
    t = seen(hover("Créature " .. EDWIN))
    ok(has(t, "Monstre caché") and ADDS == 2, "without them: the way to the page: " .. t)
    C_Intl = { CompareStrings = function() end, IsNormalized = kept.IsNormalized }
    t = seen(hover("Créature " .. EDWIN))
    ok(has(t, "Monstre caché") and ADDS == 2, "an answer that does not come: the same")
    C_Intl = kept
    ok(has(seen(hover("Créature " .. EDWIN)), best(EDWIN)), "back")
end

-- 8. every instance: its creatures' texts can be written, two of one name together
do
    local bad, places, most = 0, 0, 0
    for map in pairs(ns.data.instanceNpcs or {}) do
        INSIDE = map < 1000 and map or 36
        FireEvent("PLAYER_ENTERING_WORLD", false, false)
        local id = next(ns.InstanceNpcs(map))
        if id then
            places = places + 1
            local good, err = pcall(hover, "Créature " .. id)
            if not good or #TIPLINES == 0 then bad = bad + 1 print(map, err) end
        end
    end
    ok(places > 20 and bad == 0, "every instance: " .. places .. ", " .. bad .. " wrong")
end
print("passed " .. pass .. ", failed " .. fail)

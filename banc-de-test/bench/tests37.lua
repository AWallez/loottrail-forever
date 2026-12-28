-- Thirty-seventh batch: the page of a creature the game hides (28/12).
-- A hidden value here refuses all but what the game allows: being joined to a
-- text, handed to its functions, shown.
local SECRETS = {}
local plainOf
local MT = {
    __concat = function(a, b) return HIDE(plainOf(a) .. plainOf(b)) end,
    __index = function() error("a hidden value was looked into") end,
    __eq = function() error("a hidden value was compared", 2) end,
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
local function seen(t) return (t:gsub("|c00000001|r", ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- a text's width is as hidden as the text
do
    local meta = getmetatable(UIParent)
    local index = meta.__index
    meta.__index = function(t, k)
        if (k == "GetStringWidth" or k == "GetUnboundedStringWidth" or k == "GetText") and issecretvalue(rawget(t, "text_")) then
            return function() return HIDE(100) end
        end
        if k == "SetVertexColor" then return function(self, _, _, _, a) self.alpha_ = a end end
        return index(t, k)
    end
end
local M, H = ns.Loot, ns.HiddenPage
UnitLevel = function(u) return (u == "mouseover" or u == "target") and 21 or 60 end
UnitClassification = function() return "elite" end
local EDWIN, SMITE = 639, 646
local function hide(unit, id)
    UNITS[unit] = id and { guid = HIDE("?"), name = HIDE("Créature " .. id) } or nil
    FireEvent(unit == "target" and "PLAYER_TARGET_CHANGED" or "UPDATE_MOUSEOVER_UNIT")
end
local function lines()
    local out = {}
    for _, row in ipairs(H.list.rows) do
        if row.shown and row.item then
            out[#out + 1] = seen(plainOf(row.text.text_)) .. " = " .. seen(plainOf(row.right.text_))
        end
    end
    return table.concat(out, "\n")
end
local function best(id)
    local top
    for _, e in ipairs(ns.GetCreatureLoot(id)) do if not e.world and not e.quest and (not top or e.p > top.p) then top = e end end
    return ns.ItemName(top.id)
end
local function open() return ns.IsMainShowing("loot") end

-- 1. the key, over a boss the game hides: his page
hide("mouseover", EDWIN)
ns.OpenFromContext(true)
H.list.frame.scripts.OnSizeChanged(H.list.frame) -- its rows, as the game lays them out
RunTimers(60)
ok(open() and H.Showing(), "his page opens")
ok(issecretvalue(H.header.title.text_) and plainOf(H.header.title.text_) == "Créature " .. EDWIN, "his name, still hidden")
ok(has(H.header.sub.text_, "21") and has(H.header.sub.text_, "élite"), "his level and rank: " .. H.header.sub.text_)
local t = lines()
ok(has(t, best(EDWIN)) and not has(t, best(SMITE)), "his loot, not another's: " .. t:sub(1, 200))
ok(has(t, "%"), "with its chances")
ok(M.Subject().kind == "place" and M.Subject().id == 36, "over the page of the instance")
-- the very lines of his real page
do
    local mine = {}
    for _, l in ipairs(M.LinesOf(EDWIN, 80)) do mine[#mine + 1] = seen(l.left) .. " = " .. seen(l.right or "") end
    ok(#mine > 3 and t == table.concat(mine, "\n"):sub(1, #t), "all the lines of his page, in order: " .. #mine)
    ok(M.Subject().kind == "place", "writing them leaves the page alone")
end
-- the stripes stop with him
do
    local rows, his = H.list.rows, M.LinesOf(EDWIN, 80)
    local n, good = #his, true
    for i, l in ipairs(his) do
        if rows[i] and rows[i].item and plainOf(rows[i].band.alpha_) ~= (l.band and ns.BAND_ALPHA or 0) then good = false end
    end
    ok(good, "a stripe under a line, not under a title")
    if rows[n + 1] and rows[n + 1].item then ok(plainOf(rows[n + 1].band.alpha_) == 0, "none past the last") end
end

-- 2. the key again closes it; over another, it goes to him
ns.OpenFromContext(true)
ok(not ns.IsMainShowing(), "the same key closes it")
ns.OpenFromContext(true) RunTimers(60)
ok(open() and H.Showing(), "and opens it again")
hide("mouseover", SMITE)
ns.OpenFromContext(true) RunTimers(60)
ok(open() and has(lines(), best(SMITE)) and not has(lines(), best(EDWIN)), "another creature: his page, not closed")

-- 3. Back and Forward
ns.GoBack() RunTimers(60)
ok(H.Showing() and has(lines(), best(EDWIN)), "Back: the one before: " .. lines():sub(1, 80))
ns.OpenWindow({ kind = "npc", id = 68 }) RunTimers(60)
ok(not H.Showing() and M.Subject().id == 68, "a usual page takes its place")
ns.GoBack() RunTimers(60)
ok(H.Showing() and has(lines(), best(EDWIN)), "Back: his page again")
H.header.button.scripts.OnClick(H.header.button)
ok(not H.Showing() and M.Subject().kind == "place", "its button: the instance's page")
ns.GoBack() RunTimers(60)
ok(H.Showing(), "Back from there too")

-- 4. the target: followed from a creature's page, hidden or not
hide("mouseover", nil)
hide("target", SMITE) RunTimers(60)
ok(H.Showing() and has(lines(), best(SMITE)), "the page follows the target")
ns.OpenWindow({ kind = "place", id = 36 })
hide("target", EDWIN) RunTimers(60)
ok(not H.Showing(), "not from the instance's page, being read")
db.followTarget = false
ns.OpenWindow({ kind = "npc", id = 68 })
hide("target", SMITE) RunTimers(60)
ok(not H.Showing() and M.Subject().id == 68, "nor when the player does not want it")
db.followTarget = nil
ns.OpenFromContext(true) RunTimers(60)
ok(H.Showing() and has(lines(), best(SMITE)), "nothing under the mouse: the key goes to the target")
ns.OpenFromContext(true)
ok(not ns.IsMainShowing(), "and closes it")

-- 5. one of the group, somebody unknown, a game that refuses
UnitIsPlayer = function() return true end
hide("mouseover", EDWIN)
ns.OpenFromContext(false) RunTimers(60)
ok(open() and not H.Showing() and M.Subject().kind == "place", "a player: the instance's page")
UnitIsPlayer = function() return false end
UNITS.mouseover.name = HIDE("Personne")
ns.OpenFromContext(false) RunTimers(60)
ok(H.Showing() and has(lines(), L.LOOT_UNKNOWN), "a name nobody has: said so: " .. lines():sub(1, 100))
local kept = C_Intl
C_Intl = nil
hide("mouseover", SMITE)
ns.OpenFromContext(false) RunTimers(60)
ok(open() and not H.Showing() and M.Subject().kind == "place", "without the game's functions: the instance's page, as before")
C_Intl = kept

-- 6. a boss being fought is named in clear: his real page
FireEvent("ENCOUNTER_START", 1, "Créature " .. EDWIN, 1, 5)
if ns.ActiveBoss() then
    ns.OpenFromContext(false) RunTimers(60)
    ok(not H.Showing() and M.Subject().kind == "npc", "a boss's fight: his real page")
end
FireEvent("ENCOUNTER_END", 1)

-- 7. nothing hidden is saved, the window built again
do
    hide("mouseover", EDWIN)
    ns.OpenFromContext(false) RunTimers(60)
    local function clean(v, depth)
        if issecretvalue(v) then return false end
        if type(v) == "table" and depth < 8 then
            for _, x in pairs(v) do if not clean(x, depth + 1) then return false end end
        end
        return true
    end
    ok(H.Showing() and clean(_G[NAME .. "DB"], 0), "nothing hidden in the saved settings")
    ns.RefreshWindow() RunTimers(60)
    ok(has(lines(), best(EDWIN)), "names that arrive: written again, still him")
end
print("passed " .. pass .. ", failed " .. fail)

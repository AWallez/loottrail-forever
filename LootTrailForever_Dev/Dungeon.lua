local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- In a dungeon or a raid: which wing the player is in, and which boss is
-- being fought. Inside, the game hides from addons which creature a unit is,
-- but it names a boss when its fight starts.

-- A value the addon may read, or nil.
local function read(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or issecret(v) then return nil end
    return v
end

-- The instance map the player is in, or nil.
local function insideMap()
    local inside = IsInInstance()
    if issecret(inside) or not inside then return nil end
    local map = select(8, GetInstanceInfo())
    if issecret(map) or type(map) ~= "number" then return nil end
    return map
end
ns.InsideMap = insideMap

-- ---------------------------------------------------------------------------
-- The wing (Data/Dungeons.lua): from the door the player came in by, the name
-- of the room, or the boss being fought. Kept in the settings
-- (db.wing = { map, id }) through a reload, forgotten outside.
-- ---------------------------------------------------------------------------

local DOOR_REACH = 150 -- yards from the last place outside to the door taken
local SAMPLE = 1       -- seconds between two looks at where the player is outside
local outside          -- { x, y, map }: the last place outside

local function sample()
    if insideMap() then return end
    local x, y, map = ns.Guide.Here()
    if x then outside = { x, y, map } end
end

-- Who shows where the player is.
local function wingChanged()
    if ns.IsMainShowing and ns.IsMainShowing() then ns.RefreshNav() end
    if ns.RefreshTargetPanel then ns.RefreshTargetPanel() end
end

local function setWing(map, id)
    local w = ns.db.wing
    if w and w.map == map and w.id == id then return end
    ns.db.wing = { map = map, id = id }
    wingChanged()
end

-- The wing the player is in, on this instance's map; nil when nothing says.
function ns.CurrentWing(map)
    local w = ns.db and ns.db.wing
    return w and w.map == map and w.id or nil
end

local function byDoor(map)
    if not outside then return nil end
    local best, bestD
    for _, id in ipairs(ns.WingsOf(map) or {}) do
        for _, p in ipairs(ns.Guide.Doors(id)) do
            if p.map == outside[3] then
                local d = (p.x - outside[1]) ^ 2 + (p.y - outside[2]) ^ 2
                if d < DOOR_REACH * DOOR_REACH and (not bestD or d < bestD) then best, bestD = id, d end
            end
        end
    end
    return best
end

local rooms = {} -- instance map -> { [folded room name] = wing }
local function byRoom(map)
    local wings = ns.WingsOf(map)
    if not wings then return nil end
    if not rooms[map] then
        rooms[map] = {}
        for _, id in ipairs(wings) do
            for name in (ns.data.wings[id].rooms or ""):gmatch("[^|]+") do rooms[map][ns.Fold(name)] = id end
        end
    end
    for _, fn in ipairs({ GetSubZoneText or false, GetMinimapZoneText or false }) do
        local name = fn and read(fn)
        local id = type(name) == "string" and rooms[map][ns.Fold(name)]
        if id then return id end
    end
end

local function lookRoom()
    local map = insideMap()
    local id = map and byRoom(map)
    if id then setWing(map, id) end
end

-- ---------------------------------------------------------------------------
-- The boss being fought: ENCOUNTER_START names it in clear.
-- ---------------------------------------------------------------------------

local activeBoss

function ns.ActiveBoss() return activeBoss end

-- The creature of this instance with that name (the game's language, or
-- English), or nil. The fight's number is kept once matched
-- (db.encounters[number] = creature).
local function bossNamed(map, encounter, name)
    local known = ns.db.encounters and ns.db.encounters[encounter]
    if known then return known end
    if type(name) ~= "string" or name == "" then return nil end
    local want = ns.Fold(name)
    local english = ns.data.creatureNames or {}
    -- the known bosses first: the game reads a name each time
    for _, boss in ipairs({ true, false }) do
        for id in pairs(ns.InstanceNpcs(map)) do
            if ns.IsBoss(id) == boss and ((english[id] and ns.Fold(english[id]) == want)
                or ns.Fold(ns.SubjectName({ kind = "npc", id = id }) or "") == want) then
                ns.db.encounters = ns.db.encounters or {}
                ns.db.encounters[encounter] = id
                return id
            end
        end
    end
end

local function fightStarts(encounter, name)
    local map = insideMap()
    if not map or issecret(encounter) or issecret(name) then return end
    local id = bossNamed(map, encounter, name)
    if not id then return end
    activeBoss = id
    if not ns.IsBoss(id) then -- the lists did not say so (Forever's own)
        ns.db.bosses = ns.db.bosses or {}
        ns.db.bosses[id] = true
        ns.Sources.Forget(id)
    end
    -- a boss of one wing alone says where the player is
    local wing = ns.PlaceOf("npc", id)
    if wing and wing ~= map and ns.WingMap(wing) == map then setWing(map, wing) end
    ns.Loot.FollowBoss(id)
end

-- ---------------------------------------------------------------------------
-- The right text among many, for a creature the game hides. Its name cannot be
-- read, but the game lets it be handed to some of its own functions and put on
-- the screen: they compare it with each name known, and only the text of the
-- creature so named comes out. The addon never learns which one it is.
-- (The idea is Questie's, the code is ours.)
-- ---------------------------------------------------------------------------

local ODD = "e\204\129" -- an e, then its accent apart: a text the game calls "not normalized"

-- The hidden name against each row's ({ name, ... }): what ns.MatchText and
-- ns.MatchAlpha need to show what goes with the right one.
local function compare(hidden, rows)
    local digits, wrap = C_StringUtil.TruncateWhenZero, C_StringUtil.WrapString
    local choose, IDENTICAL, NFC = C_CurveUtil.EvaluateColorValueFromBoolean, Enum.CollationStrength.Identical,
        Enum.NormalizationForm.Nfc
    local same, one, none = {}, {}, 1
    for i, row in ipairs(rows) do
        -- nothing for the same name, an odd text for any other
        local odd = wrap(digits(C_Intl.CompareStrings(hidden, row.name, IDENTICAL)), ODD, "")
        same[i] = C_Intl.IsNormalized(odd, NFC)
        one[i] = digits(choose(same[i], 1, 0)) -- "1" for the same name, else nothing
        none = choose(same[i], 0, none)
    end
    return { n = #rows, same = same, one = one, none = digits(none) }
end

-- hidden: a name, hidden or not. Back: true and the match; false when the
-- game cannot.
function ns.NameMatch(hidden, rows)
    return pcall(compare, hidden, rows)
end

-- of(i): the text that goes with row i, or nil; other: what to say when it is
-- none of them, or nil. The text may only be shown: not read, compared nor
-- even tested.
function ns.MatchText(m, of, other)
    local wrap = C_StringUtil.WrapString
    local out = ""
    -- the "1" ends a colour code, nobody sees it
    for i = 1, m.n do
        local text = of(i)
        if text then out = out .. wrap(m.one[i], "|c0000000", "|r" .. text) end
    end
    if other then out = out .. wrap(m.none, "|c0000000", "|r" .. other) end
    return out
end

-- `alpha` when of(i) is there for the right row, else 0: only to be shown too.
function ns.MatchAlpha(m, of, alpha)
    local choose, a = C_CurveUtil.EvaluateColorValueFromBoolean, 0
    for i = 1, m.n do
        if of(i) then a = choose(m.same[i], alpha, a) end
    end
    return a
end

-- Both at once, for rows { { name, text }, ... }: true and the text, or false.
function ns.PickByName(hidden, rows, other)
    local ok, m = ns.NameMatch(hidden, rows)
    if not ok then return false end
    return true, ns.MatchText(m, function(i) return rows[i].text end, other)
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

local events = ns.Guard(CreateFrame("Frame"), "Dungeon.lua")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "LOADING_SCREEN_ENABLED", "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_START", "ENCOUNTER_END" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, a, b)
    if not ns.db then return end
    if event == "PLAYER_LEAVING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
        sample()
    elseif event == "PLAYER_ENTERING_WORLD" then
        local login, reload = a, b
        local map = insideMap()
        activeBoss = nil
        if not map then
            ns.db.wing = nil
            sample()
            return
        end
        -- a reload or a login inside: where it was; else the door just taken
        if not (login or reload) or (ns.db.wing and ns.db.wing.map ~= map) then
            local id = byDoor(map)
            ns.db.wing = id and { map = map, id = id } or nil
            outside = nil
        end
        lookRoom()
    elseif event == "ENCOUNTER_START" then
        fightStarts(a, b)
    elseif event == "ENCOUNTER_END" then
        activeBoss = nil
    else
        lookRoom()
    end
end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(SAMPLE, ns.Safe(sample, "Dungeon.lua")) end

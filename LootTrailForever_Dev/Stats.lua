local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- The player's own loot, counted on this account and shown next to the
-- database's chances ("you: 1 of 150"). For what classic-db lacks
-- (Forever's own creatures and items), it is the only data there is.
--
-- Kept in the player's own personal database (Personal.lua): by kind, then by
-- source, { n = times, [itemId] = times the item was there }
--   npc         creatures killed (alone, by the player) or looted: a corpse
--               counts once, empty corpses too (their kill is seen)
--   pickpocket  Pick Pocket cast on a creature, once per creature
--   skinning    creatures skinned: a corpse opened right after is not one
--   object      chests and nodes opened
--   item        containers opened from the bags
-- In a group, only the corpses the player opens count: the others may be
-- someone else's to loot, which looks the same as an empty one. The window
-- shows what the corpse holds, not the player's share of it, and says which
-- corpse it is even in a dungeon, where the game hides who a unit is: there
-- too, alone or not, only the opened ones count. The combat log is not used
-- (closed to addons on this client): a kill is a dead unit the player tapped,
-- seen as the target or on a nameplate.

local S = {}
ns.Stats = S

local counted, gotItem = {}, {} -- this session: "kind:guid", "kind:guid:item"
local lastCast = { name = nil, time = 0 }
local lastContainer = { id = nil, time = 0 }
local RECENT = 3 -- seconds between a cast (or a bag click) and its loot window
local corpses = {} -- guid -> when: opened after a skinning, with more than a skin
local PICKPOCKET, SKINNING, GATHER

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end

local function names()
    if PICKPOCKET then return end
    PICKPOCKET, SKINNING = spellName(921), spellName(8613)
    GATHER = {}
    for _, id in ipairs({ 2575, 2366 }) do -- Mining, Herb Gathering: on corpses too
        local n = spellName(id)
        if n then GATHER[n] = true end
    end
end

function S.Enabled()
    return ns.db and ns.db.trackLoot ~= false
end

local function store(kind)
    return ns.Personal.Own()[kind]
end

local function parse(guid)
    if issecret(guid) or not guid then return nil end
    local t, _, _, _, _, id = strsplit("-", guid)
    if t == "Creature" or t == "Vehicle" then return "npc", tonumber(id) end
    if t == "GameObject" then return "object", tonumber(id) end
    if t == "Item" then return "item" end
end

-- One more time for this source (once per guid), then each item once.
local function bump(kind, id, guid)
    local key = kind .. ":" .. guid
    if counted[key] then return end
    counted[key] = true
    local t = store(kind)
    local e = t[id]
    if not e then
        e = { n = 0 }
        t[id] = e
    end
    e.n = e.n + 1
end

local function bumpItem(kind, id, guid, item)
    local key = kind .. ":" .. guid .. ":" .. item
    if gotItem[key] then return end
    gotItem[key] = true
    local e = store(kind)[id]
    if e then e[item] = (e[item] or 0) + 1 end
end

-- A kill: a dead creature the player tapped, not a friend's. Not in a group:
-- its corpse may be another player's.
local function checkDead(unit)
    if not S.Enabled() or IsInGroup() or not UnitExists(unit) then return end
    local dead = UnitIsDead(unit)
    if issecret(dead) or not dead then return end
    if UnitIsPlayer(unit) or UnitIsFriend("player", unit) then return end
    local denied = UnitIsTapDenied(unit)
    if issecret(denied) or denied then return end
    local kind, id = parse(UnitGUID(unit))
    if kind == "npc" and id then bump("npc", id, UnitGUID(unit)) end
end

local function onCast(spellID)
    if issecret(spellID) or not spellID then return end
    names()
    local name = spellName(spellID)
    if not name then return end
    lastCast.name, lastCast.time = name, GetTime()
    if name == PICKPOCKET and S.Enabled() then
        -- the attempt counts, empty pockets too: classic-db's chances are per attempt
        local guid = UnitGUID("target")
        local kind, id = parse(guid)
        if kind == "npc" and id then bump("pickpocket", id, guid) end
    end
end

local function onLoot()
    if not S.Enabled() then return end
    if IsFishingLoot and IsFishingLoot() then return end
    local slots = GetNumLootItems()
    if issecret(slots) or not slots then return end
    names()
    local now = GetTime()
    local cast = (now - lastCast.time) < RECENT and lastCast.name or nil
    local onCorpse = "npc"
    if cast == PICKPOCKET then
        onCorpse = "pickpocket"
    elseif cast == SKINNING then
        onCorpse = "skinning"
    elseif cast and GATHER[cast] then
        onCorpse = nil -- mining or herbs on a corpse: not its loot
    end
    if onCorpse == "skinning" then
        for slot = 1, slots do
            local link = GetLootSlotLink(slot)
            if not issecret(link) then
                local item = link and tonumber(link:match("item:(%d+)")) -- none: money
                local src = { GetLootSourceInfo(slot) }
                for i = 1, #src, 2 do
                    local kind, id = parse(src[i])
                    if kind == "npc" and not (item and ns.IsSkin(item, id)) then corpses[src[i]] = now end
                end
            end
        end
    end
    local container = (now - lastContainer.time) < RECENT and lastContainer.id or nil
    for slot = 1, slots do
        local link = GetLootSlotLink(slot)
        local item = not issecret(link) and link and tonumber(link:match("item:(%d+)")) or nil
        local src = { GetLootSourceInfo(slot) }
        for i = 1, #src, 2 do
            local guid = src[i]
            local kind, id = parse(guid)
            if kind == "item" then
                kind, id = container and "item" or nil, container
            elseif kind == "npc" then
                -- the window tells twice, some of it already taken the second time
                kind = onCorpse == "skinning" and now - (corpses[guid] or -RECENT) < 1 and "npc" or onCorpse
            end
            if kind and id then
                bump(kind, id, guid)
                if item then bumpItem(kind, id, guid, item) end
            end
        end
    end
end

-- What older versions counted as skinned and is no skin goes back to the
-- corpse it was on.
local function tidy()
    local skinned, killed = store("skinning"), store("npc")
    for id, e in pairs(skinned) do
        local left, moved = false, false
        for item, k in pairs(e) do
            if type(item) == "number" then
                if ns.IsSkin(item, id) then
                    left = true
                else
                    killed[id] = killed[id] or { n = e.n }
                    killed[id][item] = (killed[id][item] or 0) + k
                    e[item], moved = nil, true
                end
            end
        end
        if moved and not left then skinned[id] = nil end
    end
end

local events = ns.Guard(CreateFrame("Frame"), "Stats.lua")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, arg1, _, arg3)
    if event == "PLAYER_LOGIN" then
        names()
        tidy()
        self:RegisterEvent("LOOT_READY")
        self:RegisterEvent("LOOT_OPENED")
        self:RegisterEvent("UNIT_HEALTH")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        if C_Container and C_Container.UseContainerItem and C_Container.GetContainerItemID then
            hooksecurefunc(C_Container, "UseContainerItem", ns.Safe(function(bag, slot)
                local id = C_Container.GetContainerItemID(bag, slot)
                if id then lastContainer.id, lastContainer.time = id, GetTime() end
            end, "Stats.lua"))
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        onLoot() -- both: an auto-loot addon may empty the window early
    elseif event == "UNIT_HEALTH" then
        if arg1 == "target" or (arg1 and arg1:find("^nameplate")) then checkDead(arg1) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        checkDead("target")
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        checkDead(arg1)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        onCast(arg3)
    end
end)

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- The counts of a source, or nil while the player has none.
function S.Get(kind, id)
    return S.Enabled() and ns.Personal.Get("own", kind, id) or nil
end

-- "you: 1 of 150": `item` from this source, once the player has counts.
function S.Text(kind, id, item)
    local e = S.Get(kind, id)
    if not e then return nil end
    return L.STATS_YOU:format(e[item] or 0, e.n)
end

-- What the player got from a source that `list` (the database's loot)
-- does not have: { id, p, quality, mn, mx, seen = true }, most often first.
-- Nothing when the player left their own loot out of such a source's lists
-- (Rules.lua).
function S.Extra(kind, id, list)
    local e = S.Get(kind, id)
    if not e or not ns.Rules.Uses(ns.Sources.TypeOf(kind, id), "list", "own") then return {} end
    local known = {}
    for _, x in ipairs(list or {}) do known[x.id] = true end
    local out = {}
    for item, k in pairs(e) do
        if type(item) == "number" and not known[item] then
            local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(item)
            out[#out + 1] = { id = item, p = k / e.n, quality = q or 1, mn = 1, mx = 1, seen = true }
        end
    end
    table.sort(out, function(a, b)
        if a.p ~= b.p then return a.p > b.p end
        return a.id < b.id
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- Luck: what the player got of an item against what its chances say, over
-- all they opened that may give it. Not its world drops, nor what falls only
-- under a condition (on a quest: a corpse without it says nothing).
-- ---------------------------------------------------------------------------

local TRIES = 5 -- fewer say nothing

-- An item's chance on a source as the databases have it, the player's own
-- count left out: luck cannot be told from itself.
local function chanceOf(kind, id, item)
    local e = ns.LootEntry(kind, id, item)
    if not e or e.quest or e.cond or e.world then return nil end
    if (e.src or "base") ~= "own" then return e.p > 0 and e.p or nil end
    for _, key in ipairs(ns.Rules.Use(ns.Sources.TypeOf(kind, id), "rate")) do
        local p = key ~= "own" and ns.Sources.Rate(e, key)
        if p and p > 0 then return p end
    end
end

-- { n (tries), got (times it was there), mean (how many times on average),
-- had (0 to 1: how many players would have had it by now) }, or nil.
function S.Luck(item)
    if not (S.Enabled() and ns.Search.IsIndexed()) then return nil end
    local n, got, mean, none = 0, 0, 0, 1
    for _, src in ipairs(ns.Search.ItemSources(item)) do
        local e = S.Get(src.kind, src.id)
        local p = e and e.n > 0 and chanceOf(src.kind, src.id, item)
        if p then
            n, got, mean = n + e.n, got + (e[item] or 0), mean + e.n * p
            none = none * (1 - math.min(p, 1)) ^ e.n
        end
    end
    if n < TRIES then return nil end
    return { n = n, got = got, mean = mean, had = 1 - none }
end

-- "Your luck: nothing in 150 tries. By now, 78 players in 100 have had it."
function S.LuckText(item)
    local l = ns.db.showLuck ~= false and S.Luck(item)
    if not l then return nil end
    if l.got == 0 then
        local had = math.floor(l.had * 100 + 0.5)
        if had < 1 then return L.LUCK_EARLY:format(l.n) end
        return L.LUCK_NONE:format(l.n, math.min(had, 99))
    end
    local mean = (l.mean >= 10 and "%.0f" or "%.1f"):format(l.mean)
    return L.LUCK_GOT:format(l.got, l.n, (mean:gsub("%.", L.DECIMAL)))
end

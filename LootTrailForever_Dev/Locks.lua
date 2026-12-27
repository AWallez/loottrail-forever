local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- What a chest, a vein, an herb or a pool asks for (Data/Locks.lua): a
-- lockpicking level, a key, a mining, herbalism or fishing level; and whether
-- the character has it. The skinning level a creature asks for, too.

local LINES = { pick = 633, mining = 186, herb = 182, fish = 356, skin = 393 } -- the game's skill lines

-- ---------------------------------------------------------------------------
-- The character's skills
-- ---------------------------------------------------------------------------

local function number(v)
    return not issecret(v) and type(v) == "number" and v or nil
end

-- The rank of a skill line, its bonuses counted; 0: not learned; nil: the
-- game does not say (just after the login, or an older client).
local function readRank(which)
    local line = LINES[which]
    if which == "pick" then
        local _, class = UnitClass("player")
        if not issecret(class) and class and class ~= "ROGUE" then return 0 end
    end
    local api = C_SkillInfo
    if api and api.GetSkillLineInfoByID then
        local okN, n = pcall(api.GetNumSkillLines or function() return 1 end)
        if not okN or (number(n) or 0) == 0 then return nil end
        local ok, info = pcall(api.GetSkillLineInfoByID, line)
        if not ok or issecret(info) then return nil end
        if type(info) ~= "table" then return 0 end
        if issecret(info.rank) then return nil end
        return (number(info.rank) or 0) + (number(info.modifier) or 0)
    end
    if which ~= "pick" and GetProfessions and GetProfessionInfo then
        local found = { pcall(GetProfessions) }
        if not found[1] then return nil end
        for i = 2, 7 do
            if found[i] then
                local ok, _, _, rank, _, _, _, l, bonus = pcall(GetProfessionInfo, found[i])
                if ok and not issecret(l) and l == line then
                    return number(rank) and rank + (number(bonus) or 0) or nil
                end
            end
        end
        return 0
    end
    return nil
end

local ranks = {} -- false: the game did not say
function ns.SkillRank(which)
    local r = ranks[which]
    if r == nil then
        r = readRank(which) or false
        ranks[which] = r
    end
    return r or nil
end

local listeners = {}
-- fn() runs when the character's skills change.
function ns.OnSkills(fn) listeners[#listeners + 1] = fn end

local events = ns.Guard(CreateFrame("Frame"), "Locks.lua")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "SKILL_LINES_CHANGED")
events:SetScript("OnEvent", function()
    local old = {}
    for which in pairs(LINES) do old[which] = ranks[which] end
    wipe(ranks)
    for which in pairs(LINES) do
        if old[which] ~= nil and (ns.SkillRank(which) or false) ~= old[which] then
            for _, fn in ipairs(listeners) do pcall(fn) end
            return
        end
    end
end)

-- ---------------------------------------------------------------------------
-- The locks
-- ---------------------------------------------------------------------------

local parsed = {}

-- { pick = level, key = item, gather = level }, each when it asks for it; an
-- empty table: open to all; nil: not known.
function ns.LockOf(entry)
    local lock = parsed[entry]
    if lock == nil then
        local s = ns.data.objectLocks and ns.data.objectLocks[entry]
        lock = {}
        if s == "?" then
            lock = false
        elseif s then
            lock.pick = tonumber(s:match("p(%d+)"))
            lock.key = tonumber(s:match("k(%d+)"))
            lock.gather = tonumber(s:match("[gf](%d+)"))
            lock.top = tonumber(s:match("f%d+%-(%d+)")) -- a pool in several waters: the hardest
        elseif ns.ObjectKind(entry) ~= "chest" or not (ns.data.objectLoot and ns.data.objectLoot[entry]) then
            lock = false -- an herb or a vein whose level nobody gives; an object of the next databases
        end
        parsed[entry] = lock
    end
    return lock or nil
end

-- A chest's sort: "locked", "chest" (open to all), "quest" (quest items
-- alone in it) or "other" (a crate, a clam, a flower that is no herb...).
function ns.ChestSort(entry)
    local s = ns.data.objectSorts and ns.data.objectSorts[entry]
    if s == "q" then return "quest" end
    local lock = ns.LockOf(entry)
    if lock and (lock.pick or lock.key) then return "locked" end
    if ns.LearnedLock(entry) then return "locked" end
    return s == "t" and "chest" or "other"
end

-- The player's lockpicking level when he opened it by picking its lock, for
-- a chest whose lock nobody knows; else nil.
function ns.LearnedLock(entry)
    local rank = ns.db and ns.db.learnedLocks and ns.db.learnedLocks[entry]
    if not rank then return nil end
    local lock = ns.LockOf(entry)
    return not (lock and (lock.pick or lock.key)) and rank or nil
end

local function hasKey(item)
    local count = item and C_Item and C_Item.GetItemCount and C_Item.GetItemCount(item)
    return (number(count) or 0) > 0
end

-- Can the character open it? nil: nobody knows.
function ns.CanOpen(entry)
    local kind, lock = ns.ObjectKind(entry), ns.LockOf(entry)
    if kind ~= "chest" then
        local rank = ns.SkillRank(kind)
        if not rank then return nil end
        if rank == 0 then return false end
        if not lock then return nil end
        return rank >= (lock.gather or 0)
    end
    if not lock then return nil end
    if not (lock.pick or lock.key) then return true end
    if hasKey(lock.key) then return true end
    if not lock.pick then return false end
    local rank = ns.SkillRank("pick")
    if not rank then return nil end
    return rank >= lock.pick
end

-- The level it asks for (lockpicking, mining, herbalism), or nil.
function ns.NeedLevel(entry)
    local lock = ns.LockOf(entry)
    return lock and (lock.pick or lock.gather) or nil
end

-- Does opening it still raise the character's skill? In Classic: from its
-- level to 100 above it (then it is grey). nil: nobody knows.
local GREY = 100
function ns.StillTeaches(entry)
    local kind, need = ns.ObjectKind(entry), ns.NeedLevel(entry)
    if kind == "fish" then return nil end -- any catch may teach
    if not need then
        if kind == "chest" and not ns.LearnedLock(entry) then return false end
        return nil
    end
    return ns.Teaches(kind == "chest" and "pick" or kind, need)
end
function ns.Teaches(which, need)
    local rank = ns.SkillRank(which)
    if not rank then return nil end
    return rank >= need and rank < need + GREY
end

-- How hard a level is for the character: 1 out of reach (red), 2 orange, 3
-- yellow, 4 green, 5 grey (it teaches nothing more), as in the professions'
-- window; nil: nobody knows. Fishing: 3 while fish get away, then 4.
local ESCAPES = 95
function ns.SkillStep(which, need)
    local rank = need and ns.SkillRank(which)
    if not rank then return nil end
    if rank == 0 or rank < need then return 1 end
    if which == "fish" then return rank < need + ESCAPES and 3 or 4 end
    return rank < need + 25 and 2 or rank < need + 50 and 3 or rank < need + GREY and 4 or 5
end
function ns.ObjectStep(entry)
    local kind = ns.ObjectKind(entry)
    local lock = ns.LockOf(entry)
    if lock and lock.key and not lock.pick then return ns.CanOpen(entry) == false and 1 or nil end
    return ns.SkillStep(kind == "chest" and "pick" or kind, ns.NeedLevel(entry))
end

-- The skinning level a creature asks for, by its level (Classic's rule).
function ns.SkinNeed(level)
    if not level then return nil end
    return level <= 10 and 1 or level <= 20 and (level - 10) * 10 or level * 5
end

-- How hard a creature is, by its level and the character's: the same steps.
function ns.LevelStep(level)
    local mine = number(UnitLevel("player"))
    if not (level and mine and mine > 0) then return nil end
    local gap = level - mine
    if gap >= 5 then return 1 elseif gap >= 3 then return 2 elseif gap >= -2 then return 3 end
    local grey = mine <= 5 and 0 or mine <= 39 and mine - 5 - math.floor(mine / 10)
        or mine <= 59 and mine - 1 - math.floor(mine / 5) or mine - 9
    return level <= grey and 5 or 4
end

-- Those steps' colors, as in the professions' window.
ns.STEP_COLORS = { "ff4040", "ff8040", "ffe000", "40c040", "9d9d9d" }
function ns.StepText(step, text)
    local c = step and ns.STEP_COLORS[step]
    return c and ("|cff" .. c .. text .. "|r") or text
end

local RED = "|cffff4040"

-- "Locked: lockpicking 110", "Mining 65", in red when it is more than the
-- character has; nil when there is nothing to say. all: "Not locked" too.
-- With several entries (the same chest, locked more or less): from the
-- lowest level to the highest. steps: in the color of its difficulty.
function ns.LockText(entry, all, steps)
    local ids = type(entry) == "table" and entry or { entry }
    local lo, hi, key, open, can, field
    for _, id in ipairs(ids) do
        local lock = ns.LockOf(id)
        if lock then
            local n = lock.pick or lock.gather
            if n then
                field = lock.gather and ns.ObjectKind(id) or "pick"
                lo, hi = math.min(lo or n, n), math.max(hi or n, lock.top or n)
            end
            key = key or lock.key
            open = open or not (n or lock.key)
        end
        can = can or ns.CanOpen(id) ~= false
    end
    local text
    local level = lo and (lo == hi and tostring(lo) or L.LEVEL_RANGE:format(lo, hi))
    local name = key and (ns.ItemName(key) or L.UNKNOWN_ITEM:format(key))
    if field == "mining" then
        text = L.NEED_MINING:format(level)
    elseif field == "herb" then
        text = L.NEED_HERB:format(level)
    elseif field == "fish" then
        text = L.NEED_FISH:format(level)
    elseif level and name then
        text = L.LOCK_PICK_KEY:format(level, name)
    elseif level then
        text = L.LOCK_PICK:format(level)
    elseif name then
        text = L.LOCK_KEY:format(name)
    elseif open and all and ns.ObjectKind(ids[1]) == "chest" and ns.ChestSort(ids[1]) == "chest" then
        return L.LOCK_NONE
    end
    if not text then
        local rank = ns.LearnedLock(ids[1])
        return rank and L.LOCK_LEARNED:format(rank) or nil
    end
    if steps and can then return ns.StepText(ns.ObjectStep(ids[1]), text) end
    return can and text or (RED .. text .. "|r")
end

-- "Skinning 155": what a creature of these levels asks for.
function ns.SkinText(lo, hi)
    local a, b = ns.SkinNeed(lo), ns.SkinNeed(hi or lo)
    if not a then return nil end
    return ns.StepText(ns.SkillStep("skin", b), L.NEED_SKIN:format(a == b and tostring(a) or L.LEVEL_RANGE:format(a, b)))
end

-- What an object is and what it asks for: "Chest · Locked: lockpicking 110",
-- "Mining vein · Mining 65". long, all, steps: ns.ObjectKindText's, ns.LockText's.
function ns.ObjectFacts(entry, long, all, steps)
    local kind, lock = ns.ObjectKindText(entry, long), ns.LockText(entry, all, steps)
    return lock and (kind .. " · " .. lock) or kind
end

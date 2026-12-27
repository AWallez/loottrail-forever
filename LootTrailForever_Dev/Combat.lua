local ADDON, ns = ...
local issecret = ns.issecret

-- db.combatHide: the window and the farm window leave the screen when a
-- fight starts. At its end the window comes back on the page it showed; if
-- that page was the target's, only while that same target is selected.
-- Opened by the player during the fight, it stays as the player left it.
-- db.combatTip: the tooltips lose our lines too (Tooltip.lua).

local away  -- the window hidden by a fight: { forTarget, guid, changed }
local known -- the target's GUID when it was last readable

-- The target's GUID, and whether the game hides it (a secret value).
local function targetGUID()
    local exists = UnitExists("target")
    if issecret(exists) then return nil, true end
    if not exists then return nil, false end
    local guid = UnitGUID("target")
    if issecret(guid) then return nil, true end
    return guid, false
end

local function onStart()
    ns.inCombat = true
    local db = ns.db
    if db and db.combatTip then ns.RefreshTooltips() end
    if not db or not db.combatHide then return end
    local guid, hidden = targetGUID()
    if hidden then guid = known end
    local page = ns.Loot.Subject()
    local forTarget = ns.IsMainShowing("loot") and page and page.kind == "npc"
        and ns.NpcIdFromGUID(guid) == page.id
    if ns.SuspendMain() then
        away = { forTarget = forTarget, guid = guid, changed = false }
    end
    ns.RefreshTargetPanel()
end

local function onEnd()
    ns.inCombat = false
    local a = away
    away = nil
    if a then
        local back = true
        if a.forTarget then
            local guid, hidden = targetGUID()
            if hidden then
                back = not a.changed -- cannot be read: was it changed meanwhile?
            else
                back = guid ~= nil and guid == a.guid
            end
        end
        if back then ns.ResumeMain() end
    end
    ns.RefreshTargetPanel()
    if ns.db and ns.db.combatTip then ns.RefreshTooltips() end
end

local events = ns.Guard(CreateFrame("Frame"), "Combat.lua")
for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED" }) do
    events:RegisterEvent(ev)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        onStart()
    elseif event == "PLAYER_REGEN_ENABLED" then
        onEnd()
    elseif event == "PLAYER_TARGET_CHANGED" then
        local guid, hidden = targetGUID()
        known = not hidden and guid or nil
        if away then away.changed = true end
    else
        ns.inCombat = InCombatLockdown() and true or false -- the interface reloaded in a fight
    end
end)

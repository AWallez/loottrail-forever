SWITCH = [==[
-- Two copies of LootTrail Forever live side by side: the one CurseForge
-- updates and the development one. Only one is on at a time.
--   /ltf          the other one (reloads the interface)
--   /ltf dev      the development copy
--   /ltf curse    the CurseForge copy
--   /ltf status   which one is on

local A = C_AddOns or {}
local isLoaded = A.IsAddOnLoaded or IsAddOnLoaded
local enable = A.EnableAddOn or EnableAddOn
local disable = A.DisableAddOn or DisableAddOn
local save = A.SaveAddOns or SaveAddOns
local getMeta = A.GetAddOnMetadata or GetAddOnMetadata
local exists = A.DoesAddOnExist

-- Until the first version published as LootTrail is installed, the
-- CurseForge copy still has the former name.
local RELEASE, DEV = "LootTrailForever", "LootTrailForever_Dev"
if exists and not exists(RELEASE) then RELEASE = "LootFinderForever" end
local NAME = { [RELEASE] = "|cff33ff99CurseForge|r", [DEV] = "|cffff8000Dev|r" }

local function say(msg)
    print("|cff33ff99LootTrail Switch|r " .. msg)
end

local function version(name)
    local ok, v = pcall(getMeta, name, "Version")
    return ok and v or "?"
end

local function status()
    local release, dev = isLoaded(RELEASE), isLoaded(DEV)
    if release and dev then
        say("les deux versions sont actives : tapez /ltf dev ou /ltf curse pour n'en garder qu'une.")
    elseif release or dev then
        local name = dev and DEV or RELEASE
        say("version active : " .. NAME[name] .. " (" .. version(name) .. "). /ltf pour passer à l'autre.")
    else
        say("aucune version active : tapez /ltf dev ou /ltf curse.")
    end
end

-- One on, the other off, for every character; the change needs a reload.
local function use(name)
    if exists and not exists(name) then
        say("la version " .. NAME[name] .. " n'est pas installée.")
        return
    end
    if InCombatLockdown() then
        say("pas pendant un combat.")
        return
    end
    enable(name)
    disable(name == DEV and RELEASE or DEV)
    if save then pcall(save) end
    ReloadUI()
end

SLASH_LOOTTRAILSWITCH1 = "/ltf"
SlashCmdList.LOOTTRAILSWITCH = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)")
    if msg == "" then
        use(isLoaded(DEV) and RELEASE or DEV)
    elseif msg == "dev" then
        use(DEV)
    elseif msg == "curse" or msg == "curseforge" or msg == "release" then
        use(RELEASE)
    else
        status()
    end
end

-- Both on (ticked by hand in the AddOns list): everything would show twice.
StaticPopupDialogs["LOOTTRAIL_SWITCH"] = {
    text = "Les deux versions de LootTrail Forever sont actives.\nLaquelle garder ?",
    button1 = "Dev",
    button2 = "CurseForge",
    OnAccept = function() use(DEV) end,
    OnCancel = function(_, _, reason)
        if reason == "clicked" then use(RELEASE) end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = false,
    preferredIndex = 3,
}

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    if isLoaded(RELEASE) and isLoaded(DEV) then
        StaticPopup_Show("LOOTTRAIL_SWITCH")
    elseif isLoaded(DEV) then
        status() -- a reminder: not the version players have
    end
end)
]==]

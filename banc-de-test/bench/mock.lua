-- A stand-in for the game: enough of its API to load the addon and drive it.
unpack = unpack or table.unpack
loadstring = loadstring or load
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function strsplit(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
    return unpack(out)
end
time, date = os.time, os.date
local clock = 1000
function GetTime() clock = clock + 0.01 return clock end
SECRET = setmetatable({}, { __tostring = function() return "SECRET" end })
function issecretvalue(v) return v == SECRET end

FRAMES = {}
local PREFIX = { "Set", "Get", "Enable", "Register", "Unregister", "Clear", "Create", "Hook", "Is", "Has", "Add",
    "Lock", "Unlock", "Start", "Stop", "Raise", "Override", "Setup", "Disable", "Cancel", "Highlight", "Update" }
local M = {}
function M:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function M:Hide() if self.shown then self.shown = false if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function M:SetShown(v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:IsVisible()
    local f = self
    while f do if not f.shown then return false end f = f.parent end
    return true
end
function M:GetParent() return self.parent end
function M:SetScript(n, fn) self.scripts[n] = fn end
function M:GetScript(n) return self.scripts[n] end
function M:HookScript(n, fn)
    local old = self.scripts[n]
    self.scripts[n] = old and function(...) old(...) fn(...) end or fn
end
function M:HasScript() return true end
function M:SetText(t) self.text_ = t end
function M:GetText() return self.text_ or "" end
function M:SetWidth(w) self.w = w end
function M:SetHeight(h) self.h = h end
function M:SetSize(w, h) self.w, self.h = w, h end
function M:SetFrameStrata(v) self.strata = v end
function M:SetToplevel(v) self.toplevel = v end
function M:SetScale(v) self.scale = v end
function M:SetNormalTexture(t) self.normalTex = t end
function M:GetWidth() return self.w or 500 end
function M:GetHeight() return self.h or 400 end
function M:GetStringWidth() return #(self.text_ or "") * 6 end
function M:GetUnboundedStringWidth() return #(self.text_ or "") * 6 end
function M:GetStringHeight() return 12 end
function M:GetFrameLevel() return self.level_ or 1 end
function M:SetFrameLevel(n) self.level_ = n end
function M:GetAlpha() return 1 end
function M:GetVerticalScroll() return 0 end
function M:GetVerticalScrollRange() return 0 end
function M:GetTextColor() return 1, 1, 1 end
function M:GetTexture() return 1 end
function M:SetTexture(t) self.tex = t end
function M:GetPoint() return "CENTER", nil, "CENTER", 12, 34 end
function M:SetPoint(...) self.point = { ... } end
function M:RegisterEvent(e) self.events[e] = true end
function M:RegisterUnitEvent(e) self.events[e] = true end
function M:UnregisterEvent(e) self.events[e] = nil end
function M:SetChecked(v) self.checked = v end
function M:GetChecked() return self.checked end
function M:SetupMenu(fn) self.menu = fn end
function M:OverrideText(t) self.dd = t end
function M:SetEnabled(v) self.enabled = v end
local newFrame
function M:GetFontString() self.fs = self.fs or newFrame(self) return self.fs end
function M:CreateTexture() return newFrame(self) end
function M:CreateFontString() return newFrame(self) end
function M:CreateLine() return newFrame(self) end
local meta = { __index = function(t, k)
    local m = M[k]
    if m then return m end
    if type(k) == "string" then
        for _, p in ipairs(PREFIX) do
            if k:sub(1, #p) == p then return function() end end
        end
    end
end }
newFrame = function(parent)
    local f = setmetatable({ scripts = {}, events = {}, shown = true, parent = parent }, meta)
    return f
end
function CreateFrame(kind, name, parent, template)
    local f = newFrame(parent)
    f.kind, f.template = kind, template
    if template == "UIPanelCloseButton" then f.level_ = 510 end -- the game's own
    FRAMES[#FRAMES + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent = newFrame()
TargetFrame = newFrame(UIParent)
FocusFrame = newFrame(UIParent)
GameTooltip = newFrame(UIParent)
GameTooltip.shown = false
TIPLINES = {}
function GameTooltip:AddLine(t) TIPLINES[#TIPLINES + 1] = t end
function GameTooltip:AddDoubleLine(a, b) TIPLINES[#TIPLINES + 1] = a .. "  ||  " .. b end
function GameTooltip:SetText(t) TIPLINES[#TIPLINES + 1] = t end
function GameTooltip:GetUnit() return nil, "mouseover" end
function GameTooltip:GetItem() return nil end
function GameTooltip:GetOwner() return nil end
for _, n in ipairs({ "GameFontNormal", "GameFontHighlight", "GameFontNormalSmall", "GameFontHighlightSmall",
    "GameFontDisable", "GameFontDisableSmall", "GameFontHighlightLarge", "GameFontNormalLarge" }) do
    _G[n] = newFrame()
end
WorldMapFrame, Minimap = nil, newFrame(UIParent)
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
SAVE, CANCEL, UNKNOWN, RETRIEVING_DATA = "Save", "Cancel", "Unknown", "..."
POPUPS = {}
function StaticPopup_Show(n) POPUPS[#POPUPS + 1] = n end
function StaticPopup_Visible() return false end
ITEM_QUALITY_COLORS = {}
for q = 0, 8 do ITEM_QUALITY_COLORS[q] = { r = 1, g = 1, b = 1 } end
TIMERS = {}
C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end,
    NewTimer = function(_, fn) return { Cancel = function() end } end,
    NewTicker = function(_, fn) return { Cancel = function() end } end }
function RunTimers(times)
    for _ = 1, times or 1 do
        local t = TIMERS
        TIMERS = {}
        for _, fn in ipairs(t) do fn() end
    end
end
CLASS = {} -- item id -> class id, set by the tests
SUBCLASS = {}
C_Item = {
    GetItemInfo = function(id) return nil end,
    GetItemNameByID = function(id) return NAMES and NAMES[id] end,
    GetItemIconByID = function() return 1 end,
    GetItemQualityByID = function() return 1 end,
    GetItemInfoInstant = function(id)
        local c = CLASS[id] or 15
        return id, "class" .. c, "sub", "", 1, c, SUBCLASS[id] or 0
    end,
    GetItemClassInfo = function(c) return "class" .. c end,
}
C_AddOns = { GetAddOnMetadata = function() return "1.16.0-dev" end }
C_NamePlate = { GetNamePlateForUnit = function() end, GetNamePlates = function() return {} end }
C_QuestLog = {}
C_Map = {}
C_Texture = { GetAtlasInfo = function() end }
C_Spell = {}
C_Container = {}
TIPCALLS = {}
Enum = { TooltipDataType = { Item = 0, Unit = 2, Object = 22 } }
TooltipDataProcessor = { AddTooltipPostCall = function(k, fn) TIPCALLS[k] = fn end }
UNITS = {} -- unit -> { guid, name }
function UnitExists(u) return UNITS[u] ~= nil end
function UnitGUID(u) return UNITS[u] and UNITS[u].guid end
function UnitName(u) return UNITS[u] and UNITS[u].name or (u == "player" and "Me") end
function UnitFactionGroup() return "Alliance" end
function UnitLevel() return 30 end
function UnitIsDead() return false end
function UnitIsPlayer() return false end
function UnitIsFriend() return false end
function UnitIsTapDenied() return false end
function UnitPlayerControlled() return false end
function UnitPosition() return nil end
function UnitClass() return "Mage", "MAGE" end
function IsInInstance() return false end
function GetInstanceInfo() return "", "none", 0, "", 0, 0, false, 0 end
function IsInGroup() return false end
COMBAT, CTRL = false, false
function InCombatLockdown() return COMBAT end
function IsControlKeyDown() return CTRL end
function IsAltKeyDown() return false end
function IsShiftKeyDown() return false end
function IsModifiedClick() return false end
function IsKeyDown() return false end
function GetLocale() return "frFR" end
function GetBindingKey() return nil end
function GetBindingAction() return "X" end
function GetBindingText(k) return k end
function GetNumLootItems() return 0 end
function GetRealZoneText() return "" end
function GetZoneText() return "" end
function GetCursorPosition() return 0, 0 end
function GetQuestLogTitle() end
function debugprofilestop() return 0 end
function HandleModifiedItemClick() end
function hooksecurefunc() end
function CreateColor(...) return { ... } end
function PlaySound() end
SOUNDKIT = {}
function GetMoneyString(v) return v .. "c" end
function GetCoinTextureString(v) return v .. "c" end
function SetPortraitTexture() end

function FireEvent(event, ...)
    for _, f in ipairs(FRAMES) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- Load every file of the TOC, as the game does.
function LoadAddon(name)
    local ns = {}
    for _, f in ipairs(ORDER) do
        if f ~= SKIPFILE then assert(load(FILES[f], "@" .. f))(name, ns) end
    end
    return ns
end

collectgarbage = function() return 0 end

function UnitCanAttack() return true end

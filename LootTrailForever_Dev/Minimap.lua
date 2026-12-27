local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- Minimap button, sized and placed like LibDBIcon's (as every other minimap
-- button on this client), without the library. Named, so minimap button
-- collectors (MinimapButtonButton...) can pick it up.
local BUTTON_NAME = "LootTrailForeverMinimapButton"
local ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\MinimapIcon"
local RADIUS_PADDING = 5

local button

local function readable(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v == nil or issecret(v) then
            return false
        end
    end
    return true
end

local function place(angle)
    local w, h = Minimap:GetWidth(), Minimap:GetHeight()
    if not readable(w, h) then return end
    local r = math.rad(angle)
    local x = math.cos(r) * (w / 2 + RADIUS_PADDING)
    local y = math.sin(r) * (h / 2 + RADIUS_PADDING)
    if type(GetMinimapShape) == "function" and GetMinimapShape() == "SQUARE" then
        local hw, hh = w / 2 + RADIUS_PADDING, h / 2 + RADIUS_PADDING
        x = math.max(-hw, math.min(math.cos(r) * hw * 1.41, hw))
        y = math.max(-hh, math.min(math.sin(r) * hh * 1.41, hh))
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function followCursor(self)
    local cx, cy = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    if not readable(cx, cy, scale, mx, my) then return end
    mx, my = mx / scale, my / scale
    self.dragAngle = math.deg(math.atan2(my - cy, mx - cx)) % 360
    place(self.dragAngle)
end

local function showTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine(ns.VersionText()) -- "LootTrail Forever 1.15.0"
    GameTooltip:AddLine(L.MM_LEFT, 0.9, 0.9, 0.9)
    GameTooltip:AddLine(L.MM_RIGHT, 0.9, 0.9, 0.9)
    GameTooltip:AddLine(L.MM_FARM, 0.9, 0.9, 0.9)
    if owner == button then
        GameTooltip:AddLine(L.MM_DRAG, 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

-- Right-click: the lists the tooltips go by, then the windows and settings.
local function openMenu(owner)
    local W = ns.Wish
    if not (ns.db and owner and MenuUtil and MenuUtil.CreateContextMenu) then
        ns.OpenSettings()
        return
    end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(L.MM_LISTS)
        root:CreateRadio(L.LIST_BASE, function() return not W.AnyActive() end, W.AllOff)
        for _, l in ipairs(W.Lists()) do
            local key = l.key
            root:CreateCheckbox(l.name, function()
                local x = W.GetList(key)
                return x ~= nil and x.on == true
            end, function()
                local x = W.GetList(key)
                if x then W.SetActive(key, not x.on) end
            end)
        end
        if #W.Lists() > 1 then
            local all = W.ActiveState() == "all"
            root:CreateButton(all and L.LISTS_UNTICK or L.LISTS_TICK, function() W.SetEvery(not all) end)
        end
        root:CreateDivider()
        root:CreateButton(L.MM_MENU_LISTS, function()
            local on
            for _, l in ipairs(W.Lists()) do on = on or (l.on and l.key) end
            ns.Farm.OpenListPage(on or W.BASE)
        end)
        root:CreateButton(L.SUB_FARM_WIN, function() ns.Farm.Toggle() end)
        root:CreateButton(L.MM_MENU_SETTINGS, function() ns.OpenSettings() end)
    end)
end

local function onLauncherClick(mouseButton, owner)
    if mouseButton == "RightButton" then
        openMenu(owner)
    elseif mouseButton == "MiddleButton" or IsShiftKeyDown() then
        ns.Farm.Toggle() -- the farm window (FarmWindow.lua)
    else
        ns.ToggleMain()
    end
end

local function build()
    button = CreateFrame("Button", BUTTON_NAME, Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", 0, 0)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", 0, 0)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT", 0, 0)

    button:SetScript("OnClick", function(self, mouseButton)
        onLauncherClick(mouseButton, self)
    end)
    button:SetScript("OnEnter", function(self)
        if not self.dragging then showTooltip(self) end
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        self.dragging = true
        self.dragAngle = ns.db.minimapAngle
        GameTooltip:Hide()
        self:SetScript("OnUpdate", followCursor)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.dragging = false
        if self.dragAngle then
            ns.db.minimapAngle = self.dragAngle
        end
        place(ns.db.minimapAngle)
    end)
end

function ns.UpdateMinimapButton()
    if not ns.db then return end
    if not button then
        build()
    end
    -- A collector (MinimapButtonButton...) takes the button into its own
    -- frame and lays it out itself: only place it on the rim while it is ours.
    if button:GetParent() == Minimap then
        place(ns.db.minimapAngle or 200)
    end
    -- Show() / Hide(), never SetShown(): collectors hook these two to redo
    -- their layout, so a hidden button leaves no gap.
    if ns.db.minimap then
        button:Show()
    else
        button:Hide()
    end
end

local events = ns.Guard(CreateFrame("Frame"), "Minimap.lua")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    ns.UpdateMinimapButton()
end)

-- Addon compartment (the minimap's addon list), declared in the .toc.
function LootTrailForever_OnAddonCompartmentClick(_, mouseButton)
    if mouseButton == "RightButton" then -- once the list it was clicked in has closed
        C_Timer.After(0, function() openMenu(UIParent) end)
        return
    end
    onLauncherClick(mouseButton)
end

function LootTrailForever_OnAddonCompartmentEnter(_, menuButton)
    showTooltip(menuButton)
end

function LootTrailForever_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end

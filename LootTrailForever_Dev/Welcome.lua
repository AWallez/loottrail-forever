local ADDON, ns = ...
local L = ns.L

-- The Home tab: one row per thing the addon does (what it is for, how, and a
-- button that does it at once). It shows by itself once, the first time the
-- window opens (db.welcomed); then from its tab, or Settings > General.

local ICON, BUTTON_W, STEP_MIN, STEP_MAX = 32, 124, 41, 62
local ROOMY = 48 -- rows under this height: no line between them, each text close to its title
ns.EXAMPLE = { kind = "npc", id = 639 } -- Edwin VanCleef: a boss everyone knows, with a good loot

-- { icon, or tab (its picture: ns.TAB_ICONS), key of its texts (title, text, button), what the text needs, what the button does }
local STEPS = {
    { tab = "loot", key = "LOOT",
        text = function()
            local key = ns.BindingText()
            return key and L.WELCOME_LOOT_KEY:format(key) or L.WELCOME_LOOT_TEXT
        end,
        run = function() ns.OpenWindow({ kind = ns.EXAMPLE.kind, id = ns.EXAMPLE.id }) end },
    { icon = "INV_Sword_27", key = "SEARCH", run = function() ns.FocusSearch() end },
    { tab = "wish", key = "FOLLOW",
        text = function() return L.WELCOME_FOLLOW_TEXT:format(ns.Wish.ClickText() or L.WELCOME_FOLLOW_MENU) end,
        run = function() ns.ShowMain("wish") end },
    { tab = "places", key = "PLACES", run = function() ns.ShowMain("places") end },
    { tab = "map", key = "MAP", run = function() ns.ShowMain("map") end },
    { tab = "settings", key = "TIPS", run = function() ns.Farm.OpenListPage(ns.Wish.BASE) end },
}

local function newSteps(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 14, -4)
    f:SetPoint("BOTTOMRIGHT", -14, 4)
    local rows = {}
    for i, s in ipairs(STEPS) do
        local r = CreateFrame("Frame", nil, f)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ICON, ICON)
        r.icon:SetPoint("LEFT", 0, 0)
        r.icon:SetTexture(s.tab and ns.TAB_ICONS[s.tab] or "Interface\\Icons\\" .. s.icon)
        r.border = r:CreateTexture(nil, "OVERLAY")
        ns.SetItemBorder(r.border, r.icon, "frame")
        r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.button:SetSize(BUTTON_W, 22)
        r.button:SetPoint("RIGHT", 0, 0)
        r.button:SetText(L["WELCOME_" .. s.key .. "_GO"])
        r.button:SetScript("OnClick", s.run)
        r.title = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        r.title:SetJustifyH("LEFT")
        r.title:SetText(L["WELCOME_" .. s.key])
        r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.text:SetJustifyH("LEFT")
        r.text:SetJustifyV("TOP")
        r.text:SetTextColor(0.78, 0.78, 0.78)
        -- title and text centred together on the icon
        r.title:SetPoint("BOTTOMLEFT", r, "LEFT", ICON + 12, 7)
        r.title:SetPoint("RIGHT", r.button, "LEFT", -12, 0)
        r.text:SetPoint("RIGHT", r.button, "LEFT", -12, 0)
        r.line = r:CreateTexture(nil, "ARTWORK")
        r.line:SetColorTexture(1, 0.82, 0, 0.12)
        r.line:SetHeight(1)
        r.line:SetPoint("BOTTOMLEFT", 0, 0)
        r.line:SetPoint("BOTTOMRIGHT", 0, 0)
        rows[i] = r
    end
    f.rows = rows

    -- as tall as the window lets them be
    local function layout()
        local h = math.max(STEP_MIN, math.min(STEP_MAX, math.floor((f:GetHeight() or 0) / #rows)))
        for i, r in ipairs(rows) do
            r:SetHeight(h)
            r.line:SetShown(i < #rows and h >= ROOMY)
            r.text:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, h >= ROOMY and -3 or 0)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * h)
            r:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        end
    end
    f:SetScript("OnSizeChanged", layout)
    layout()

    -- its texts: a key may have been bound, the click that follows changed
    function f.Refresh()
        for i, s in ipairs(STEPS) do
            rows[i].text:SetText(s.text and s.text() or L["WELCOME_" .. s.key .. "_TEXT"])
        end
    end
    return f
end

function ns.BuildHomePane(pane)
    local h = ns.CreatePageHeader(pane)
    h:Layout(true)
    ns.DrawPortrait(h.portrait, nil) -- the addon's own picture
    h:SetPortraitFrame(nil, nil)
    h:SetTitle(L.WELCOME)
    h.sub:SetText(L.WELCOME_SUB)
    h:SetButton(nil)
    local inset = ns.NewInset(pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 8))
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    local steps = newSteps(inset)
    return {
        header = h,
        steps = steps,
        OnSelect = function()
            ns.db.welcomed = true
            steps.Refresh()
        end,
        -- the left column: where to go from here, as in the Loot tab's
        NavItems = function() return ns.LootPane.HomeItems() end,
        OnNav = function(key) ns.LootPane.OnNav(key) end,
    }
end

function ns.ShowWelcome() ns.ShowMain("home") end

local _, ns = ...
local L = ns.L
local issecret = ns.issecret
local M = ns.Loot

-- ===========================================================================
-- The page of a creature the game hides (dungeons, raids), in the Loot tab.
-- Nobody but the game knows which one it is: the page of every creature of
-- the instance is written ahead, line by line, and the game shows the lines of
-- the one that has the hidden name (ns.NameMatch, Dungeon.lua). The tooltip of
-- a line is found the same way: one for each item it may be, all but one clear.
-- A click cannot be: a line does not know which item it shows. The instance's
-- page is under it, for all the rest (its Back step, the left column).
-- ===========================================================================

local H = {}
ns.HiddenPage = H

local MOST = 80 -- lines of a creature
local SLICE = 6 -- creatures written per frame
local AGAIN = 0.5 -- seconds after a change (names, settings) before they are written again
local RIGHT_W = 150 -- the chances
local TIPS = 10 -- tooltips filled per frame (some 50 for a line, in the largest dungeons)
local LIGHT = 0.14 -- the light under the mouse
local RANKS = { elite = 1, rareelite = 2, worldboss = 3, rare = 4 }

local over, page, header, list -- its frame; the tab's usual page, hidden under it
local cur -- the creature on screen: { name, unit, sub, rank, place, map, n }
local count = 0
local drawn -- whose portrait the header has
local book -- the instance's creatures: { map, rows = { { name, lines } }, most }
local match, texts -- the names compared with the hidden one; the lines, once made

function H.Showing() return cur ~= nil end
function H.Get() return cur end

-- Its number, for Back and Forward: each one is a step of its own.
function H.Key() return cur and (":hidden" .. cur.n) or "" end

-- The unit's name, hidden or not, when the game can compare it.
local function nameOf(unit)
    if not ns.InsideMap() or not ns.CurrentPlace() then return false end
    local isPlayer = UnitIsPlayer(unit)
    if not issecret(isPlayer) and isPlayer then return false end
    local ok, name = pcall(UnitName, unit)
    if not ok or not (issecret(name) or type(name) == "string") then return false end
    return (ns.NameMatch(name, { { name = "?" } })), name
end

function H.Can(unit)
    return (nameOf(unit))
end

-- ---------------------------------------------------------------------------
-- The lines
-- ---------------------------------------------------------------------------

local function textsOf(i)
    local t = texts[i]
    if t then return t end
    local rows = book.rows
    local function part(key)
        return function(c)
            local line = rows[c].lines[i]
            return line and line[key]
        end
    end
    t = {
        left = ns.MatchText(match, part("left"), i == 1 and "|cff9d9d9d" .. L.LOOT_UNKNOWN .. "|r" or nil),
        right = ns.MatchText(match, part("right")),
        band = ns.MatchAlpha(match, part("band"), ns.BAND_ALPHA),
        light = ns.MatchAlpha(match, part("tip"), LIGHT),
    }
    texts[i] = t
    return t
end

-- ---------------------------------------------------------------------------
-- The tooltip of a line
-- ---------------------------------------------------------------------------

local tips = {} -- the tooltips made so far, each in a frame of its own: its transparency is the game's to know
local pointed -- the row under the mouse
local filling -- its tooltips, still being filled: { row, i, all = { { tip, line } }, at }

local function tipFrame(n)
    local t = tips[n]
    if not t then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetAllPoints(UIParent)
        holder:SetFrameStrata("TOOLTIP")
        t = CreateFrame("GameTooltip", "LootTrailForeverHiddenTip" .. n, holder, "GameTooltipTemplate")
        t.holder = holder
        tips[n] = t
    end
    return t
end

local function hideTips()
    pointed, filling = nil, nil
    for _, t in ipairs(tips) do
        t.fillHidden = nil
        if t:IsShown() then t:Hide() end
    end
end

-- The n-th: an item (or a quest) that some creatures have on their line i,
-- with what each one's page says of it; seen for the hidden one only.
local function fillTip(n, row, i, what)
    local t, m, rows = tipFrame(n), match, book.rows
    local function of(c)
        local line = rows[c].lines[i]
        return line and line.tip == what.tip and line or nil
    end
    t.fillHidden = nil
    t.holder:SetAlpha(ns.MatchAlpha(m, of, 1))
    if what.line.d.kind == "given" then
        M.TipQuest(t, row, what.line)
        return
    end
    t:SetOwner(row, "ANCHOR_RIGHT")
    local text = ns.MatchText(m, function(c)
        local line = of(c)
        return line and M.TipText(line)
    end)
    local done = false
    -- from OnItem (Tooltip.lua): again when the game fills the tooltip again
    t.fillHidden = function()
        done = true
        -- on several lines where it is long, if the game does that with a hidden text
        if not pcall(t.AddLine, t, text, 1, 1, 1, true) then t:AddLine(text, 1, 1, 1, false) end
    end
    t:SetItemByID(what.tip)
    if not done then t.fillHidden() end
    t:Show()
end

local function enter(row)
    hideTips()
    local i = row.item and row.item.i
    if not (i and match and book) then return end
    pointed = row
    local all, known = {}, {}
    for _, r in ipairs(book.rows) do
        local line = r.lines[i]
        if line and line.tip and not known[line.tip] then
            known[line.tip] = true
            all[#all + 1] = { tip = line.tip, line = line }
        end
    end
    local run = { at = 0 }
    filling = run
    local function step()
        if filling ~= run then return end
        for _ = 1, TIPS do
            run.at = run.at + 1
            if not all[run.at] then
                filling = nil
                return
            end
            fillTip(run.at, row, i, all[run.at])
        end
        C_Timer.After(0, step)
    end
    step()
end

local function setRow(row, d)
    if not row.placed then
        row.placed = true
        row:EnableMouse(true)
        row.icon:Hide()
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    end
    local t = textsOf(d.i)
    row.text:SetText(t.left)
    row.right:SetText(t.right)
    row.band:SetVertexColor(1, 1, 1, t.band) -- none past its last line
    row.hl:SetVertexColor(1, 0.82, 0.2, t.light) -- nor over a title
    if pointed == row then enter(row) end -- scrolled, or another creature, under the mouse
end

local function fill(keepOffset)
    local ok, m = ns.NameMatch(cur.name, book.rows)
    if not ok then return end
    match, texts = m, {}
    local data = {}
    for i = 1, math.max(1, book.most) do data[i] = { i = i } end
    list:SetData(data, keepOffset)
end

-- Write them, a few per frame; the ones there serve until then.
local writing
local function write()
    local run = { map = cur.map, rows = {}, most = 0 }
    writing = run
    local ids, named, at = {}, {}, 0
    for id in pairs(ns.InstanceNpcs(run.map)) do ids[#ids + 1] = id end
    table.sort(ids)
    local function step()
        if writing ~= run or not cur or cur.map ~= run.map then return end
        for _ = 1, SLICE do
            at = at + 1
            local id = ids[at]
            if not id then
                writing = nil
                local again = book and book.map == run.map
                book = run
                fill(again)
                return
            end
            local name = ns.CreatureName(id)
            local lines = name and M.LinesOf(id, MOST)
            if lines then
                local row = named[name]
                if row then -- two creatures of one name
                    for _, line in ipairs(lines) do row.lines[#row.lines + 1] = line end
                else
                    row = { name = name, lines = lines }
                    named[name] = row
                    run.rows[#run.rows + 1] = row
                end
                run.most = math.max(run.most, #row.lines)
            end
        end
        C_Timer.After(0, step)
    end
    step()
end

-- ---------------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------------

local function draw(unit)
    header:SetBand(M.BandFor(cur.place), true)
    header:Layout(true)
    if unit and SetPortraitTexture and pcall(SetPortraitTexture, header.portrait, unit) then
        header.portrait:SetTexCoord(0, 1, 0, 1)
        drawn = cur
    elseif drawn ~= cur then
        ns.DrawPortrait(header.portrait, { texture = ns.PLACE_ICON })
        drawn = cur
    end
    header:SetPortraitFrame(cur.rank)
    header:SetTitle(cur.name)
    header.sub:SetText(cur.sub)
    local place = cur.place
    header:SetButton(L.PLACE_GO, function() M.Navigate({ kind = place.kind, id = place.id }) end,
        L.PLACE_GO_TIP:format(ns.SubjectName(place) or "?"))
    header:PaintBand()
    page:Hide()
    over:Show()
    if book and book.map == cur.map then fill() else list:SetData({}) end
    write()
end

local mouse = CreateFrame("Frame")
local moved = {} -- [unit] = true: another one since the page opened

-- unit: the mouse's or the target. False when the game does not allow it.
function H.Show(unit)
    local ok, name = nameOf(unit)
    if not ok or not over then return false end
    local place = ns.CurrentPlace()
    local info = {}
    local level = UnitLevel(unit)
    local rank = UnitClassification and UnitClassification(unit)
    rank = not issecret(rank) and RANKS[rank or ""] or 0
    if not issecret(level) and type(level) == "number" and level > 0 then
        info[1] = L.LEVEL:format(level) .. (L.RANK[rank] and " " .. L.RANK[rank] or "")
    end
    info[#info + 1] = ns.SubjectName(place)
    count = count + 1
    cur = { name = name, unit = unit, rank = rank, place = place, map = ns.InsideMap(), n = count,
        sub = table.concat(info, " · ") }
    wipe(moved)
    mouse:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
    draw(unit)
    return true
end

-- One shown before (Back, Forward).
function H.Put(c)
    if not over then return end
    cur = c
    moved.mouseover, moved.target = true, true
    draw()
end

function H.Close()
    if not cur then return end
    cur, writing = nil, nil
    hideTips()
    mouse:UnregisterEvent("UPDATE_MOUSEOVER_UNIT")
    over:Hide()
    page:Show()
end

function H.Moved(unit) moved[unit] = true end
mouse:SetScript("OnEvent", function() H.Moved("mouseover") end)

-- Is this unit still the one on screen? Its name cannot say, but the game
-- tells when the mouse or the target goes to another.
function H.StillThere(unit)
    return cur ~= nil and not moved[unit]
end

-- parent: the Loot tab; under: its usual page.
function H.Build(parent, under)
    cur, drawn, writing = nil, nil, nil
    page = under
    over = CreateFrame("Frame", nil, parent)
    over:SetAllPoints(parent)
    over:Hide()
    over:SetScript("OnHide", hideTips)
    header = ns.CreatePageHeader(over)
    local below = ns.PAGE_HEADER_H + 8
    local note = over:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", over, "TOPLEFT", 6, -(below + 6))
    note:SetPoint("RIGHT", over, "RIGHT", -6, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(false)
    note:SetText(L.HIDDEN_PAGE_NOTE)
    local inset = ns.NewInset(over)
    inset:SetPoint("TOPLEFT", over, "TOPLEFT", 0, -(below + 26))
    inset:SetPoint("BOTTOMRIGHT", over, "BOTTOMRIGHT", 0, 0)
    list = ns.CreateScrollList(inset, { name = "LootTrailForeverHiddenScrollBar", rowHeight = 18, rightWidth = RIGHT_W,
        striped = "each", setRow = setRow, onEnter = enter, onLeave = hideTips })
    list.frame:SetPoint("TOPLEFT", 8, -6)
    list.frame:SetPoint("BOTTOMRIGHT", -24, 6)
    H.list, H.header, H.frame, H.tips = list, header, over, tips -- the tests
end

-- Names that arrived, a setting: written again.
local waiting = false
M.OnChange(function()
    if not cur or waiting then return end
    waiting = true
    C_Timer.After(AGAIN, function()
        waiting = false
        if cur then write() end
    end)
end)

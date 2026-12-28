local _, ns = ...
local L = ns.L
local issecret = ns.issecret
local M = ns.Loot

-- ===========================================================================
-- The page of a creature the game hides (dungeons, raids), in the Loot tab.
-- Nobody but the game knows which one it is: the page of every creature of
-- the instance is written ahead, line by line, and the game shows the lines of
-- the one that has the hidden name (ns.NameMatch, Dungeon.lua). It can only be
-- read: a line cannot tell which item it shows. The instance's page is under
-- it, for all the rest (its Back step, the left column).
-- ===========================================================================

local H = {}
ns.HiddenPage = H

local MOST = 80 -- lines of a creature
local SLICE = 6 -- creatures written per frame
local AGAIN = 0.5 -- seconds after a change (names, settings) before they are written again
local RIGHT_W = 150 -- the chances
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
    }
    texts[i] = t
    return t
end

local function setRow(row, d)
    if not row.placed then
        row.placed = true
        row:EnableMouse(false) -- nothing to click: no light under the mouse
        row.icon:Hide()
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    end
    local t = textsOf(d.i)
    row.text:SetText(t.left)
    row.right:SetText(t.right)
    row.band:SetVertexColor(1, 1, 1, t.band) -- none past its last line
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
        striped = function() return true end, setRow = setRow })
    list.frame:SetPoint("TOPLEFT", 8, -6)
    list.frame:SetPoint("BOTTOMRIGHT", -24, 6)
    H.list, H.header, H.frame = list, header, over -- the tests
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

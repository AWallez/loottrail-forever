-- Sixteenth batch: the end of the search index. No forced memory cleanup (it
-- can take longer than the game lets one call run), and what waited for the
-- index runs one by one: one that fails holds nothing back.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local cleaned, measured = 0, 0
local gc = collectgarbage
collectgarbage = function(what)
    if (what or "collect") == "collect" then cleaned = cleaned + 1 end
    return 0
end
UpdateAddOnMemoryUsage = function() measured = measured + 1 end
GetAddOnMemoryUsage = function() return 0 end
local said = {}
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
local S = ns.Search
local realPrint = ns.Print
ns.Print = function(msg) said[#said + 1] = tostring(msg) end

-- the frames with an OnUpdate, one at a time
local mine
local function step()
    for _, f in ipairs(FRAMES) do
        if f.scripts and f.scripts.OnUpdate and f:IsShown() then f.scripts.OnUpdate(f, 0.02) end
    end
end
local function run(max, cond)
    for i = 1, max do
        if cond() then return i end
        step()
    end
end

-- 1. a failing callback, among others ----------------------------------------------------
local order = {}
S.WhenIndexed(function() order[#order + 1] = "a" end)
S.WhenIndexed(function() order[#order + 1] = "fails" error("made up") end)
S.WhenIndexed(function() order[#order + 1] = "b" end)
S.Build(function() order[#order + 1] = S.IsReady() and "ready" or "too early" end)
ok(run(60000, S.IsIndexed), "the index is built")
for _ = 1, 10 do step() end
ok(table.concat(order, " ") == "a fails b ready", "all of them ran, in order: " .. table.concat(order, " "))
ok(S.IsReady(), "the search is ready all the same")
ok(cleaned == 0, "no forced memory cleanup: " .. cleaned)
ok(measured == 0, "nor every addon's memory measured: " .. measured)
local count = 0
for _, m in ipairs(said) do if m:find("Search.lua", 1, true) then count = count + 1 end end
ok(count == 1, "the error is told once: " .. count)
local n = #order
for _ = 1, 20 do step() end
ok(#order == n, "and nothing runs again")

-- 2. each in its own frame ----------------------------------------------------------------
S.Reset()
ok(not S.IsIndexed() and not S.IsReady(), "built again")
local ran = 0
for _ = 1, 3 do S.WhenIndexed(function() ran = ran + 1 end) end
run(60000, S.IsIndexed)
local most, last = 0, ran
for _ = 1, 8 do
    step()
    most, last = math.max(most, ran - last), ran
end
ok(ran == 3 and most <= 1, "one per frame: " .. ran .. ", " .. most .. " at most")

-- 3. the databases change while some still wait -------------------------------------------
S.Reset()
ran = 0
for _ = 1, 3 do S.WhenIndexed(function() ran = ran + (S.IsIndexed() and 1 or 100) end) end
run(60000, S.IsIndexed)
S.Reset()
run(60000, S.IsIndexed)
for _ = 1, 8 do step() end
ok(ran == 3, "they wait for the new index, none lost: " .. ran)

-- 4. a search while the item names load does not build the index again ---------------------
S.Reset()
local learning, clock = true, 5000
function GetTime() return clock end
ns.IsLearningItemNames = function() return learning end
run(60000, S.IsIndexed)
for _ = 1, 4 do step() end
ok(S.IsIndexed() and not S.IsReady(), "the names are still loading")
local built = 0
local create = coroutine.create
coroutine.create = function(fn) built = built + 1 return create(fn) end
local got
S.Build(function() got = true end)
for _ = 1, 4 do step() end
ok(built == 0 and not got, "it waits with the others: " .. built)
learning = false
for _ = 1, 4 do step() end
ok(got and S.IsReady(), "and comes with the names")
coroutine.create = create

-- 5. the chat's message --------------------------------------------------------------------
S.Reset()
wipe(said)
S.Command("sanglier")
run(60000, S.IsReady)
for _ = 1, 4 do step() end
local line
for _, m in ipairs(said) do if m:find("index de recherche", 1, true) then line = m end end
ok(line and not line:find("Mo", 1, true) and line:find("objets", 1, true), "no memory figure: " .. tostring(line))

collectgarbage = gc
ns.Print = realPrint
print(("tests16: %d passed, %d failed"):format(pass, fail))

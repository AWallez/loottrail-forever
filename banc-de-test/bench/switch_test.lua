local pass, fail = 0, 0
local function ok(c, w) if c then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. w) end end
local R, D = "LootTrailForever", "LootTrailForever_Dev"
local on = { [R] = true, [D] = false }   -- what the next load uses
local loaded = { [R] = true, [D] = false }
local reloads, missing = 0, {}
C_AddOns.IsAddOnLoaded = function(n) return loaded[n] end
C_AddOns.EnableAddOn = function(n) on[n] = true end
C_AddOns.DisableAddOn = function(n) on[n] = false end
C_AddOns.SaveAddOns = function() end
C_AddOns.DoesAddOnExist = function(n) return not missing[n] end
function ReloadUI() reloads = reloads + 1 for k, v in pairs(on) do loaded[k] = v end end
assert(load(SWITCH, "@Switch.lua"))("LootTrailForever_Switch", {})
local cmd = SlashCmdList.LOOTTRAILSWITCH
FireEvent("PLAYER_LOGIN")
ok(#POPUPS == 0, "one version on: no question")
cmd("") ok(loaded[D] and not loaded[R] and reloads == 1, "/ltf goes to Dev")
cmd("") ok(loaded[R] and not loaded[D] and reloads == 2, "/ltf comes back to CurseForge")
cmd("dev") ok(loaded[D] and not loaded[R], "/ltf dev")
cmd("curse") ok(loaded[R] and not loaded[D], "/ltf curse")
local n = reloads
cmd("status") ok(reloads == n, "/ltf status reloads nothing")
COMBAT = true cmd("") ok(reloads == n and loaded[R], "not in combat") COMBAT = false
missing[D] = true cmd("dev") ok(reloads == n and loaded[R], "missing version: nothing changes") missing[D] = nil
on[D], loaded[D] = true, true
FireEvent("PLAYER_LOGIN")
ok(POPUPS[1] == "LOOTTRAIL_SWITCH", "both on: it asks")
StaticPopupDialogs.LOOTTRAIL_SWITCH.OnCancel(nil, nil, "override")
ok(loaded[D] and loaded[R], "dialog replaced by another: nothing changes")
StaticPopupDialogs.LOOTTRAIL_SWITCH.OnAccept()
ok(loaded[D] and not loaded[R], "answer Dev")
-- before the first LootTrail published: the CurseForge copy has the former name
missing[R] = true
on["LootFinderForever"], loaded["LootFinderForever"] = false, false
assert(load(SWITCH, "@Switch.lua"))("LootTrailForever_Switch", {})
SlashCmdList.LOOTTRAILSWITCH("curse")
ok(loaded["LootFinderForever"] and not loaded[D] and not on[D], "the CurseForge copy under its former name")
SlashCmdList.LOOTTRAILSWITCH("")
ok(loaded[D] and not loaded["LootFinderForever"], "and back to Dev")
print(("SWITCH PASS %d   FAIL %d"):format(pass, fail))

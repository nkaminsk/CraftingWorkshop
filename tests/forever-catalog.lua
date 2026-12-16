-- Shared client rows are not proof that a spell can be learned on Forever.
local retired={2671,7636,8366,8368,8778,9942,11452,16960,16965,16967,17572,17579,22430,
    30021,424641,470349,1266939}
CraftingWorkshopDB={selected=30021,plan={[30021]=2,[17574]=3},known={[30021]=true}}
local W=dofile("tests/client.lua")
for _,id in ipairs(retired) do
    assert(not W.byID[id] and not W.recipeCategoryIDs[id] and not W.skillBands[id],
        "unavailable spell in catalog: "..id)
end
assert(not W.db.plan[30021] and W.db.unavailablePlan[30021]==2 and W.db.plan[17574]==3)
assert(W.db.selected==17574)
assert(not W.byProduct[23684] and not W.byReagent[23567])
for _,name in pairs(W.names) do
    assert(not name:find("NYI") and not name:find("DEPRECATED") and not name:find(" OLD$"),name)
end
local cloak=W.byID[7153]
assert(cloak.scroll==5974 and cloak.skill==160 and W.names[5974]=="Pattern: Guardian Cloak")
assert(W.byID[1294289].scroll==274491,"Centaur Hoofwarmers has an observed vendor pattern")
assert(W.source(W.byID[17632]):find("Dala Fairmaw"))
assert(W.source(W.byID[1251744]):find("Badlands Reagent Run II"))
assert(W.source(W.byID[24266]):find("Zul'Gurub"))
local boots=W.byID[19435]
assert(W.source(boots):find("Sacred Cloth"))
W.db.sources[boots.id]="Profession trainer"
assert(W.source(boots):find("Sacred Cloth") and W.source(boots):find("Meilosh"),
    "a cached trainer hint must not hide the quest and recovery instructions")
assert(not W.byProduct[266144],"quest-only water must not enter the auction planner")
local function banner(ns,ours,theirs,item)
    assert(ns.byID[ours] and not ns.byID[theirs],"wrong faction recipe")
    ns.db.job="Tailoring"
    local rows=ns.list("faction banner","name",true)
    assert(#rows==1 and rows[1].recipe.id==ours and rows[1].recipe.item==item)
    assert(ns.byProduct[item][1]==ns.byID[ours])
end
banner(W,1263425,1229504,279973)
CraftingWorkshopDB=nil
function UnitFactionGroup() return "Horde" end
banner(dofile("tests/client.lua"),1229504,1263425,279972)
-- Character information may still be loading when addon files run.
CraftingWorkshopDB={plan={[1229504]=2}}
local loaded=false
function UnitFactionGroup() if loaded then return "Alliance" end end
local delayed=dofile("tests/client.lua")
loaded=true
send("PLAYER_ENTERING_WORLD")
banner(delayed,1263425,1229504,279973)
assert(not delayed.db.plan[1229504] and delayed.db.unavailablePlan[1229504]==2)
print("Verified Forever exclusions, plan migration, learning items and both banner factions.")

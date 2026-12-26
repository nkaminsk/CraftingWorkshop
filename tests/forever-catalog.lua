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
local nightfall=W.byID[23653]
W.db.sources[nightfall.id]="Vendor"
assert(W.source(nightfall):find("unconfirmed") and W.matchesSearch(nightfall,"lokhtos"),
    "keep historical vendor names searchable without promising stock")
for _,id in ipairs({23653,24365,27586,22727}) do
    local r=W.byID[id]
    local row=W.findSources(r,r.scroll)[1]
    assert(W.boundScroll(r.scroll) and not row.points and not row.detail:find("Auction House"),r.name)
end
for _,id in ipairs({27589,27587,22759}) do
    assert(not W.boundScroll(W.byID[id].scroll),"a Classic hint does not imply a bound recipe")
end
W.db.shops[nightfall.scroll]={name="Recorded seller",zone="Blackrock Depths"}
assert(W.source(nightfall):find("Recorded seller"),"keep observed vendor evidence")
local boots=W.byID[19435]
assert(W.source(boots):find("Sacred Cloth"))
W.db.sources[boots.id]="Profession trainer"
assert(W.source(boots):find("Sacred Cloth") and W.source(boots):find("Meilosh"),
    "a cached trainer hint must not hide the quest and recovery instructions")
assert(not W.byProduct[266144],"quest-only water must not enter the auction planner")
local function potionTrainer(ns,trainer,quest,map)
    local major=ns.byID[1231583]
    ns.db.sources[major.id]="Check the Auction House"
    assert(ns.source(major):find(trainer) and ns.source(major):find(quest),"show the trainer unlock")
    for _,r in ipairs({major,ns.byID[4508]}) do
        assert(ns.boundScroll(r.scroll),"quest and trainer recipes cannot be bought at auction")
        local rows=ns.findSources(r,r.scroll)
        assert(#rows==1 and rows[1].detail:find(trainer) and rows[1].map==map and ns.canWaypoint(rows[1]),
            "only point to the character's faction trainer")
    end
end
potionTrainer(W,"Odd Child","My First Real Potion",1436)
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
local horde=dofile("tests/client.lua")
banner(horde,1229504,1263425,279972)
potionTrainer(horde,"Apothecary Renferrel","Wild Eyes",1421)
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

-- Position in the catalog is independent of the character's skill level.
local lines,ranks,caps={171,182},{0,100},{300,150}
function GetProfessions() return 1,2 end
function GetProfessionInfo(i) return "Localized",0,ranks[i],caps[i],0,0,lines[i],15 end
local W=dofile("tests/client.lua")
local orange,yellow,green,gray,red="|cffff8000","|cffffff00","|cff40d940","|cffaaaaaa","|cffff6666"
local function check(id,hue,text,percent)
    local color,label,chance=W.recipeSkill(W.byID[id])
    assert(color==hue and label==text and chance==percent,
        ("spell %d got %s %s %s"):format(id,tostring(color),tostring(label),tostring(chance)))
end
local function update(rank,maxRank)
    ranks[1],caps[1]=rank,maxRank or 300
    send("SKILL_LINES_CHANGED")
    advance(.6)
end

assert(not W.showSkillUps(),"ignore uninitialized skill level and gathering skill")
check(7837)
assert(W.db.byCategory,"new characters start with groups")
W.db.byCategory=false
W.init()
assert(W.db.byCategory==false,"remember an explicit flat list preference")
for _,r in ipairs(W.recipes) do
    local band=assert(W.skillBands[r.id],r.name)
    assert(band.yellow>=0 and band.gray>=band.yellow)
end

-- Fire Oil is learned at 130, yellow at 150 and gray at 170.
update(129)
check(24266) -- no known skill requirement on this unlearned recipe
assert(W.showSkillUps())
check(7837,red,"130")
check(3304)
update(130)
check(7837,orange,"~100%",100)
update(150)
check(7837,yellow,"~100%",100)
update(155)
check(7837,yellow,"~75%",75)
update(160)
check(7837,green,"~50%",50)
update(169)
check(7837,green,"~5%",5)
update(170)
check(7837,gray,"0%",0)
update(150,150)
check(7837,yellow,"Train")
check(17574,red,"290")
-- Major Discolored Healing Potion is trained at 270 even though the
-- teaching item lists 250. It still turns yellow at 290 and gray at 330.
update(269)
check(1231583,red,"270")
update(270)
check(1231583,orange,"~100%",100)
update(290)
check(1231583,yellow,"~100%",100)
update(299)
check(17574,orange,"~100%",100)
update(300)
assert(not W.showSkillUps())
check(17574)

-- My professions and All professions keep the column while either skill
-- can advance. Do not show a rank just because the recipe was once learned.
lines[2],ranks[2],caps[2]=186,165,225
W.refreshJobs()
assert(W.db.job==W.myJobs and W.showSkillUps())
check(3569,gray,"0%",0)
check(17574)
W.db.job="Alchemy"
assert(not W.showSkillUps())
W.db.job=W.jobs[1]
assert(W.showSkillUps())
lines[2]=182
W.refreshJobs()
assert(not W.showSkillUps())
check(3569)

-- Native recipe info wins when available, is ignored on incomplete scans,
-- and expires automatically when rank or training cap changes.
update(155)
local api=C_TradeSkillUI
local live={learned=true,relativeDifficulty=2,canSkillUp=true,maxTrivialLevel=160}
function api.GetAllRecipeIDs() return {7837} end
function api.GetRecipeInfo() return live end
W.scanProfession()
check(7837,green,"~50%",50)
live={learned=true,recipeID=123,canSkillUp=false}
assert(W.scanProfession()=="loading")
check(7837,green,"~50%",50)
live={learned=true,canSkillUp=false,relativeDifficulty=0}
W.scanProfession()
check(7837,yellow,"~75%",75)
live={learned=true,canSkillUp=false,relativeDifficulty=3,maxTrivialLevel=155}
W.scanProfession()
check(7837,gray,"0%",0)
update(156)
check(7837,yellow,"~70%",70)
live={learned=false,canSkillUp=false,relativeDifficulty=3}
W.scanProfession()
check(7837,yellow,"~70%",70)
live={learned=true,canSkillUp=true,relativeDifficulty=0}
W.scanProfession()
check(7837,orange,"~100%",100)
update(150,150)
live={learned=true,canSkillUp=false,relativeDifficulty=3}
W.scanProfession()
check(7837,yellow,"Train")
function api.GetProfessionInfoBySkillLineID(line)
    if line==171 then return {skillLevel=151,maxSkillLevel=225} end
end
W.refreshJobs()
check(7837,yellow,"~95%",95)
function api.GetProfessionInfoBySkillLineID() error("no profession data") end
W.refreshJobs()
check(7837,yellow,"Train")
api.GetProfessionInfoBySkillLineID=nil
lines[1]=165
update(291)
check(44953,gray,"0%",0)
check(1294289,gray,"0%",0)
check(7837)
print("Passed skill-up colors, live ranks, training caps, profession changes and all "..#W.recipes.." recipe bands.")

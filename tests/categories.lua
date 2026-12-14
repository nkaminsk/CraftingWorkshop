-- Verify the bundled Forever tree and the in-session profession overlay.
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local checks=0
local function eq(a,b,reason)
    assert(a==b,reason.." (got "..tostring(a)..", expected "..tostring(b)..")")
    checks=checks+1
end

-- One known assignment from each profession, including two potion groups.
for id,name in pairs({
    [17574]="Potions", [2331]="Recovery Potions", [1245250]="Elixirs",
    [2660]="Weapon Stones", [2538]="Everyday Meals", [7421]="Runed Enchanting Rods",
    [3918]="Parts", [3275]="Bandages", [2152]="Armor Kits", [2657]="Smelted Bars",
    [2393]="Shirts",
}) do
    eq(W.recipeCategory(W.byID[id]).name,name,"client category for "..id)
end

W.db.job=W.jobs[1]
local all=W.list("","name",true)
local rows=W.categoryRows(all,{})
local counts,jobs,seen={},{},{}
local job,group,previous
local headers=0
for _,row in ipairs(rows) do
    if row.category then
        assert(not counts[row.key] and row.count>0 and not row.collapsed)
        counts[row.key]=row.count
        if row.depth==0 then
            job=row.name
            jobs[job]=true
            assert(row.count==#W.byJob[job])
        else
            group=row
            headers=headers+1
            previous=nil
            assert(group.depth==1 and group.job==job)
        end
    else
        local r=row.recipe
        assert(r.job==job and not seen[r.id] and row.depth==2)
        assert(group.name==W.recipeCategory(r).name)
        assert(not previous or previous<=r.name)
        previous=r.name
        seen[r.id]=true
        counts[job]=counts[job]-1
        counts[group.key]=counts[group.key]-1
    end
end
for key,count in pairs(counts) do assert(count==0,key.." has a wrong count") end
for _,entry in ipairs(all) do
    assert(seen[entry.recipe.id] and jobs[entry.recipe.job] and entry.depth==nil)
    assert(W.categories[W.recipeCategoryIDs[entry.recipe.id]])
end
eq(headers,128,"all nonempty categories in the Forever snapshot")
for id=2592,2598 do assert(not W.categories[id],"seasonal category in the Forever tree") end
for _,id in ipairs({426607,439960,430397,435910,439120,470370,1225758,1225759,1225760,1225762,
    1225763,439134,439156,448624,463866,463869,471400,431362,435956,1228088,435819,439118,
    435827,461727,1227723,1227724}) do
    assert(not W.byID[id] and not W.recipeCategoryIDs[id] and not W.skillBands[id],"unexpected seasonal recipe "..id)
end
eq(#rows,#all+headers+9,"one header for each profession and category")
local collapsed={Alchemy=true,["Alchemy:2449"]=true,["Alchemy:2450"]=true,Engineering=true}
for _,row in ipairs(W.categoryRows(all,collapsed)) do
    if row.job=="Alchemy" then assert(row.collapsed and row.depth==0) end
    if row.recipe then assert(row.recipe.job~="Alchemy") end
end
local visible
for _,row in ipairs(W.categoryRows(all,collapsed,17574)) do
    if row.recipe and row.recipe.id==17574 then visible=true end
end
assert(visible and not collapsed.Alchemy and not collapsed["Alchemy:2449"])
assert(collapsed.Engineering and collapsed["Alchemy:2450"])
eq(#W.categoryRows(all,collapsed,true),#rows,"expand all matching groups")
eq(next(collapsed),nil,"all matching keys have reopened")
eq(#W.categoryRows({},{}),0,"no empty groups")

W.db.job="Alchemy"
local filtered=W.categoryRows(W.list("","profit",false),{})
eq(filtered[1].name,"Camping","client category order")
local labels={}
for _,row in ipairs(filtered) do
    if row.category then
        assert(row.depth==0)
        labels[#labels+1]=row.name
    else assert(row.depth==1) end
end
eq(table.concat(labels,", "),"Camping, Reagents, Recovery Potions, Potions, Elixirs, Flasks, Weapon Oils, Draughts, Lesser Transmutations, Greater Transmutations, Miscellaneous","Alchemy category order")
local byName=W.categoryRows(W.list("greater fire protection potion","name",true),{})
eq(#byName,2,"a single search match and its header")
eq(byName[1].count,1,"filtered counts omit hidden recipes")
eq(byName[2].recipe.id,17574,"search returns the expected potion")

-- Each complete scan reads each distinct category once. Client data can
-- add a category, change its localized label or move a recipe after a hotfix.
local reads=0
function api.GetRecipeInfo(id)
    return {learned=true,categoryID=id==7837 and 2448 or 9999,recipeID=id}
end
function api.GetCategoryInfo(id)
    reads=reads+1
    if id==2448 then error("unavailable") end
    return {categoryID=id,name="New category",uiOrder=0,parentCategoryID=2424}
end
W.scanProfession()
eq(reads,2,"one lookup per distinct category")
eq(W.recipeCategory(W.byID[7837]).name,"Reagents","category error uses bundled data")
eq(W.recipeCategory(W.byID[17574]).name,"New category","new client category")
eq(W.recipeCategory(W.byID[17575]).name,"New category","shared category")
local hotfix=W.categoryRows(W.list("","name",true),{})
eq(hotfix[1].name,"New category","live display order")
eq(hotfix[1].count,2,"live membership")
eq(reads,2,"drawing the list does not query the client")
api.GetAllRecipeIDs=function() return {426607,17574} end
api.GetRecipeInfo=function(id)
    assert(id~=426607,"a retired recipe must not be imported from the client")
    return {recipeID=id,learned=true,categoryID=2592}
end
W.scanProfession()
eq(reads,2,"do not import the seasonal tree returned by the live API")
eq(W.recipeCategory(W.byID[17574]).name,"New category","ignore seasonal live categories")
api.GetAllRecipeIDs=function() return {17574,17575,7837} end
api.GetBaseProfessionInfo=function() return {professionName="Tailoring"} end
api.GetCategoryInfo=function(id) return {categoryID=id,name="Wrong profession"} end
eq(W.scanProfession(),"loading","racing profession switch")
eq(W.recipeCategory(W.byID[17574]).name,"New category","mixed scan ignored")
W.db.plan={[17574]=2,[426607]=3}
W.db.selected=426607
W.init()
eq(W.db.selected,17574,"use a supported selection after upgrade")
eq(W.db.plan[17574],2,"keep active Forever goals")
eq(W.db.plan[426607],nil,"retired recipes no longer keep the queue open")
eq(W.db.unavailablePlan[426607],3,"preserve old quantities outside the active plan")
W.db.reserved[13457]=2
W.changePlan(17574,-2)
assert(not next(W.db.plan) and not next(W.db.reserved),"no phantom queue or stuck reservations")
print("Passed "..checks.." category checks and verified "..#all.." recipes under "..headers.." profession categories.")

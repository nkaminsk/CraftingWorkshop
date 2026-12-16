-- Exercise the guide against the bundled locations and the real plan.
local W=dofile("tests/client.lua")
local checks=0
local function eq(actual,expected,why)
    assert(actual==expected,why.." (got "..tostring(actual)..", expected "..tostring(expected)..")")
    checks=checks+1
end
local opened,mapped
local ranged=0
for map in pairs(W.zoneNames) do
    local range=W.zoneLevelRange(map)
    if map==1450 or (map>=1453 and map<=1458) then
        assert(not range,"no recommended level for a sanctuary or city")
    else
        local low,high=range:match("^(%d+)%-(%d+)$")
        assert(tonumber(low)>0 and tonumber(low)<=tonumber(high) and tonumber(high)<=60)
        ranged=ranged+1
    end
end
eq(ranged,43,"outdoor level ranges available without the map API")
function C_Map.GetMapLevels(map)
    if map==1447 then return 46,54,3,4 end
    if map==1452 then return 0,0,1,10 end
    if map==2482 then return 60,60 end
    if map==2548 then error("map not loaded") end
end
eq(W.zoneLabel("Mount Hyjal",2482),"Mount Hyjal (60)","single-level map")
eq(W.zoneLabel("Riverglades",2548),"Riverglades (36-44)","unavailable map data")
eq(W.zoneLabel("Local seller",nil),"Local seller","seller without a map")
C_Map.GetMapInfo=function(map)
    if map==1447 then return {name="Azshara Coast"} end
end
C_Map.OpenWorldMap=function(map) mapped=map end
local guide=W.createFieldGuide(UIParent,function(recipe) opened=recipe end)
local function materialCount()
    local count=0
    for _,entry in ipairs(guide.items.data) do if entry.item then count=count+1 end end
    return count
end
W.db.studied.Alchemy=true
W.refreshJobs()
guide:draw()
eq(materialCount(),82,"saved Alchemy provides the initial list without the profession API")
guide.browse:click()
eq(materialCount(),519,"the full reference remains accessible")
local skills={[1]=171,[2]=182,[6]=356}
function GetProfessions() return 1,2,nil,nil,nil,6 end
function GetProfessionInfo(i) return "Localized",0,1,75,0,0,skills[i] end
W.refreshJobs()
guide:draw()
eq(materialCount(),104,"alchemy inputs and both gathering skills, without duplicates")
eq(guide.buttons.Mining:IsShown(),false,"no mining filter for herbalist")
guide.buttons.Fishing:click()
eq(#guide.items.data,26,"all catalog fish")
guide.search:SetText("FiReFiN  Coast")
eq(#guide.items.data,1,"combine fish and zone names")
eq(guide.selected,6359,"selected Firefin Snapper")
eq(#guide.zones.data,1,"only matching zones")
local zone=guide.zones.rows[1]
eq(zone.zone:GetText(),"Azshara Coast","client zone preferred")
eq(zone.level:GetText(),"46-54","player range in a separate column")
eq(zone.entry.title,"Azshara Coast","keep level text out of waypoint identity")
eq(zone.coords:GetText():find("51.6, 46.4",1,true),1,"coordinates as percentages")
eq(zone.scripts.OnEnter,nil,"clickable areas have no hover popup")
zone:click()
eq(lastPin.map,1447,"pin matching map")
eq(mapped,1447,"open the requested zone even when pin placement succeeds")
eq(lastPin.y,.464,"first point")
mapped=nil
zone:click()
eq(mapped,1447,"reopen the map on the next click")
eq(lastPin.y,.57,"cycle through points")
local oil=guide.recipes.rows[1]
eq(oil.entry.recipe.id,7837,"direct Fire Oil link")
eq(oil.scripts.OnEnter,nil,"recipe tooltip restricted to icon")
oil.iconButton:click()
eq(opened,W.byID[7837],"jump to oil recipe by icon")
local viaOil=false
for _,use in ipairs(guide.recipes.data) do
    eq(use.recipe.job,"Alchemy","filter unstudied professions")
    if use.recipe.id==7845 and use.ingredient==6371 then viaOil=true end
end
eq(viaOil,true,"connect oil to the finished elixir")
guide.search:SetText("Blackmouth Oil")
eq(guide.selected,6358,"find the raw fish by the oil name")
W.db.plan={[17554]=2}
guide.search:SetText("")
eq(guide.selected,13422,"prioritize fish behind planned Stonescale Oil")
eq(guide.items.data[1].target,nil,"no false fish requirement for an unlearned oil")
eq(guide.recipes.data[1].recipe.id,17554,"planned elixir linked through its oil")
W.db.plan={}

guide:selectMethod("Fishing","yellowtail")
eq(guide.selected,4603,"standalone fish without alchemy uses")
eq(#guide.recipes.data,0,"cooking hidden until studied")
eq(zone.coords:GetText(),"Open zone map","no invented fishing coordinates")
local previous=lastPin
zone:click()
eq(mapped,1413,"zone-only record opens the map")
eq(lastPin,previous,"zone-only record leaves existing waypoints alone")
skills[1]=185
W.refreshJobs()
guide:draw()
eq(guide.recipes.data[1].recipe.job,"Cooking","profession changes refresh recipe links")
guide:selectMethod("All","Herbalism 290")
eq(guide.selected,13467,"search by method and skill")
eq(zone.zone:GetText(),"Winterspring","zone name fallback")
eq(zone.level:GetText(),"53-60","fallback when the game only gives pet levels")
guide:selectMethod("Herbalism","Peacebloom Stormwind")
eq(guide.selected,2447,"city search still matches the material")
eq(zone.level:GetText(),"","recycled row omits levels for cities")
guide.search:SetText("%[")
eq(#guide.items.data,0,"literal search with pattern characters")
eq(guide.selected,nil,"empty results clear selection")
eq(#guide.zones.data,0,"empty search clears pins")
eq(#guide.recipes.data,0,"empty search clears recipes")

skills[1]=171
W.refreshJobs()
W.db.plan={[17574]=7}
bags[13463]=2
W.saveCheck(13463,{4000,99})
guide:selectMethod("Herbalism")
eq(guide.selected,13463,"plan need ranked first")
local row=guide.items.rows[1]
eq(row.bags:GetText(),"2","carried reagents")
eq(row.price:GetText(),W.money(4000),"saved unit price")
eq(row.entry.target.missing,5,"remaining plan need")
eq(row.scripts.OnEnter,nil,"material tooltip restricted to icon")
guide.recipes.rows[1]:click()
eq(opened,W.byID[17574],"planned recipe linked first")
bags[13463]=9
guide:draw()
eq(row.entry.target.missing,0,"filled goals remain visible")
eq(row.price:GetText(),W.money(4000),"filled goals retain prices")
guide.items.rows[2]:click()
eq(guide.selected,guide.items.rows[2].entry.item,"choose another material")
skills[2]=186
W.refreshJobs()
guide:draw()
guide.buttons.Mining:click()
eq(#guide.items.data,37,"ore available after learning mining")
eq(guide.buttons.Herbalism:IsShown(),false,"dropped herbs disappear")
guide.search:SetText("Copper")
W.db.studied.Mining=true
skills[2]=182
GetProfessions=function() return 1,2 end
W.refreshJobs()
guide:draw()
eq(materialCount(),82,"alchemy inputs include gathered herbs and drops")
eq(guide.search:GetText(),"","clear old mining query after skill change")
eq(guide.buttons.Mining:IsShown(),false,"stale studied mining ignored")
eq(guide.buttons.Fishing:IsShown(),false,"no fishing button by default")
eq(guide.buttons.All:IsShown(),true,"return from herbs to all alchemy materials")
eq(guide.selected,8925,"missing vials come before herbs already in bags")
guide.buttons.Herbalism:click()
eq(#guide.items.data,36,"individual gathering skill still shows herbs only")
for _,item in ipairs(guide.items.data) do eq(item.method,"Herbalism","learned materials only") end
guide.browse:click()
eq(materialCount(),519,"browse the complete reference on demand")
guide.buttons.Fishing:click()
eq(#guide.items.data,26,"reference still includes fish")
guide.browse:click()
eq(materialCount(),82,"return to the character's materials")
guide:selectMethod("Fishing","blackmouth")
eq(guide.selected,6358,"explicit lookup works before learning Fishing")
eq(guide.browse:GetText(),"My skills","return from reference")
guide:selectMethod("All")
eq(materialCount(),82,"gather resets to learned skills")
C_TradeSkillUI.GetProfessionInfoBySkillLineID=function(line)
    if line==186 then error("data unavailable") end
    if line==356 then return {skillLevel=1} end
end
W.refreshJobs()
guide:draw()
eq(materialCount(),104,"recover learned fishing missing from slots")
guide.buttons.Fishing:click()
eq(#guide.items.data,26,"recovered fishing is selectable")
C_TradeSkillUI.GetProfessionInfoBySkillLineID=function() return {skillLevel=0} end
GetProfessions=function() return 1 end
W.refreshJobs()
guide:draw()
eq(materialCount(),82,"a crafter without gathering sees profession inputs")
eq(guide.browse:IsShown(),true,"crafters can still browse other jobs")
W.db.plan={}
GetProfessions=function() return nil,nil,nil,nil,nil,6 end
W.refreshJobs()
guide:draw()
eq(materialCount(),26,"secondary fishing alone restricts results to fish")
guide:selectMethod("Fishing","Blackmouth")
eq(#guide.recipes.data,0,"no crafting links from stale scans or the picker fallback")
eq(W.visibleJob("Fishing"),false,"gathering never becomes a crafting profession")
eq(W.visibleJob("Herbalism"),false,"herbalism never becomes a crafting profession")
GetProfessions=function() return 1,2,nil,nil,nil,6 end
W.db.plan={}
W.db.known={[7837]=true}
W.refreshJobs()
guide:draw()
eq(guide.selected,6359,"reagents in learned recipes rank first")
eq(guide.recipes.data[1].recipe.id,7837,"learned recipe comes first")
-- Exercise the actual UI refresh path, including a skill-up that keeps the same skills.
guide:Hide()
local command=SlashCmdList.CRAFTINGWORKSHOP
command("gather")
find("Fishing","Button"):click()
find("","EditBox"):SetText("firefin")
send("SKILL_LINES_CHANGED")
advance(1)
eq(find("firefin","EditBox"):GetText(),"firefin","skill-ups keep search and selection")
GetProfessions=function() return 1,2 end
send("SKILL_LINES_CHANGED")
advance(1)
eq(pcall(find,"Fishing","Button"),false,"dropped fishing is hidden without reopening")
eq(find("Herbalism","Button"):IsVisible(),true,"herbs available on skill change")
command("fishing Blackmouth")
eq(find("Oily Blackmouth","label"):IsVisible(),true,"slash command opens reference")
command("gather")
eq(pcall(find,"Fishing","Button"),false,"gather returns to learned list")
-- Filling the larger Silverleaf goal moves Peacebloom up one place.
W.db.plan={[1245250]=2,[1245246]=1}
command("herbs")
local peacebloom=materialButton(2447)
local list=peacebloom:GetParent()
peacebloom:click()
list:scroll(1)
eq(list.rows[1].selection:IsVisible(),true,"selected herb at the top of the viewport")
bags[765]=2
send("BAG_UPDATE_DELAYED")
advance(.3)
eq(list.offset,0,"follow the previously visible herb after a pickup")
eq(list.rows[1].selection:IsVisible(),true,"keep the selection visible after sorting")
list:scroll(3)
bags[765]=0
send("BAG_UPDATE_DELAYED")
advance(.3)
eq(list.offset,3,"respect a deliberate scroll away from the selection")
-- A leatherworker with Skinning sees creature sources alongside reported areas.
skills[1],skills[2]=165,393
W.db.known={[7151]=true,[3818]=true}
W.db.plan={[7151]=2}
bags[4234]=6
W.db.makeIntermediates=true
send("SKILL_LINES_CHANGED")
advance(1)
eq(W.defaultJob,"Leatherworking","skinning is separate from the crafting picker")
eq(W.gatheringSkills.Skinning,true,"skinning skill detected")
eq(pcall(find,"Herbalism","Button"),false,"no herb filter for skinner")
guide:Show()
guide:draw()
guide.buttons.Skinning:click()
eq(#guide.items.data,37,"skinning list only")
eq(guide.selected,4234,"heavy leather needed first")
eq(guide.items.data[1].target.missing,10,"two pairs of shoulders less stock")
eq(guide.recipes.data[1].recipe.id,7151,"queued shoulders appear first")
eq(guide.sourceLabel:GetText(),"Creatures to skin","label changes for roaming sources")
guide.search:SetText("raptor Stranglethorn")
eq(#guide.items.data,2,"find heavy leather and heavy hide by creature and zone")
eq(guide.zones.data[1].coords:find("Stranglethorn Raptor",1,true),1,"skinning creature displayed")
guide.zones.rows[1]:click()
eq(mapped,1434,"skinning opens the correct zone map")
guide.search:SetText("Cured Heavy Hide")
eq(guide.selected,4235,"find a raw hide by its cured product")
eq(guide.recipes.data[1].recipe.id,7151,"connect hide to planned shoulders")
eq(guide.recipes.data[1].ingredient,4236,"display cured hide quantity with the finished recipe")
guide:Hide()
command("skinning wildplains huntress")
eq(find("Wildplains Huntress  ·  Lv. 38–39","label"):IsVisible(),true,"direct creature lookup")
print("Passed "..checks.." gathering guide assertions.")

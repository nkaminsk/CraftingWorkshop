-- Offline checks against the installed catalog, guide and map-click handlers.
local W=dofile("tests/client.lua")
local opened
C_Map.GetMapInfo=function(id) return {name=W.zoneNames[id]} end
C_Map.OpenWorldMap=function(id) opened=id end

local function hasParent(item,parent)
    for _,spot in ipairs(W.spots[item]) do
        if spot.parent==parent then return true end
    end
    return false
end
local function checkParents(item,ids)
    local allowed={}
    for _,id in ipairs(ids) do
        allowed[id]=true
        assert(hasParent(item,id),"missing "..W.itemName(id).." for "..W.itemName(item))
    end
    for _,spot in ipairs(W.spots[item]) do
        assert(allowed[spot.parent],"wrong source for "..W.itemName(item))
    end
end
checkParents(249399,{2449,785,2450,3820,2453,3355,3369,3356})
checkParents(249424,{3357,3818,3821,3358,3819,4625,8831,8836})
checkParents(249274,{8838,8839,8845,8846,13464,13463,13465,13466,13467,13468})
checkParents(249391,{2770,2771,2775,2772})
checkParents(249425,{2776,3858})
checkParents(249426,{7911,11370,10620,248815})
checkParents(2452,{2450,785})
checkParents(8153,{8831})
for _,spot in ipairs(W.spots[12363]) do
    assert(spot.bonus=="Rich Thorium Vein" and spot.method=="Mining 275","Arcane Crystal needs rich veins")
end
for _,spot in ipairs(W.spots[248822]) do
    assert(spot.map==2482 and spot.bonus:find("Lotus Claw",1,true),"Death Lotus needs the Hyjal enchant hint")
end
for _,id in ipairs({249427,249428,249429}) do
    for _,spot in ipairs(W.spots[id]) do
        assert(spot.method=="Skinning" and spot.creature and spot.bonus and spot.levels)
        if spot.creature:find("Wailing Caverns",1,true) then
            assert(#spot.points==0,"no outdoor pin for a dungeon")
        end
    end
end
for id,spots in pairs(W.spots) do
    for _,spot in ipairs(spots) do
        if spot.parent then
            local matches=false
            for _,source in ipairs(W.spots[spot.parent]) do
                if source.map==spot.map and source.method==spot.method and source.points==spot.points then
                    matches=true
                    break
                end
            end
            assert(matches and spot.bonus,"mismatched node for "..W.itemName(id))
        end
    end
end

local guide=W.createFieldGuide(UIParent,function() end)
guide:selectMethod("Herbalism","Frilled Lichen Earthroot",true)
assert(guide.selected==249399 and #guide.zones.data>0)
local row=guide.zones.rows[1]
assert(row.coords:GetText():find("Earthroot",1,true),"show which herb to pick")
row:click()
assert(opened==row.entry.map and lastPin.map==opened)
assert(lastPin.x==row.entry.points[1] and lastPin.y==row.entry.points[2],"pin the parent herb")
guide.search:SetText("Earthroot")
assert(guide.selected==2449,"the herb itself wins an exact search")
guide:selectMethod("Mining","Pitchblende Heavy Thorium",true)
assert(guide.selected==249426 and guide.zones.data[1].map==2482)
guide:selectMethod("Skinning","Pristine Scale",true)
assert(guide.selected==249429 and guide.zones.rows[1].coords:GetText():find("Saltwater Snapjaw",1,true))
assert(guide.sourceLabel:GetText()=="Chance from" and guide.zones.rows[1].waypoint:IsVisible())
assert(guide.zoneHint:GetText():find("reported areas",1,true))
for _,id in ipairs({15414,15415,15422}) do
    for _,spot in ipairs(W.spots[id]) do
        assert(spot.method=="Skinning" and spot.bonus and #spot.points==0,"guide-only observations")
    end
end
local pins,areas=0,0
for _,spots in pairs(W.spots) do
    for _,spot in ipairs(spots) do
        if spot.method=="Skinning" then
            assert(W.zoneNames[spot.map] and spot.creature and spot.levels)
            if #spot.points>0 then
                local x,y=unpack(spot.points)
                assert(#spot.points==2 and x>0 and x<1 and y>0 and y<1)
                pins=pins+1
            end
            areas=areas+1
        end
    end
end
assert(areas==127 and pins==115,"check the coverage of reported skinning areas")

local scrolls={}
for _,recipe in ipairs(W.recipes) do
    if recipe.scroll then scrolls[recipe.scroll]=true end
end
local materials,scrollCount,observations,pins=0,0,0,0
for id,drops in pairs(W.drops) do
    assert(W.names[id] and #drops>0)
    if scrolls[id] then scrollCount=scrollCount+1 end
    for _,drop in ipairs(drops) do
        assert(#drop[1]>0 and drop[2]>0 and drop[3]>=drop[2])
        assert(W.zoneNames[drop[4]],"missing zone for "..drop[1])
        if drop[5] then assert(#drop[5]>0 and not drop[6],"instance cannot point to an outdoor kill") end
        if drop[6] then
            assert(#drop[6]==2)
            for _,value in ipairs(drop[6]) do assert(value>0 and value<1) end
            pins=pins+1
        end
        if scrolls[id] then
            assert(drop[3]>=5,"insufficient scroll sample")
            observations=observations+1
        else materials=materials+1 end
    end
end
assert(materials>=896 and scrollCount>=261 and observations>=424)
local function source(id,name)
    for _,row in ipairs(W.findSources(nil,id)) do
        if row.kind=="Mob" and row.title==name then return row end
    end
    error("no reported source for "..name)
end
local boar=source(723,"Goretusk")
assert(boar.detail=="Westfall (10-20)" and boar.rate:find("31 of 83",1,true))
W.pin(boar)
assert(opened==1436 and lastPin.map==1436)
local previous=lastPin
local ghost=source(1206,"Son of Arugal")
assert(ghost.detail:find("Shadowfang Keep",1,true))
assert(not ghost.detail:find("10-20",1,true),"the entrance zone does not set the dungeon level")
W.pin(ghost)
assert(opened==1421 and lastPin==previous,"open dungeon region without an invented pin")
assert(not source(929,"Son of Arugal").detail:find("Shadowfang Keep",1,true),"distinguish same-name NPCs")
local recipe=source(13491,"Legashi Rogue")
assert(recipe.map==1447 and recipe.rate:find("1 of 48",1,true),"show observed scroll samples")
print(("Verified Scarce sources and %d material drops, %d recipe scrolls, %d scroll observations and %d area pins."):format(
    materials,scrollCount,observations,pins))

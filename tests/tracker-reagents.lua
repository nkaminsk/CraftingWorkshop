-- Manual watches cover every recipe input, including those with no known location.
local W=dofile("tests/client.lua")
local heart,bolt,water=10286,2996,13180
local invalid=99999999
local function rowFor(id)
    for _,row in ipairs(W.trackerFrame.rows) do
        if row:IsVisible() and row.entry.item==id then return row end
    end
end

W.toggleGatheringItem(invalid)
W.toggleGatheringItem(tostring(heart))
assert(not next(W.db.tracker.gathering))
W.toggleGatheringItem(heart)
assert(W.db.tracker.gathering[heart] and rowFor(heart).entry.manual,"track drop-only reagent")
C_Map.GetMapInfo=function(map) return {name=W.zoneNames[map]} end
local function hover(id)
    local tip={}
    GameTooltip.AddLine=function(_,line) tip[#tip+1]=line end
    local icon=rowFor(id).iconButton
    icon.scripts.OnEnter(icon)
    icon.scripts.OnLeave(icon)
    assert(#tip<=5,"keep the icon hover compact")
    return table.concat(tip," ")
end
local tip=hover(heart)
assert(tip:find("Tar Lord") and tip:find("Un'Goro Crater") and tip:find("47.0, 19.0",1,true))
assert(tip:find("Irontree Stomper") and tip:find("Felwood"),"offer another zone before repeating a location")
rowFor(heart):click()
assert(materialButton(heart).selection:IsVisible())
find("Tar Lord","label").parent.waypoint:click()
assert(lastPin.map==1449 and lastPin.x==.47 and lastPin.y==.19)
W.frame:Hide()

W.changePlan(24367,1)
assert(rowFor(heart).entry.goal==2 and not rowFor(heart).entry.manual)
bags[heart]=1
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(rowFor(heart).entry.missing==1)
W.changePlan(24367,-1)
assert(rowFor(heart).entry.manual and rowFor(heart).entry.have==1)
W.toggleGatheringItem(bolt)
assert(hover(bolt):find("Tailoring"),"show the intermediate's crafting profession")
W.toggleGatheringItem(water)
assert(rowFor(water).name:GetText()=="Stratholme Holy Water","direct enchant reagent")
rowFor(water):click()
assert(materialButton(water).selection:IsVisible())
W.frame:Hide()

-- Invalid entries from saved data must never become inventory queries.
local watches=W.db.tracker.gathering
watches[tostring(heart)],watches[invalid],watches[13463]=true,true,false
W.db.vendorOffers[invalid]={[1]={price=10}}
local count=C_Item.GetItemCount
function C_Item.GetItemCount(id,...)
    assert(type(id)=="number" and id~=invalid,"queried invalid saved reagent")
    return count(id,...)
end
W.init()
W.refresh()
assert(#W.trackerFrame.items==3 and rowFor(heart) and rowFor(bolt) and rowFor(water))
for id in pairs(W.byReagent) do watches[id]=true end
local seen={}
for _,entry in ipairs(W.materialRows({},{},true)) do
    assert(entry.manual and not seen[entry.item] and W.byReagent[entry.item])
    seen[entry.item]=true
end
for id in pairs(W.byReagent) do assert(seen[id],W.itemName(id)) end
print("Verified tracker support for drops, crafting inputs, direct enchants and items without locations.")

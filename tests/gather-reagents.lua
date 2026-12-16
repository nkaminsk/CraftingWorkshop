-- Gathering consumes the same faction-specific index as the real plan.
local W=dofile("tests/client.lua")
local jumped,opened
C_Map.GetMapInfo=function() end
C_Map.OpenWorldMap=function(map) opened=map end
W.gatheringSkills={Herbalism=true}
W.guideJobs={Alchemy=true}
local g=W.createFieldGuide(UIParent,function(recipe) jumped=recipe end)
local function press(button)
    button:GetScript("OnMouseDown")(button,"LeftButton")
    button:click()
end
local function choose(menu,value)
    assert(menu.options[value],value)()
    menu:GenerateMenu()
end
local function material(id)
    for _,entry in ipairs(g.items.data) do if entry.item==id then return entry end end
end
local function header(name)
    for _,row in ipairs(g.items.rows) do
        if row.entry and row.entry.category and row.entry.key==name then return row end
    end
    error("no visible header "..name)
end

g:draw()
local heart=10286
assert(g.fold:IsVisible() and material(heart) and not material(2996))
assert(g.items.rows[1].entry.key=="Herbalism")
press(g.fold)
assert(g.selected==nil and g.fold:GetText()=="Expand all" and not g.track:IsVisible())
local group=header("Creature drops")
assert(group.entry.collapsed and not group.iconButton:IsVisible() and not group.price:IsVisible())
press(group)
assert(material(heart) and not material(2447))
local old=header("Creature drops")
press(old)
assert(not g.selected and not material(heart))
-- Search ignores folded groups but preserves them on clearing the search.
g.search:SetText("Heart of the Wild")
assert(g.selected==heart and #g.zones.data==6 and #g.recipes.data==2 and not g.fold:IsVisible())
local row=g.zones.rows[1]
assert(row.zone.text=="Un'Goro Crater" and row.level.text=="48-55")
assert(row.coords.text:find("Tar Lord",1,true) and row.coords.text:find("47.0, 19.0",1,true))
assert(row.waypoint:IsVisible() and not row.view:IsVisible())
press(row.waypoint)
assert(lastPin.map==1449 and lastPin.x==.47 and lastPin.y==.19 and not opened)
press(row)
assert(opened==1449)
g.search:SetText("Irontree Stomper Felwood Heart")
assert(g.selected==heart and #g.zones.data==1 and row.zone.text=="Felwood")
press(row)
assert(opened==1448 and lastPin.x==.49 and lastPin.y==.29)
press(g.track)
assert(W.db.tracker.gathering[heart])
W.db.plan[24367]=2
bags[heart]=1
g:draw()
assert(material(heart).target.missing==3 and g.recipes.data[1].quantity==2)
press(g.recipes.rows[1])
assert(jumped==W.byID[24367])
W.db.plan={}
g.search:SetText("")
assert(not g.selected and g.fold:GetText()=="Expand all")
press(g.fold)
assert(material(heart) and material(2447))
choose(g.category,"Creature drops")
assert(not g.fold:IsVisible() and material(heart))
for _,entry in ipairs(g.items.data) do
    assert(entry.method=="Creature drops")
    for _,area in ipairs(entry.areas) do assert(area.group=="Creature drops") end
end
choose(g.category,"All materials")
g.search:SetText("Lich's Index Finger")
assert(g.selected==273125 and row.zone.text=="Scholomance" and row.coords.text:find("Ras Frostwhisper"))
assert(row.level.text=="" and not row.waypoint:IsVisible())
local previous=lastPin
press(row)
assert(opened==1422 and lastPin==previous)
g.search:SetText("Stonescale Oil")
assert(g.selected==13423 and row.entry.recipe.id==17551 and row.view:IsVisible())
press(row.view)
assert(jumped==W.byID[17551])
g.search:SetText("Crystal Vial")
assert(g.selected==8925 and row.entry.seller and not row.view:IsVisible())
g.search:SetText("Massive Mojo")
assert(g.selected==19943 and row.entry.kind=="Market" and not row.waypoint:IsVisible() and g.track:IsVisible())
press(row)
assert(opened==1422 and lastPin==previous)

-- Two crafters with no gathering skills see the union, even for direct enchants.
W.gatheringSkills={}
W.guideJobs={Tailoring=true,Enchanting=true}
W.db.tracker.gathering={}
g:selectMethod("All")
assert(material(2996) and material(heart) and material(13180) and not material(273125))
choose(g.category,"Enchanting")
assert(material(13180) and not material(heart))
g.search:SetText("Stratholme Holy Water")
assert(row.zone.text=="Stratholme" and row.level.text=="")
local direct=g.recipes.rows[1]
assert(direct.status.text=="Direct enchant" and not direct.iconButton:IsVisible() and direct.ask.text=="")
jumped=nil
press(direct)
assert(not jumped)
g.search:SetText("Dream Dust")
assert(g.selected==11176 and row.coords.text:find("uncommon armor"))
g.search:SetText("Lich's Index Finger")
assert(not g.selected)
g.browse:click()
assert(g.allUses and g.selected==273125 and g.search.text=="Lich's Index Finger")
g.search:SetText("")
local seen,total={},0
for _,entry in ipairs(g.items.data) do
    if not entry.category then
        assert(W.byReagent[entry.item] and not seen[entry.item] and #entry.areas>0)
        seen[entry.item]=true
        total=total+1
    end
end
assert(total==519 and not seen[13495],"include all inputs without standalone recipe scrolls")
for id in pairs(W.byReagent) do assert(seen[id],W.itemName(id)) end
for id in pairs(W.sourceHints) do assert(seen[id]) end
-- Reopening the bottom header should expose child rows immediately.
local list=g.items
local last=#list.rows
for i,entry in ipairs(list.data) do
    if i>last and entry.category then
        list.offset=i-last
        list:draw()
        local header=list.rows[last]
        local key=header.entry.key
        press(header)
        assert(header.entry.collapsed and header.entry.key==key)
        press(header)
        assert(list.rows[last].entry.item and list.rows[last-3].entry.key==key)
        break
    end
end
local indexed=g.materials
g.search:SetText("Heart of the Wild")
assert(#g.recipes.data==6,"reference includes other professions")
g.search:SetText("")
choose(g.sort,"Name A-Z")
assert(#g.items.data==519 and not g.fold:IsShown() and indexed==g.materials)
for i=2,#g.items.data do assert(g.items.data[i-1].name<=g.items.data[i].name) end
g:Hide()
SlashCmdList.CRAFTINGWORKSHOP("gather Heart of the Wild")
assert(W.frame.selectedTab==3 and materialButton(heart).selection:IsVisible())
print("Verified complete reagent coverage, source groups, drop maps, intermediate jumps and direct enchants.")

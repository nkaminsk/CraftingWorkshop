-- A gathering-only character can watch live counts without queueing a craft.
local W=dofile("tests/client.lua")
local herb,fish=13463,6359
local bank={}
C_Item.GetItemCount=function(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
local function click(text) find(text,"Button"):click() end
local function update()
    send("BAG_UPDATE_DELAYED")
    send("PLAYERBANKSLOTS_CHANGED")
    advance(.26)
end
local function guide() W.openGuide("Herbalism","Dreamfoil") end
local function entryFor(id)
    local match
    for _,entry in ipairs(W.trackerFrame.items) do
        if entry.item==id then
            assert(not match,"duplicate tracker row")
            match=entry
        end
    end
    return match
end
guide()
local add=find("Add to tracker","Button")
add.scripts.OnMouseDown(add,"LeftButton")
W.openGuide("Fishing","Firefin Snapper")
add:click()
assert(not next(W.db.tracker.gathering),"selection changed between press and click")
add:click()
assert(W.db.tracker.enabled and W.db.tracker.gathering[fish])
guide()
click("Add to tracker")
assert(W.db.tracker.gathering[herb])
assert(not next(W.db.plan) and W.db.restock==nil)
W.frame:Hide()
local tracker=W.trackerFrame
assert(tracker:IsVisible() and #tracker.items==2)
local row=tracker.rows[1]
assert(row.entry.item==herb and row.entry.manual and row.need:GetText()=="—")
assert(row.progress:GetText()=="0" and entryFor(fish).manual)
bags[herb],bank[herb]=5,2
update()
assert(row.progress:GetText()=="7")
row.iconButton.scripts.OnEnter(row.iconButton)
row:click()
local material=materialButton(herb)
assert(material.selection:IsVisible() and material.caption:GetText()=="Gathering")
assert(material.goal:GetText()=="—" and material.count:GetText()=="—")
assert(material.bags:GetText()=="5" and material.bank:GetText()=="2")
material.iconButton.scripts.OnEnter(material.iconButton)
assert(find("Tracked from Gathering.\n5 in bags  ·  2 in bank","label"))
click("Bags + bank")
assert(material.entry.have==5)
click("Shopping list")
assert(#material.parent.data==0)
click("Tracker items")
click("Bags only")
materialButton(herb).toggle:click()
W.frame:Hide()
assert(not entryFor(herb) and entryFor(fish))
guide()
click("Show on tracker")
W.frame:Hide()
assert(entryFor(herb).have==7)

-- Automatically merge into a plan, update the shortfall, then resume watching.
W.db.known[17574]=true
W.changePlan(17574,9)
assert(#tracker.items==4 and not entryFor(herb).manual and entryFor(herb).missing==2)
assert(entryFor(fish).manual and tracker.items[4].item==fish)
guide()
assert(find("Unpin from tracker","Button"))
bags[herb]=6
update()
assert(materialButton(herb).entry.target.missing==1)
W.setTab(2,"shopping")
assert(#materialButton(herb).parent.data==3 and not pcall(materialButton,fish))
bags[herb]=7
update()
assert(materialButton(herb).entry.missing==0)
W.frame:Hide()
assert(entryFor(herb).withdraw==2)
bags[herb],bank[herb]=10,0
update()
assert(entryFor(herb).withdraw==0 and entryFor(herb).extra==1)
W.setTracked(fish,false)
W.changePlan(17574,-9)
assert(not entryFor(fish) and entryFor(herb).manual and entryFor(herb).have==10)
assert(not next(W.db.plan))
W.toggleTracker()
assert(not tracker:IsVisible())
guide()
click("Show on tracker")
assert(W.db.tracker.enabled)
click("Remove from tracker")
W.frame:Hide()
assert(not tracker:IsVisible() and not W.db.tracker.gathering[herb])
W.openGuide("Fishing","Firefin Snapper")
click("Show on tracker")
W.openGuide("Fishing","nonexistent fish")
assert(not pcall(find,"Add to tracker","Button") and not pcall(find,"Remove from tracker","Button"))
W.frame:Hide()
local saved=CraftingWorkshopDB
CraftingWorkshopDB={}
W.init()
W.refresh()
assert(not next(W.db.tracker.gathering) and not tracker:IsVisible())
CraftingWorkshopDB=saved
W.init()
W.refresh()
assert(tracker:IsVisible() and #tracker.items==1 and entryFor(fish).manual)

-- A conversion and a gathering watch are different tasks. The first
-- pickup replaces the watch with plan stock, reducing the work to make.
local leather=2318
W.db.known={[2881]=true,[9983]=true}
W.db.makeIntermediates=true
W.changePlan(9983,2)
W.openGuide("Skinning","Light Leather")
click("Add to tracker")
W.frame:Hide()
local function leatherRows(expectedCrafts,expectedCount)
    local item,part
    for _,entry in ipairs(tracker.items) do
        if entry.item==leather then
            if entry.craft then part=entry else assert(not item) item=entry end
        end
    end
    assert(item and item.have==expectedCount)
    assert((item.manual==true)==(expectedCount==0))
    assert((part and part.count or 0)==expectedCrafts)
end
leatherRows(2,0)
for _,id in ipairs({2450,2770,13463,2449}) do W.toggleGatheringItem(id) end
W.openTrackerItems(leather)
local list=materialButton(leather).parent
local last=list.rows[#list.rows]
assert(list.offset>0 and last.entry.manual and last.selection:IsVisible())
bags[leather]=1
update()
assert(materialButton(leather).selection:IsVisible(),"follow a visible selection as it moves to plan stock")
list:scroll(100)
local offset=list.offset
update()
assert(offset>0 and list.offset==offset,"respect a deliberate scroll away")
W.frame:Hide()
leatherRows(1,1)
bags[leather]=2
update()
leatherRows(0,2)
print("Passed manual Gathering watches, bag and bank events, plan overlap, hide/show and per-character saves.")

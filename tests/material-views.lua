-- Shopping list and Tracker items must show the same rows and selection.
do
    local fresh=dofile("tests/client.lua")
    fresh.db.plan={[3928]=2}
    fresh.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
    fresh.db.makeIntermediates=true
    fresh.db.tracker.enabled=true
    fresh.invalidate()
    fresh.refreshTracker()
    assert(not fresh.frame)
    local row
    for _,candidate in ipairs(fresh.trackerFrame.rows) do
        if candidate.entry and candidate.entry.craft then row=candidate break end
    end
    local id=row.entry.craft.id
    row:click()
    assert(find("View recipe","Button").parent.selected.recipe.id==id,"first use after login must select this part")
    CraftingWorkshopDB,CraftingWorkshopScanDB=nil,nil
end
local W=dofile("tests/ui-sample.lua").W
local function click(label) find(label,"Button"):click() end
local function visible(label) return pcall(find,label,"Button") end
local function checkRow(row,tracker)
    assert(row.toggle:IsVisible()==tracker,"visibility controls belong to Tracker items only")
    local entry=row.entry
    assert(row.progress:IsVisible()~=tracker and row.source:IsVisible()~=tracker)
    assert(row.caption:IsVisible()==tracker)
    assert(row.bags:IsVisible()==(tracker and not entry.craft))
    assert(row.bank:IsVisible()==row.bags:IsVisible() and row.goal:IsVisible()==row.bags:IsVisible())
    assert(row.batch:IsVisible()==(tracker and entry.craft~=nil))
    if tracker and not entry.craft then
        assert(row.bags:GetText()==tostring(entry.bags) and row.bank:GetText()==tostring(entry.bank))
        assert(row.goal:GetText()==W.goalColor(entry)..entry.goal.."|r")
    elseif not tracker then
        assert(row.progress:GetText()==(entry.craft and "Crafts" or W.goalColor(entry)..entry.have.." / "..entry.goal.."|r"))
    end
    assert(row.count:GetText()==tostring(not tracker and entry.craft and entry.count or entry.missing))
    return table.concat({entry.item,entry.craft and entry.craft.id or 0,row.price:GetText()},"|")
end
W.db.known[3928],W.db.known[3926],W.db.known[3922],W.db.known[2657]=true,true,true,true
W.db.plan[3928]=2
W.db.makeIntermediates=true
bags[2840]=2
W.invalidate()
SlashCmdList.CRAFTINGWORKSHOP("plan")
local list=materialButton(13463):GetParent()
assert(#list.data>#list.rows and not visible("Hide"))
list:scroll(100)
local last=list.rows[#list.rows]
assert(last.entry.craft)
last:click()
local target=last.entry
local offset=list.offset
local saved={}
for i,row in ipairs(list.rows) do saved[i]=checkRow(row,false) end
click("Tracker items")
assert(list:IsVisible() and list.offset==offset and last.selection:IsVisible())
assert(visible("View recipe"))
local stock,part
for i,row in ipairs(list.rows) do
    assert(checkRow(row,true)==saved[i])
    if row.entry.item==2840 and row.entry.craft then part=row end
end
assert(part,"copper smelt should be visible")
part.toggle:click()
assert(part.toggle:GetText()=="Show")
click("Shopping list")
assert(last.selection:IsVisible() and not visible("Hide") and not visible("Show") and not visible("Show all"))
assert(list.offset==offset and checkRow(last,false)==saved[#saved])
list:scroll(-100)
stock=materialButton(2840)
assert(not stock.entry.craft)
stock:click()
click("Tracker items")
assert(stock.selection:IsVisible() and stock.toggle:GetText()=="Hide","independent stock and work visibility")
click("Turn tracker on")
W.frame:Hide()
local function countCraft(id)
    for _,entry in ipairs(W.trackerFrame.items) do
        if entry.craft and entry.craft.id==id then return entry.count end
    end
end
assert(not countCraft(2657))
assert(countCraft(target.craft.id)==target.count)
local overlay=W.trackerFrame
overlay:GetScript("OnMouseWheel")(overlay,-100)
local tail=overlay.rows[#overlay.rows]
assert(tail.entry.craft==target.craft)
tail.iconButton:click()
assert(last.selection:IsVisible() and last.entry.craft==target.craft and visible("View recipe"))
click("Show all")
W.frame:Hide()
assert(countCraft(2657)==8,"restored the correct number of smelts")
W.openTrackerItems(13463)
local herb=materialButton(13463)
assert(herb.selection:IsVisible())
herb.toggle:click()
click("Shopping list")
assert(herb.selection:IsVisible() and not herb.toggle:IsVisible() and herb.name:GetText()=="Dreamfoil")
assert(W.db.plan[3928]==2 and W.db.tracker.hidden[13463])
-- A watch at the end has no counterpart in Shopping. Keep the replacement
-- selection visible instead of showing details for a row above the page.
W.toggleGatheringItem(6359)
W.openTrackerItems(6359)
assert(materialButton(6359).selection:IsVisible() and list.offset>0)
click("Shopping list")
assert(not pcall(materialButton,6359) and list.rows[1].selection:IsVisible())
-- A multi-output row displays crafts in Shopping and material units in Tracker.
W.db.known[3938],W.db.known[2659]=true,true
W.db.plan={[3938]=2}
bags[2841]=1
W.refresh()
local bronze=materialButton(2841)
local make
for _,row in ipairs(bronze.parent.rows) do
    if row.entry and row.entry.craft==W.byID[2659] then make=row end
end
assert(make and make.entry.missing~=make.entry.count,"fixture must require multiple bars per smelt")
make:click()
checkRow(make,false)
assert(make.source:GetText()=="Make first" and find("Have / goal","label") and find("Source","label"))
click("Tracker items")
checkRow(make,true)
assert(make.selection:IsVisible() and find("Bank","label") and not make.progress:IsVisible())
click("Shopping list")
checkRow(make,false)
assert(make.selection:IsVisible() and not pcall(find,"Bank","label"))
print("Passed shared material lists, scrolling, step details, independent hide/show and overlay navigation.")

-- Hovering names, prices and controls should leave the view unobstructed.
local ctx=dofile("tests/ui-sample.lua")
local W=ctx.W
local function quiet(row)
    assert(not row.scripts.OnEnter and not row.scripts.OnLeave,"unexpected hover on "..row.text)
end
local function hover(row)
    quiet(row)
    local icon=assert(row.iconButton,"missing icon target")
    assert(icon:IsVisible() and icon.width==row.icon.width and icon.height==row.icon.height)
    assert(icon.px==row.icon.px and icon.py==row.icon.py,"icon target is misplaced")
    icon.scripts.OnEnter(icon)
    assert(GameTooltip:IsShown() and #ctx.tooltip()>0,"missing icon details")
    icon.scripts.OnLeave(icon)
    assert(not GameTooltip:IsShown(),"tooltip survived mouse exit")
    return icon
end

local mana=W.byID[17580]
find("","EditBox"):SetText(mana.name)
local row=find(mana.name,"label").parent
hover(row):click()
assert(W.db.selected==mana.id,"clicking icon must select its recipe")
local right=find("Add to plan","Button").parent
quiet(right.source.parent)
quiet(right.profit.parent)
quiet(right.mathText.parent)
hover(right.name.parent):click()
assert(opened==mana.id,"portrait should open the profession")
hover(materialButton(13467)):click()
local zone=find("Winterspring (53-60)","label").parent
quiet(zone)
local info=zone.infoButton
info.scripts.OnEnter(info)
assert(ctx.tooltip()[1][1]=="Winterspring (53-60)")
info.scripts.OnLeave(info)
zone:click()
assert(lastPin and lastPin.map==zone.entry.map,"clicking a zone should still set a waypoint")
CraftingWorkshopFrameTab2:click()
quiet(find("Turn tracker on","Button"))
quiet(find("Bags + bank","Button"))
quiet(find("Tracker items","Button"))
hover(materialButton(13463)):click()
assert(find("Dreamfoil","label"):IsVisible())
find("Tracker items","Button"):click()
quiet(find("Show all","Button"))
local managed=materialButton(13467)
quiet(managed.toggle)
hover(managed):click()
assert(managed.selection:IsVisible(),"icon should select managed material")
local queued=find(mana.name,"label").parent
hover(queued):click()
assert(W.frame.selectedTab==2 and queued.selection:IsVisible(),"queued icon must inspect in Tracker items")
find("View recipe","Button"):click()
assert(W.frame.selectedTab==1 and W.db.selected==mana.id,"explicit recipe navigation")
print("Passed icon tooltip, click delegation and quiet control checks.")

local sample=dofile("tests/ui-sample.lua")
local W=sample.W
local function press(button)
    local down=button:GetScript("OnMouseDown")
    if down then down(button,"LeftButton") end
end
local function wheel(pane)
    pane:GetScript("OnMouseWheel")(pane,-1)
end
local function hover(button)
    button:GetScript("OnEnter")(button)
end
local function tip() return sample.tooltip()[1][1] end

local guide=W.createFieldGuide(UIParent)
guide:selectMethod("Herbalism","")
local original=guide.selected
local row=guide.items.rows[1]
for _,button in ipairs({row,row.iconButton}) do
    local first=row.entry.item
    press(button)
    wheel(guide.items)
    assert(first~=row.entry.item)
    button:click()
    assert(guide.selected==original,"scroll selected another gathering material")
end
-- A previous press released off the row must not block the next icon click.
press(row)
wheel(guide.items)
press(row.iconButton)
guide:draw()
row.iconButton:click()
assert(guide.selected==row.entry.item and guide.selected~=original,"unchanged click was lost")

guide:selectMethod("Herbalism","")
local zone=guide.zones.rows[1]
assert(#guide.zones.data>#guide.zones.rows)
press(zone)
wheel(guide.zones)
zone:click()
assert(not lastPin,"placed a waypoint for a recycled zone")

-- Two locations can share a material and zone. New tables for unchanged
-- coordinates still represent the same destination.
local pins=0
local locations=W.ui.list(UIParent,0,0,240,1,25,function(button)
    button.infoButton=W.ui.tipTarget(button,0,0,20,function(r) GameTooltip:SetText(r.entry.title) end)
    button:SetScript("OnClick",function() pins=pins+1 end)
end,function() end)
local function locationsData()
    return {{item=1,map=2,title="First",points={.4,.5}},
            {item=1,map=2,title="Second",points={.6,.7}}}
end
locations:set(locationsData())
local info=locations.rows[1].infoButton
hover(info)
press(info)
wheel(locations)
assert(tip()=="Second","stale location tooltip")
info:click()
assert(pins==0,"changed coordinates still pinned")
press(info)
locations:set(locationsData())
info:click()
assert(pins==1,"stable refreshed coordinates ignored")

find("Flat list","Button"):click()
local recipes=find(W.byID[17574].name,"label"):GetParent():GetParent()
recipes.offset=0
recipes:draw()
local first=recipes.rows[1]
hover(first.iconButton)
local previous=tip()
assert(previous==W.itemName(first.entry.recipe.item))
W.market.prices[first.entry.recipe.item]=1
W.invalidate()
W.refresh()
assert(previous~=W.itemName(first.entry.recipe.item))
assert(GameTooltip:IsShown() and tip()==W.itemName(first.entry.recipe.item),"stale tooltip after price refresh")
wheel(recipes)
assert(tip()==W.itemName(first.entry.recipe.item),"stale tooltip after wheel")
GameTooltip:SetOwner(UIParent,"ANCHOR_RIGHT")
GameTooltip:SetText("External tooltip")
wheel(recipes)
first.iconButton:GetScript("OnLeave")(first.iconButton)
assert(GameTooltip:IsShown() and tip()=="External tooltip","touched another tooltip owner")

W.db.plan[3928]=2
W.toggleTracker()
W.frame:Hide()
local tracker=W.trackerFrame
assert(#tracker.items>#tracker.rows)
local item=tracker.rows[1]
for _,button in ipairs({item,item.iconButton}) do
    tracker.offset=0
    W.refreshTracker()
    local before=item.entry.item
    hover(item.iconButton)
    press(button)
    wheel(tracker)
    assert(before~=item.entry.item and tip()==W.itemName(item.entry.item),"stale anchored tracker tooltip")
    button:click()
    assert(not W.frame:IsShown(),"tracker opened a different material")
end
print("Passed recycled row, icon, zone, tooltip ownership and tracker checks.")

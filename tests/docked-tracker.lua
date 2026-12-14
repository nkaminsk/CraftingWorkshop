local W=dofile("tests/ui-sample.lua").W
local function click(text) find(text,"Button"):click() end
local settings=W.db.tracker
settings.x,settings.y=415,-230
UIParent:SetSize(1280,720)
W.setTab(2)
click("Turn tracker on")
local tracker=assert(W.trackerFrame,"missing tracker while Workshop open")
for _,tab in ipairs({1,2,3}) do
    W.setTab(tab)
    assert(tracker:IsVisible() and W.frame:IsVisible(),"visible on all tabs")
    assert(settings.x==415 and settings.y==-230,"preserve saved position")
    assert(tracker.px>=0 and tracker.px+tracker.width*tracker.scale<W.frame.px*W.frame.scale)
    assert((W.frame.px+W.frame.width)*W.frame.scale<=1280)
end
local row=tracker.rows[1]
local oldScale=tracker.scale
UIParent:SetSize(1200,700)
send("DISPLAY_SIZE_CHANGED")
advance(.5)
assert(tracker.scale<oldScale and tracker.scale==W.frame.scale,"refit at a smaller resolution")
tracker.GetLeft=function() return 30 end
tracker.GetTop=function() return 680 end
tracker.title.scripts.OnDragStart()
tracker.title.scripts.OnDragStop()
assert(tracker.scale==W.frame.scale and tracker.scale<1,"dragging must not enlarge the tracker over Workshop")
local movedX,movedY=settings.x,settings.y
assert(movedX~=415 and movedY~=-230,"save an explicit drag")
local id=row.entry.item
bags[id]=27
send("BAG_UPDATE_DELAYED")
advance(.3)
local matched
for _,r in ipairs(tracker.rows) do if r.entry and r.entry.item==id then matched=r end end
assert(matched and matched.entry.have==27)
matched:click()
assert(materialButton(id).selection:IsVisible() and tracker:IsVisible())
click("Turn tracker off")
assert(not tracker:IsVisible())
click("Turn tracker on")
W.frame:Hide()
assert(tracker:IsVisible() and tracker.scale==1 and tracker.px==movedX and tracker.py==-movedY)
print("Tracker stays visible, refreshes, fits beside Workshop and restores its position.")

-- High-resolution wheel input must never index Lua arrays at fractional offsets.
local W=dofile("tests/client.lua")
local paints=0
local pane=W.ui.list(UIParent,0,0,200,3,24,function() end,function() paints=paints+1 end)
local function wheel(view,n) view.scripts.OnMouseWheel(view,n) end
local function shown(start)
    assert(pane.offset==start-1,"unexpected list offset "..pane.offset)
    for i,row in ipairs(pane.rows) do
        assert(row:IsVisible() and row.entry==start+i-1,"empty or stale list row")
    end
end
pane:set({1,2,3,4,5,6,7})
for i=1,10 do wheel(pane,-.1) end
shown(2)
for i=1,10 do wheel(pane,.1) end
shown(1)
wheel(pane,-.5)
wheel(pane,-1)
wheel(pane,-.5)
shown(3)
wheel(pane,2)
wheel(pane,-.5)
pane.down:click()
wheel(pane,-.5)
shown(4)
pane.up:click()
shown(1)
wheel(pane,-.25)
shown(1)
wheel(pane,-.75)
shown(2)
wheel(pane,-.3)
wheel(pane,.5)
shown(2)
wheel(pane,.5)
shown(1)
wheel(pane,-48)
shown(5)
local last=paints
wheel(pane,-1)
assert(paints==last,"no redraw at bottom")
pane.up:click()
shown(2)
pane.down:click()
shown(5)
wheel(pane,.5)
pane:set({1,2,3,4})
wheel(pane,.5)
shown(2)
pane:set({1,2,3})
shown(1)
last=paints
wheel(pane,-4)
assert(paints==last,"a short list does not consume wheel events")

W.db.plan={[17574]=5,[17580]=4,[17571]=3,[17576]=2,[1251734]=2,[3928]=2,[7623]=1,[17575]=1}
W.db.tracker.enabled=true
W.refreshTracker()
local tracker=W.trackerFrame
assert(tracker and tracker.pager:IsVisible() and #tracker.items>=13)
wheel(tracker,-.4)
assert(tracker.offset==0)
wheel(tracker,-.6)
assert(tracker.offset==1 and tracker.rows[1].entry==tracker.items[2])
wheel(tracker,-.5)
wheel(tracker,-1)
wheel(tracker,-.5)
assert(tracker.offset==3)
wheel(tracker,-.5)
tracker.up:click()
wheel(tracker,-.5)
assert(tracker.offset==0)
wheel(tracker,-100)
assert(tracker.rows[#tracker.rows].entry==tracker.items[#tracker.items])
tracker.fold:click()
local prior=tracker.offset
wheel(tracker,3)
assert(tracker.offset==prior)
tracker.fold:click()
local lastRow=tracker.rows[#tracker.rows]
local selected=lastRow.entry.item
assert(not W.frame and #tracker.items>9)
lastRow:click()
assert(materialButton(selected).selection:IsVisible(),"first visit must scroll to the tracked material")
print("Passed fractional wheel, paging, bounds and tracker checks.")

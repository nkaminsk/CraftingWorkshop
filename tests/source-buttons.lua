local W=dofile("tests/ui-sample.lua").W
local maps=0
C_Map.OpenWorldMap=function() maps=maps+1 end
for _,tab in ipairs({1,2}) do
    W.setTab(tab)
    materialButton(13463):click()
    local pin=find("Set waypoint","Button")
    local row=pin.parent
    assert(row.entry and row.entry.map and row.entry.points)
    pin:click()
    assert(lastPin.map==row.entry.map and maps==tab-1)
    lastPin=nil
    row.infoButton:click()
    assert(not lastPin and maps==tab-1,"info has no waypoint side effect")
    row:click()
    assert(lastPin.map==row.entry.map and maps==tab,"row still opens map")
    materialButton(8925):click()
    assert(pin:IsVisible() and row.entry.item==8925 and row.entry.seller=="Edna Mullby")
    pin:click()
    assert(lastPin.map==1453 and lastPin.x==.6468,"vendor button must replace the old gathering pin")
end
print("Explicit waypoint buttons, information and map actions work in both bottom panels.")

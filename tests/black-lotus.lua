-- A Black Lotus node is a direct source, and can yield one extra itself.
local W=dofile("tests/client.lua")
local lotus=13468
local g=W.createFieldGuide(UIParent)
local function has(text,part) return text:find(part,1,true)~=nil end
local function checkHint()
    local hint=g.zoneHint:GetText()
    assert(has(hint,"1-3%") and has(hint,"1 extra Black Lotus"),hint)
end
local function selectHerb(query)
    g:selectMethod("Herbalism",query,true)
    return g.items.data[1]
end
local entry=selectHerb("Black Lotus")
assert(entry.item==lotus and entry.skill==300,"keep the direct node skill and exact search priority")
local direct,parents=0,{}
for _,area in ipairs(entry.areas) do
    if area.bonus then
        parents[area.bonus]=true
        assert(has(area.detail,"1-3%") and has(area.detail,area.bonus),"identify the bonus source in the plan")
    else
        assert(not next(parents),"direct nodes first")
        direct=direct+1
    end
end
assert(direct==5 and parents.Dreamfoil and not parents["Black Lotus"],"keep nodes without recursive bonus sources")
checkHint()
for _,id in ipairs({8846,13464,13463,13465,13466,13467,248821,248823}) do
    local name=W.itemName(id)
    assert(parents[name],"missing "..name)
    parents[name]=nil
    assert(selectHerb(name).item==id,"the actual herb wins over an incidental drop")
    checkHint()
    local result=selectHerb("Black Lotus "..name)
    assert(result.item==lotus and #result.areas==#W.spots[id],"each matching herb area is listed once")
    for i,area in ipairs(result.areas) do
        local plant=W.spots[id][i]
        assert(area.bonus==name and area.map==plant.map and area.points==plant.points and area.method==plant.method)
    end
    local row=g.zones.rows[1]
    assert(has(row.coords:GetText(),name),"show the herb even without a known pin")
    if id==248823 then
        assert(not row.waypoint:IsShown(),"Marefoil is zone-only")
    elseif id==13463 then
        row.waypoint:click()
        local point=W.spots[id][1]
        assert(lastPin.map==point.map and lastPin.x==point.points[1] and lastPin.y==point.points[2])
    end
end
assert(not next(parents),"only the eight other herbs are bonus sources")
local nearby={}
for _,source in ipairs(W.findSources(nil,13463,{{item=lotus}})) do
    nearby[source.map]=source.also
end
assert(nearby[1423]=="Black Lotus","a direct source takes precedence")
assert(has(nearby[1447],"1-3%"),"nearby materials must distinguish incidental drops")
selectHerb("Black Lotus")
g.category.options["Chance drops"]()
assert(g.selected==lotus and g.items.data[1].skill==250)
for _,area in ipairs(g.zones.data) do assert(area.bonus,"chance filter contains a direct node") end
g.category.options.Herbs()
assert(g.selected==lotus and #g.zones.data==5 and g.items.data[1].skill==300)
for _,area in ipairs(g.zones.data) do assert(not area.bonus) end
selectHerb("Ghost Mushroom")
assert(not has(g.zoneHint:GetText(),"Black Lotus"),"reset the bonus hint when switching herbs")
W.toggleGatheringItem(lotus)
local lines={}
GameTooltip.AddLine=function(_,line) lines[#lines+1]=line end
local icon=W.trackerFrame.rows[1].iconButton
icon.scripts.OnEnter(icon)
assert(#lines<=5 and lines[1]=="Herbalism 300" and has(table.concat(lines),"1-3%"))
print("Passed Black Lotus nodes, extra drops, filters, pins and tracker hints.")

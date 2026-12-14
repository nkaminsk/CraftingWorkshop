-- Two transmutes can supply the same item at different depths.
local W=dofile("tests/client.lua")
local mace,fire,life,earth=1252362,7078,12803,7076
W.db.known={[17560]=true,[17565]=true,[mace]=true}
W.db.plan={[mace]=1}
W.saveCheck(fire,{1,1})
W.saveCheck(life,{2,2})
W.saveCheck(earth,{3,1})
W.show(nil,"Thorium Greatmace")
local function check(buy,makeLife,total)
    W.refresh()
    local quote=W.evaluate(W.byID[mace]).inputs[earth]
    assert(quote.total==total and quote.covered==buy and quote.craftUnits==4-buy)
    local lines,crafts={},{}
    function GameTooltip:AddLine(text)
        lines[text]=true
        if text:match("^Craft %d") then crafts[#crafts+1]=text end
    end
    function GameTooltip:AddDoubleLine(text) lines[text]=true end
    local icon=materialButton(earth).iconButton
    icon:GetScript("OnEnter")(icon)
    assert(lines["Craft 1 with Transmute: Fire to Earth."],"show the first source of Earth")
    assert(lines["Craft "..makeLife.." with Transmute: Life to Earth."],"attribute only the remaining units to Life")
    local first=makeLife==3 and "Life" or "Fire"
    assert(crafts[1]:find(first,1,true),"list the cheaper transmute first")
    assert(not lines["Make Transmute: Life to Earth"],"a combined price cannot be attributed to one transmute")
    assert((not not lines["Buy 1 at auction."])==(buy==1))
    local queue,_,_,_,_,parts=W.plan()
    local steps=W.orderedSteps(queue,parts)
    local details=W.createStepDetails(UIParent,function() end,function() end)
    details:draw(steps[#steps])
    for _,row in ipairs(details.inputs.rows) do
        if row.entry and row.entry.item==earth then
            assert(row.source:GetText():find("Steps 1, 2",1,true),"show both contributing steps")
            return
        end
    end
    error("missing Earth input")
end
check(1,2,8)
W.saveCheck(fire,{4,1})
W.saveCheck(life,{1,3})
W.saveCheck(earth,{5,1})
check(0,3,7)
print("Passed mixed transmute and auction supply breakdowns.")

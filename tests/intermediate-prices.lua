-- A planned intermediate spans two buyout levels. Its unit estimate should
-- follow the number of batches to make and leave the single-craft cache intact.
local W=dofile("tests/client.lua")
local pants,hide=W.byID[1255029],W.byID[19047]
local product,salt,raw=15407,15409,8171
W.db.known[hide.id],W.db.known[pants.id]=true,true
W.db.makeIntermediates=true
W.db.plan={[pants.id]=4}
W.saveCheck(salt,{100,1,300,12})
W.saveCheck(raw,{500,12})
assert(W.evaluate(hide).cost==300 and W.yield(hide)==2)
local _,_,_,estimates=W.plan(true)
local input=estimates[pants.id].inputs[product]
assert(input.total==1400 and input.price==350)
W.show()
W.setTab(2)
local function make()
    for _,row in ipairs(materialButton(product).parent.rows) do
        if row.entry and row.entry.craft==hide then return row end
    end
    error("No Cured Rugged Hide work order")
end
local function check(count,value)
    local row=make()
    assert(row.entry.count==count and row.entry.output==count*2)
    local expected=W.money(value)
    assert(row.price:GetText()==expected,"Make first: "..count.." crafts show "..row.price:GetText()..", expected "..expected)
    local prices={}
    function GameTooltip:AddDoubleLine(name,amount)
        prices[name]=amount
    end
    row.iconButton:GetScript("OnEnter")(row.iconButton)
    assert(prices["Cost per item"]==expected,"expected the displayed batch average in the material tooltip")
    assert(prices["Materials for this step"]==W.money(value and value*count*2),"expected the batch total")
    row.iconButton:GetScript("OnLeave")(row.iconButton)
    assert(W.evaluate(hide).cost==300,"batch estimate must not change single-craft replacement cost")
end
check(2,350)
W.setTab(2,"tracker")
check(2,350)
W.changePlan(pants.id,2)
check(3,2200/6)
bags[product]=4
send("BAG_UPDATE_DELAYED")
advance(.4)
check(1,300)
bags[product]=0
send("BAG_UPDATE_DELAYED")
advance(.4)
check(3,2200/6)
W.setTab(2,"shopping")
check(3,2200/6)
-- Replacing the book, even with the same best ask, must invalidate batch prices.
W.saveCheck(salt,{100,1,500,12})
W.refresh()
check(3,2600/6)
W.saveCheck(salt,{100,1})
W.refresh()
check(3,nil)
print("Passed multi-output intermediate cost, tooltip, quantity, bags, refresh and supply checks.")

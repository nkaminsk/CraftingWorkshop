local W=dofile("tests/client.lua")
local water,earth,life=7080,7076,12803
local toWater,toEarth,toLife=17561,17565,17566
W.db.known={}
for id=17559,17566 do W.db.known[id]=true end
W.db.makeIntermediates=false
W.db.plan={[toWater]=1,[toEarth]=1,[toLife]=1}
W.db.tracker.enabled=true
W.saveBrowseSnapshot({[earth]=360,[life]=304,[water]=1000},3)
local function tracked(id)
    for _,row in ipairs(W.trackerFrame.items) do
        if not row.craft and row.item==id then return row end
    end
end

-- One Life is a direct input. The other can make Earth for Water,
-- but cannot make Earth for the conversion back to Life.
bags={[life]=2}
W.refreshTracker()
local _,buy,_,prices,_,steps=W.plan(true)
assert(#buy==1 and buy[1].item==earth and buy[1].count==1)
assert(#steps==1 and steps[1].recipe.id==toEarth and steps[1].times==1)
assert(tracked(earth).missing==1 and tracked(life).goal==2)
bags[earth]=1
send("BAG_UPDATE_DELAYED")
advance(.5)
local _,after,_,updated,_,parts=W.plan(true)
assert(#after==0,"buying the requested Earth must clear the shopping list")
assert(#parts==1 and parts[1].recipe.id==toEarth and parts[1].times==1)
assert(tracked(earth).goal==1 and tracked(earth).missing==0 and tracked(life).goal==2)
for id,price in pairs(prices) do
    assert(price.profit and price.profit==updated[id].profit,"stock must not change replacement margins")
end

-- Keep the last Life for its own goal. Once both Earth are in bags,
-- no intermediate or further purchase is necessary.
bags[life]=1
_,buy,_,_,_,steps=W.plan()
assert(#buy==1 and buy[1].item==earth and buy[1].count==1 and #steps==0)
bags[earth]=2
_,buy,_,_,_,steps=W.plan()
assert(#buy==0 and #steps==0)

-- Both goals have alternatives, but only the Water goal can use Life
-- and only the Life goal can start a chain from Undeath through Water.
W.db.plan={[toWater]=10,[toLife]=3}
bags={[earth]=6,[life]=4,[12808]=3}
_,buy,_,_,_,steps=W.plan()
assert(#buy==0 and #steps==5,"use both independent sources before shared stock")

-- Use only enough conversions to cover the shortfall.
bags={[earth]=12,[life]=20,[12808]=20}
_,buy,_,_,_,steps=W.plan()
assert(#buy==0)
for _,step in ipairs(steps) do assert(step.times==1,"only one more Earth is needed") end
print("Passed transmute stock, tracker and pricing checks.")

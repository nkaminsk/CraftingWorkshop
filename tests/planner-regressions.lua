-- Run from CraftingWorkshop with lua tests/planner-regressions.lua ./
local W=dofile("tests/client.lua")
local modulator=W.byID[3926]
local bolts,bar,cloth=4359,2840,2589
W.db.known[3922],W.db.known[3926]=true,true
W.db.plan={[3926]=1}
W.saveCheck(modulator.item,{250,1})
W.saveCheck(bolts,{80,2})
W.saveCheck(cloth,{20,2})
W.saveCheck(bar,{10,1})

-- A modulator requires a bar even if we buy both handfuls of bolts.
-- Don't spend the only bar on an optional subcraft.
local function checkModulator()
    assert(W.evaluate(modulator).cost==210,"reserve the bar before pricing bolts")
    assert(W.forAmount(modulator.item,1).price==210,"same decision as an intermediate")
    local _,buy,craft,estimates=W.plan(true)
    assert(estimates[3926].profit==28,"plan uses the same replacement cost")
    assert(#craft==0,"buy both bolts")
    local bill=0
    for _,item in ipairs(buy) do bill=bill+item.route.total end
    assert(bill==210,"all direct requirements supplied")
end
checkModulator()
W.saveCheck(bar,{10,1,500,2})
checkModulator()
assert(modulator.mats[1][1]==bolts,"keep catalog display order")

-- Existing bars satisfy the direct requirement first. A second bar
-- can legitimately displace one auction purchase.
bags[bar]=1
W.saveCheck(bar,{})
local _,buy,craft=W.plan()
assert(#craft==0 and #buy==2,"save the carried bar")
bags[bar]=2
_,buy,craft=W.plan()
assert(#craft==1 and craft[1].times==1,"use the spare bar for bolts")

-- Arcane Bomb needs three Thorium Bars directly. A Delicate Arcanite
-- Converter can also use Thorium via Transmute: Arcanite two levels down.
W.db.known[19815],W.db.known[17187]=true,true
W.saveCheck(12359,{10,3})
W.saveCheck(12363,{5,1})
W.saveCheck(14227,{10,1})
W.saveCheck(14047,{20,1})
W.saveCheck(16006,{200,1})
assert(W.evaluate(W.byID[19831]).cost==250/3,"reserve inputs across nested choices")

-- Earth to Life needs a real source of Earth. Spending a Living Essence
-- to make that Earth would simply return the item the player started with.
local earth,life=7076,12803
local toLife,toEarth,toWater=17566,17565,17561
W.db.known={[toLife]=true,[toEarth]=true,[toWater]=true}
W.db.plan={[toLife]=1}
bags[life]=1
W.saveCheck(life,{10,4})
W.saveCheck(earth,{50,4})
for _,own in ipairs({false,true}) do
    W.db.makeIntermediates=own
    local _,purchases,work,estimates,goals=W.plan(true)
    assert(#work==0 and #purchases==1 and purchases[1].item==earth,"no reverse transmute")
    assert(#goals==1 and goals[1].item==earth and goals[1].missing==1,"keep existing Life")
    assert(estimates[toLife].cost==50 and W.evaluate(W.byID[toLife]).cost==50,"exclude circular prices")
    bags[earth]=1
    _,purchases,work,estimates,goals=W.plan(true)
    assert(#work==0 and #purchases==0 and goals[1].used==1,"use real Earth from inventory")
    bags[earth]=0
end
W.db.makeIntermediates=false
bags[life]=0
W.saveCheck(earth,{})
local _,purchases,work,estimates=W.plan(true)
assert(#work==0 and purchases[1].item==earth,"do not buy the goal to make itself")
assert(not estimates[toLife].cost and not W.evaluate(W.byID[toLife]).cost,"missing Earth stays unpriced")
assert(W.cost(earth).price==10,"Life is still a valid source when pricing Earth on its own")

-- A second queued recipe can still buy Life. A separate Earth to Water
-- plan can convert Life to Earth from either stock or a listing.
W.saveCheck(earth,{50,1})
W.db.plan={[toLife]=1,[19793]=1}
local _,_,_,mixed=W.plan(true)
assert(mixed[toLife].cost==50 and mixed[19793].inputs[life].price==10,"later goals may buy Life")
W.db.plan={[toWater]=1}
bags[life]=1
_,purchases,work,estimates=W.plan(true)
assert(#purchases==0 and #work==1 and work[1].recipe.id==toEarth,"independent goals can spend Life")
assert(estimates[toWater].cost==10,"independent goals can price Life to Earth")

-- Fire to Earth is a valid alternative for the original recipe even
-- when the reverse conversion would appear cheaper using bank stock.
local fire,toEarthFromFire=7078,17560
local itemCount=C_Item.GetItemCount
C_Item.GetItemCount=function(id,bank) return bank and id==life and 1 or itemCount(id,bank) end
bags[life]=0
W.db.plan={[toLife]=1}
W.db.known[toEarthFromFire]=true
W.saveCheck(fire,{20,1})
_,purchases,work,estimates=W.plan(true)
assert(#work==1 and work[1].recipe.id==toEarthFromFire,"retain alternative Earth producer")
assert(#purchases==1 and purchases[1].item==fire,"leave banked Life alone")
assert(estimates[toLife].cost==20 and W.evaluate(W.byID[toLife]).cost==20,"price real alternative")
C_Item.GetItemCount=itemCount

-- A later Mechanical Squirrel needs the second bar directly. Buying
-- three handfuls of bolts leaves enough for both scheduled recipes.
W.db.known={[3922]=true,[3926]=true,[3928]=true}
W.db.plan={[3926]=1,[3928]=1}
bags={}
W.saveCheck(bar,{10,2})
W.saveCheck(bolts,{50,3})
W.saveCheck(modulator.item,{100,1})
W.saveCheck(cloth,{10,2})
W.saveCheck(774,{20,2})
_,purchases,work,estimates=W.plan(true)
assert(#work==0 and estimates[3926].cost==130 and estimates[3928].cost==200)
for _,row in ipairs(purchases) do bags[row.item]=row.count end
assert(bags[bar]==2 and bags[bolts]==3 and #select(2,W.plan())==0)

-- Earth to Life cannot use Life to make its own input. Once the shopping
-- list is in bags, reserve the purchased Earth for that restricted goal.
W.db.known={[toWater]=true,[toEarth]=true,[toLife]=true}
W.db.plan={[toWater]=1,[toLife]=1}
bags={}
W.saveCheck(earth,{50,10})
W.saveCheck(life,{10,10})
_,purchases,work,estimates=W.plan(true)
assert(#purchases==2 and estimates[toWater].cost==10 and estimates[toLife].cost==50)
for _,row in ipairs(purchases) do bags[row.item]=row.count end
_,purchases,work=W.plan()
assert(#purchases==0 and #work==1 and work[1].recipe.id==toEarth)
bags[life],bags[earth]=0,2
_,purchases,work=W.plan()
assert(#purchases==0 and #work==0,"the intermediate completes the collection")

-- A different direct input in a conversion cycle can still be used when
-- the bags contain enough for both that craft and the original goal.
for id=17559,17566 do W.db.known[id]=true end
W.db.plan={[17559]=1,[toWater]=1}
W.saveSnapshot({},{},0)
bags={[earth]=2}
local _,buy,_,_,_,steps=W.plan()
assert(#buy==0 and #steps==2 and steps[1].recipe.id==toWater)
bags={[earth]=1,[7080]=1}
_,buy,_,_,_,steps=W.plan()
assert(#buy==0 and #steps==1 and steps[1].recipe.id==17562)
bags={[earth]=1,[7082]=1}
_,buy,_,_,_,steps=W.plan()
assert(#buy==0 and #steps==0)
print("Passed shared ingredient and transmute allocation checks.")

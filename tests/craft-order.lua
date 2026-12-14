-- Run from CraftingWorkshop with lua tests/craft-order.lua ./
local W = dofile("tests/client.lua")
local ore,bar,bolts,modulator = 2770,2840,4359,4363
local function check(steps,index,id,times,extra)
    local step = assert(steps[index],"missing step "..index)
    assert(step.recipe==W.byID[id] and W.db.known[id],"unexpected recipe at "..index)
    assert(step.times==times and step.output==times*W.yield(step.recipe),"batch count for "..id)
    assert(step.extra==(extra or 0),"unused output for "..id)
end
local function findItem(list,id)
    for _,row in ipairs(list) do if row.item==id then return row end end
end

-- Two Mechanical Squirrels use bars both directly and through two
-- Engineering recipes. No price feed is needed when all stock is present.
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.plan={[3928]=2}
bags[ore],bags[2589],bags[774]=10,4,4
local queue,buy,sub,estimates,goals,steps=W.plan(true)
assert(#queue==1 and #buy==0 and #sub==3 and #steps==3)
check(steps,1,2657,10)
check(steps,2,3922,6)
check(steps,3,3926,2)
assert(steps[1].recipe.job=="Mining" and steps[2].recipe.job=="Engineering")
assert(estimates[3928].cost==nil,"stock does not become a zero replacement price")
local trial={[3926]=1}
local trialQueue,_,_,trialPrices,_,trialSteps=W.plan(true,trial)
assert(#trialQueue==1 and trialQueue[1].id==3926 and trialPrices[3926].crafts==1)
check(trialSteps,1,2657,3)
assert(W.db.plan[3928]==2 and not W.db.plan[3926] and trial[3926]==1)
assert(#W.plan(false,{})==0 and W.planStock(ore).have==10,"empty preview and stock")

-- Both rows require bars of their own. Additional bars for the five
-- handfuls of bolts and the extra modulator must be smelted first.
W.db.plan={[3926]=1,[3928]=1}
bags[bar],bags[ore]=3,5
queue,buy,sub,estimates,goals,steps=W.plan()
local totals={}
for _,work in ipairs(sub) do totals[work.recipe.id]=work.times end
assert(totals[3922]==5 and totals[2657]==5 and totals[3926]==1,"aggregate the actual crafts")
check(steps,1,2657,5)
check(steps,2,3922,5)
check(steps,3,3926,1)

-- The opt-in route expands known crafts all the way to unpriced raw
-- reagents. Unknown or unlearned steps remain on the shopping list.
W.db.plan={[3928]=2}
bags[bar],bags[ore]=0,7
W.db.makeIntermediates=true
queue,buy,sub,estimates,goals,steps=W.plan(true)
assert(#buy==1 and buy[1].item==ore and buy[1].count==3 and not buy[1].route.price)
assert(findItem(goals,ore).goal==10 and estimates[3928].cost==nil)
check(steps,1,2657,10)
check(steps,2,3922,6)
check(steps,3,3926,2)
W.db.known[2657]=nil
W.invalidate()
queue,buy,sub,estimates,goals,steps=W.plan()
assert(#steps==2 and #buy==1 and buy[1].item==bar and buy[1].count==10)
check(steps,1,3922,6)
W.db.known[2657]=true
W.invalidate()

-- Completed intermediates, including banked ones, reduce later work.
local count=C_Item.GetItemCount
C_Item.GetItemCount=function(id,bank)
    return count(id)+(bank and id==modulator and 1 or 0)
end
bags[bolts],bags[bar]=2,1
steps=select(6,W.plan())
check(steps,1,2657,4)
check(steps,2,3922,2)
check(steps,3,3926,1)
W.db.tracker.bagsOnly=true
steps=select(6,W.plan())
check(steps,1,2657,7)
check(steps,2,3922,4)
check(steps,3,3926,2)
C_Item.GetItemCount=count
bags[bolts],bags[bar],bags[ore],bags[2589]=0,0,0,0

-- Cheap finished components still set replacement value in either mode.
W.saveCheck(bar,{10,20})
W.saveCheck(bolts,{2,20})
W.saveCheck(modulator,{1,20})
W.saveCheck(774,{3,10})
W.saveCheck(4401,{100,3})
queue,buy,sub,estimates,goals,steps=W.plan(true)
local profit=estimates[3928].profit
assert(profit==76 and #steps==3 and findItem(buy,ore).count==10)
W.db.makeIntermediates=false
queue,buy,sub,estimates,goals,steps=W.plan(true)
assert(#steps==0 and #sub==0 and not findItem(buy,ore),"reject trial crafts")
assert(estimates[3928].profit==profit and W.evaluate(queue[1]).profit==profit)

-- Seven bars need four bronze batches, but another seven can use the spare.
W.db.makeIntermediates=true
W.db.known={[2659]=true,[2670]=true,[2741]=true}
W.db.plan={[2670]=1}
W.invalidate()
steps=select(6,W.plan())
check(steps,1,2659,4,1)
W.db.plan[2741]=1
steps=select(6,W.plan())
assert(#steps==1)
check(steps,1,2659,7)

-- Reciprocal transmutes must terminate at a source, never at the queued
-- product. In price mode both directions can genuinely be committed when
-- the available buyout levels change across independent queue rows.
W.db.known={[17561]=true,[17565]=true,[17566]=true,[19793]=true}
W.db.plan={[17566]=1}
W.invalidate()
queue,buy,sub,estimates,goals,steps=W.plan()
assert(#steps==0 and #buy==1 and buy[1].item==7076)
steps=select(6,W.plan(false,{[17561]=1,[17566]=1}))
assert(#steps==0,"do not buy Life to make Earth to make Life when another goal also needs Earth")
W.db.plan={[17561]=1,[19793]=1}
W.saveCheck(12803,{10,1,100,5})
W.saveCheck(7076,{50,1})
steps=select(6,W.plan())
assert(#steps==1)
check(steps,1,17565,1)
W.db.makeIntermediates=false
steps=select(6,W.plan())
assert(#steps==2)
check(steps,1,17565,1)
check(steps,2,17566,1)
W.db.plan={}
assert(#select(6,W.plan())==0)

-- With four Engineering goals and partially stocked components, finish
-- the forge work in one visit. Every single craft triggers a fresh plan.
local previousBags=bags
W.db.makeIntermediates=true
W.db.known={}
local batches={{2657,28},{3304,6},{2659,7,1},{3922,16},{3926,5},{3938,2},{3942,3}}
local finals={{3928,2},{3932,3},{3952,1},{6458,1}}
for _,batch in ipairs(batches) do W.db.known[batch[1]]=true end
for _,goal in ipairs(finals) do
    W.db.known[goal[1]]=true
    W.db.plan[goal[1]]=goal[2]
end
bags={[ore]=45,[2771]=20,[bar]=2,[3576]=1,[bolts]=2,[modulator]=1,[4371]=1,[4375]=1,
      [2589]=10,[2592]=6,[774]=4,[1206]=2,[2880]=2,[2319]=2}
W.invalidate()
local function craftOne(recipe)
    for _,mat in ipairs(recipe.mats) do
        assert((bags[mat[1]] or 0)>=mat[2],"missing input for "..recipe.name)
        bags[mat[1]]=bags[mat[1]]-mat[2]
    end
    bags[recipe.item]=(bags[recipe.item] or 0)+W.yield(recipe)
end
for i,batch in ipairs(batches) do
    for remaining=batch[2],1,-1 do
        queue,buy,sub,estimates,goals,steps=W.plan(true)
        assert(#buy==0 and #steps==#batches-i+1)
        for j=i,#batches do
            local expected=batches[j]
            check(steps,j-i+1,expected[1],j==i and remaining or expected[2],expected[3])
        end
        craftOne(steps[1].recipe)
    end
end
for _,goal in ipairs(finals) do
    for remaining=goal[2],1,-1 do
        queue,buy,sub,estimates,goals,steps=W.plan()
        assert(#buy==0 and #steps==0 and queue[1].id==goal[1] and W.db.plan[goal[1]]==remaining)
        craftOne(queue[1])
        W.changePlan(goal[1],-1)
    end
    assert(bags[W.byID[goal[1]].item]==goal[2])
end
assert(not next(W.db.plan) and bags[ore]==17 and bags[2771]==14 and bags[2841]==1)
bags=previousBags

-- Replay the displayed steps for each catalog recipe. Starting with exactly
-- the collection goals, no step may spend stock before it is produced.
W.db.makeIntermediates=true
for _,r in ipairs(W.recipes) do W.db.known[r.id]=true end
W.invalidate()
for _,recipe in ipairs(W.recipes) do
    local _,_,_,_,targets,order=W.plan(false,{[recipe.id]=3})
    local available={}
    for _,row in ipairs(targets) do available[row.item]=row.goal end
    local function spend(r,n)
        for _,mat in ipairs(r.mats) do
            local id=mat[1]
            available[id]=(available[id] or 0)-mat[2]*n
            assert(available[id]>=0,"missing input "..id.." for "..r.id)
        end
    end
    for _,step in ipairs(order) do
        spend(step.recipe,step.times)
        local id=step.recipe.item
        available[id]=(available[id] or 0)+step.output-step.extra
    end
    spend(recipe,3)
    for id,left in pairs(available) do assert(left==0,"unexpected remainder for "..id) end
end
print("Passed stock, pricing, yield and cycle checks and replayed "..#W.recipes.." craft orders.")

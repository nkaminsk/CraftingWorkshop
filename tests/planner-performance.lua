-- Two successive two-output intermediates leave different spares. A change
-- in the herb price used to trigger a new quote for the entire remainder
-- on virtually every unit at both levels of the plan.
local W=dofile("tests/client.lua")
local final,part,sub,fuel=1266933,23486,12754,11456
W.db.known={[final]=true,[part]=true,[sub]=true,[fuel]=true}
local n,cheap=9999,501
W.db.plan={[final]=n}
local cachedPrice,reads=W.cachedPrice,0
W.cachedPrice=function(id)
    reads=reads+1
    assert(reads<5000,"repeated quotes for the remaining plan")
    return cachedPrice(id)
end

local function plan(offer,herbs)
    local books={
        [3860]={1,n*10},[18631]={1,n},[7077]={1,n*4},[7910]={1,n*2},
        [10561]={1,n},[10507]={1,n*6},[10560]={1,n},[4625]=herbs,
        [9260]={1,n},[260813]={10,n*2},
    }
    if offer then
        books[18984]={offer,n}
        books[10586]={10000,n}
    end
    local asks,count={},0
    for id,book in pairs(books) do asks[id],count=book[1],count+1 end
    W.saveSnapshot(asks,books,count)
    reads=0
    local _,shopping,_,estimates,_,steps=W.plan(true)
    local buy,made={},{}
    for _,row in ipairs(shopping) do buy[row.item]=row end
    for _,step in ipairs(steps) do made[step.recipe.id]=step end
    return estimates[final],buy,made
end

-- Each herb covers four finished units. Use the actual cost of whole
-- batches for shopping, and only the consumed fraction for margins.
local split=4*cheap
local value,buy,made=plan(100000,{1,cheap,20,n})
assert(math.abs(value.cost*n-(split*51.5+(n-split)*56.25))<0.00001)
assert(made[fuel].times==2500 and made[sub].times==5000 and made[part].times==n)
assert(made[sub].extra==1 and made[fuel].extra==0)
assert(buy[4625].count==2500 and buy[4625].route.total==cheap+20*(2500-cheap))

-- At the second level it becomes cheaper to buy the finished part.
value,buy,made=plan(34,{1,cheap,20,n})
assert(math.abs(value.cost*n-(split*51.5+(n-split)*54))<0.00001)
assert(made[part].times==split and buy[18984].count==n-split)
assert(buy[4625].count==cheap and made[fuel].times==cheap)

-- No fallback listing. A failed quote for the entire quantity must still
-- reserve all available partial batches without retrying every suffix.
value,buy,made=plan(nil,{1,cheap})
assert(not value.cost and made[part].times==split)
assert(buy[4625].count==cheap and buy[18984].count==n-split)
assert(not buy[18984].route.price)

-- A leatherworker with shallow auctions can exhaust five successive
-- conversions. Rule out impossible quantities before pricing each route.
W.db.known={}
for _,r in ipairs(W.byJob.Leatherworking) do W.db.known[r.id]=true end
bags={}
for _,id in ipairs({8170,4304,4234,2319,2318,2934}) do
    W.saveCheck(id,{100,1,200,3})
    bags[id]=1
end
local crown=W.byID[1255016]
W.saveCheck(crown.item,{50000,2})
reads=0
assert(not W.matches(crown,"Buy missing"),"cannot supply the required 20 Rugged Leather")
assert(reads<200,"repeated partial purchases inside failed conversion trials: "..reads)
print("Passed bounded nested planning, price changes and partial supply.")

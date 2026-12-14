-- Run from CraftingWorkshop with lua tests/planning.lua ./
local W = dofile("tests/client.lua")
local checks = 0
local function eq(actual,expected,why)
    assert(actual==expected,why.." (got "..tostring(actual)..", wanted "..tostring(expected)..")")
    checks = checks+1
end
local function click(text) find(text,"Button"):click() end
local command = SlashCmdList.CRAFTINGWORKSHOP
local robe = W.byID[7623]
local linen,bolt,thread = 2589,2996,2320
local potion,herb,fire = W.byID[17574],13463,7068
local function plan()
    local _,buy,craft,prices = W.plan(true)
    local shopping,work = {},{}
    for _,entry in ipairs(buy) do shopping[entry.item]=entry end
    for _,entry in ipairs(craft) do work[entry.recipe.id]=entry.times end
    return shopping,work,prices
end

-- A temporarily missing row must not mark a whole profession as unlearned.
local getData = C_TradeSkillUI.GetRecipeInfo
C_TradeSkillUI.GetRecipeInfo = function(id)
    if id~=17574 then return getData(id) end
end
send("TRADE_SKILL_SHOW")
advance(.25)
eq(W.status(potion),"Unchecked","incomplete profession")
eq(W.db.studied.Alchemy,nil,"no partial commit")
C_TradeSkillUI.GetRecipeInfo = getData
advance(.55)
eq(W.status(potion),"Learned","complete retry")
local ids = C_TradeSkillUI.GetAllRecipeIDs
C_TradeSkillUI.GetAllRecipeIDs = function() return {17574,2963} end
eq(W.scanProfession(),"loading","reject mixed profession data")
eq(W.db.known[2963],nil,"no leaked tailoring knowledge")
C_TradeSkillUI.GetAllRecipeIDs = ids
send("TRADE_SKILL_CLOSE")

-- Craft one cheap bolt, then buy two. Keep the cheaper path even when
-- deep, expensive cloth listings or insufficient cloth would change it.
W.db.known[2963]=true
W.db.known[7623]=true
W.db.plan={[7623]=1}
W.saveCheck(robe.item,{500,2})
W.saveCheck(bolt,{60,3})
W.saveCheck(linen,{10,2,1000,10})
local v=W.evaluate(robe)
eq(v.cost,150,"change route when the cost to craft increases")
eq(v.profit,325,"unit profit")
eq(v.inputs[bolt].craftUnits,1,"make only the cheap first bolt")
eq(v.inputs[bolt].covered,2,"buy remaining two")
local shopping,work,prices = plan()
eq(shopping[bolt].count,2,"two purchased bolts")
eq(shopping[linen].count,2,"two cloth used")
eq(work[2963],1,"make one bolt")
eq(prices[7623].cost,v.cost,"batch of one matches opportunity")
W.saveCheck(linen,{10,2})
eq(W.evaluate(robe).cost,150,"exhausted cloth leaves other available options")
W.saveCheck(linen,{10,2,50,2})
W.saveCheck(bolt,{18,1,85,2})
v=W.evaluate(robe)
eq(v.cost,18+20+85+10,"buy then craft then buy")
eq(v.inputs[bolt].total,123,"three segments for one item")
shopping,work=plan()
eq(shopping[bolt].route.price,51.5,"purchase average ignores crafted quantity")
eq(shopping[linen].count,2,"unused alternative does not reserve cloth")
eq(work[2963],1,"no phantom work order")

-- Unpriced inputs can be physically available. They still have unknown
-- replacement value and must never make a recipe look free.
W.saveCheck(linen,{})
W.saveCheck(bolt,{})
bags[linen],bags[thread]=6,1
shopping,work,prices=plan()
eq(next(shopping),nil,"bag-only inputs cover entire plan")
eq(work[2963],3,"three bag-supported intermediates")
eq(prices[7623].profit,nil,"unknown replacement cost stays unknown")
eq(W.evaluate(robe).cost,nil,"standalone estimate independent of bags")
bags[linen]=4
shopping,work=plan()
eq(work[2963],2,"use available unpriced inputs")
eq(shopping[bolt].count,1,"insufficient bag materials")
bags[linen],bags[thread]=0,0

-- Independent exhaustive oracle for small quantities. Enumerate every
-- possible split between bought and manufactured bolts.
local function purchaseCost(book,n)
    local total = 0
    for i=1,#book,2 do
        local qty=math.min(n,book[i+1])
        total=total+qty*book[i]
        n=n-qty
    end
    if n==0 then return total end
end
local function supply()
    local level,book = 0,{}
    for i=1,math.random(0,4) do
        level=level+math.random(1,70)
        book[#book+1]=level
        book[#book+1]=math.random(1,9)
    end
    return book
end
math.randomseed(8741)
for attempt=1,400 do
    local fabric,rolls = supply(),supply()
    local n = math.random(1,6)
    W.saveCheck(linen,fabric)
    W.saveCheck(bolt,rolls)
    W.db.plan={[7623]=n}
    local best
    for crafted=0,n*3 do
        local raw = purchaseCost(fabric,crafted*2)
        local finished = purchaseCost(rolls,n*3-crafted)
        if raw and finished then
            best=math.min(best or math.huge,raw+finished+10*n)
        end
    end
    local buy,_,result = plan()
    local cost=result[7623].cost
    assert(not best and not cost or best and cost and math.abs(cost*n-best)<0.00001,"price mismatch "..attempt)
    if best then
        local bill=0
        for _,entry in pairs(buy) do bill=bill+entry.route.total end
        assert(bill==best,"shopping mismatch "..attempt)
    end
end
-- Price shared stock across queue rows in display order and show profit
-- per output. A second recipe cannot consume the first cheap herb again.
local frost=W.byID[17575]
W.db.known[17575]=true
W.db.plan={[17574]=1,[17575]=1}
for _,r in ipairs({potion,frost}) do
    W.saveCheck(r.item,{5000,5})
    for _,mat in ipairs(r.mats) do
        if mat[1]~=herb and not W.vendorPrice(mat[1]) then W.saveCheck(mat[1],{100,10}) end
    end
end
W.saveCheck(herb,{200,1,1000,6})
shopping,work,prices=plan()
eq(prices[17574].inputs[herb].price,200,"first row reserves first level")
eq(prices[17575].inputs[herb].price,1000,"second row pays second level")
eq(shopping[herb].route.price,600,"aggregate price")
eq(W.evaluate(frost).inputs[herb].price,200,"standalone comparison intact")
W.db.plan={[17574]=2}
shopping,work,prices=plan()
eq(prices[17574].cost,1200,"average unit cost for two crafts")
eq(prices[17574].profit,3550,"unit margin after cut")
bags[herb]=1
shopping,work,prices=plan()
eq(shopping[herb].count,1,"bag reduces shopping quantity")
eq(prices[17574].profit,3550,"bag does not change replacement value")
bags[herb]=0
command("plan")
local profit=find("Profit  "..W.ui.priceColor(7100),"label")
eq(profit:IsVisible(),true,"plan margin rendered")
local queueIcon=profit.parent.iconButton
queueIcon.scripts.OnEnter(queueIcon)
click("+")
eq(W.db.plan[17574],3,"plan increment")
local _,_,_,batch=W.plan(true)
eq(find("Profit  "..W.ui.priceColor(batch[17574].totalProfit),"label"):IsVisible(),true,"total recalculated")
command("Greater Fire Protection Potion")
local filter="Known & profitable"
eq(W.matches(potion,filter),true,"known and profitable")
W.db.known[potion.id]=nil
eq(W.matches(potion,filter),false,"unknown excluded")
W.db.known[potion.id]=true

-- Gathering describes the currently missing units and related ingredients.
W.saveCheck(herb,{100,1,400,2})
eq(W.gatherSavings(herb,W.forAmount(herb,1)),100,"single herb avoided cost")
eq(W.gatherSavings(herb,W.forAmount(herb,3)),300,"average for the missing quantity")
eq(W.gatherSavings(herb,W.forAmount(herb,15)),nil,"insufficient supply")
eq(W.gatherSavings(8925,W.cost(8925)),nil,"no gathering estimate for purchased vials")
W.saveCheck(herb,{})
eq(W.gatherSavings(herb,W.cost(herb)),nil,"unknown price")
local matches = W.findSources(potion,herb)
eq(matches[1].also,W.itemName(fire),"another needed reagent nearby")
eq(matches[1].matches,1,"one other reagent")
local shoppingMatches=W.findSources(nil,herb,{{item=herb},{item=fire},{item=fire}})
eq(shoppingMatches[1].matches,1,"deduplicate overlapping ingredients")
eq(shoppingMatches[1].map,matches[1].map,"plan and recipe align")
local onlyHerb = W.findSources(nil,herb,{{item=herb}})
eq(onlyHerb[1].matches,0,"filled requirements excluded")
eq(onlyHerb[1].map,W.spots[herb][1].map,"original order breaks ties")

-- Quantities with spare intermediate yields must not produce a per-unit loop.
for _,r in ipairs(W.recipes) do W.db.known[r.id]=true end
local raw={}
for id in pairs(W.names) do if not W.byProduct[id] then raw[id]=1 end end
W.saveSnapshot(raw,{},0)
W.db.plan={[1317959]=9999}
shopping,work,prices=plan()
eq(prices[1317959].cost~=nil,true,"large nested production order")
print("Passed "..checks.." planning and UI assertions plus 400 exhaustive price comparisons.")

-- Compare one minimum unit buyout with one unit's share of all inputs.
local W=dofile("tests/client.lua")
local hide=W.byID[19047]
W.db.known[hide.id]=true
local function quote(ask,salt)
    W.saveBrowseSnapshot({[15407]=ask,[15409]=salt,[8171]=500},3)
    return W.evaluate(hide)
end
local v=quote(120000,210000)
assert(v.sell==120000 and v.net==114000 and v.fee==6000)
assert(v.yield==2 and v.materialCost==210500 and v.cost==105250)
assert(v.profit==8750 and v.totalProfit==17500 and W.matches(hide,"Profitable"))
W.show(nil,hide.name)
local row=find(hide.name,"label").parent
assert(row.output:IsVisible() and row.output:GetText()=="2×")
assert(find("Add to plan","Button").parent.name:GetText()=="×2  Cured Rugged Hide")
assert(find("Add to plan","Button").parent.status:GetText():find("1 craft makes 2",1,true))
assert(v.totalSell==240000 and v.totalNet==228000 and v.units==2)
assert(row.sell:GetText()=="240000c" and row.cost:GetText()=="210500c")
assert(row.profit:GetText()==W.ui.priceColor(17500))
assert(find("Profit per craft  "..W.ui.priceColor(17500),"label") and find("After fees  228000c","label"))
assert(find("AH each  120000c       Cost each  105250c       Profit each  "..W.ui.priceColor(8750),"label"))
W.db.plan={[hide.id]=3}
bags[15409]=2
local _,_,_,estimates=W.plan(true)
local plan=estimates[hide.id]
assert(plan.crafts==3 and plan.materialCost==631500 and plan.cost==105250)
assert(plan.profit==8750 and plan.totalProfit==52500,"six sales, replace all three salts")
W.setTab(2)
local queued=find(hide.name,"label").parent
assert(queued.amount:GetText()=="3" and queued.output:GetText()=="Makes 6")
assert(queued.ask:GetText()=="Sale  720000c" and queued.state:GetText()=="Profit  "..W.ui.priceColor(52500))
queued:click()
assert(find("Materials  631500c","label"))
W.changePlan(hide.id,-2)
assert(queued.amount:GetText()=="1" and queued.output:GetText()=="Makes 2")
assert(find("Materials  210500c","label") and queued.ask:GetText()=="Sale  240000c")
assert(materialButton(15409).entry.goal==1,"one craft still consumes only one salt")
local loss=quote(110000,210000)
assert(loss.profit==-750 and loss.totalProfit==-1500 and not W.matches(hide,"Profitable"))
local zero=quote(120000,227500)
assert(zero.profit==0 and zero.totalProfit==0 and not W.matches(hide,"Profitable"))
local unknown=quote(120000,nil)
assert(not unknown.cost and not unknown.materialCost and not unknown.totalProfit and not W.matches(hide,"Profitable"))
assert(unknown.totalSell==240000 and unknown.totalNet==228000)
local noSale=quote(nil,210000)
assert(noSale.materialCost==210500 and not noSale.totalProfit and not noSale.totalSell and not noSale.totalNet)
-- A verified character-specific output must also change the display.
W.db.yields[hide.id]=1
local single=quote(120000,210000)
assert(single.cost==210500 and single.profit==-96500 and not W.matches(hide,"Profitable"))
W.refresh()
assert(not queued.output:IsVisible(),"the plan must discard the old yield")
W.setTab(1)
assert(not find(hide.name,"label").parent.output:IsVisible(),"clear the old recipe multiplier")
assert(find("Add to plan","Button").parent.name:GetText()==hide.name,"refresh the title beside the item icon")
-- A lower unit price can win all three per-craft rankings.
W.db.yields[hide.id]=nil
local other=W.byID[7151]
local prices={[15407]=120000,[15409]=210000,[8171]=500,[other.item]=158000}
for _,mat in ipairs(other.mats) do prices[mat[1]]=1 end
prices[4234]=math.floor(140000/8)
W.saveBrowseSnapshot(prices,8)
local a,b=W.evaluate(hide),W.evaluate(other)
assert(a.sell<b.sell and a.totalSell>b.totalSell)
assert(a.cost<b.cost and a.materialCost>b.materialCost)
assert(a.profit<b.profit and a.totalProfit>b.totalProfit)
W.db.known[other.id]=true
W.db.job,W.db.filter,W.db.byCategory="Leatherworking","Learned",false
W.db.studied.Leatherworking=true
find(hide.name,"EditBox"):SetText("")
W.refresh()
local first=find(hide.name,"label").parent.parent.rows[1]
assert(first.entry.recipe==hide,"default sort is total profit")
for _,field in ipairs({"Sale / craft","Cost / craft","Profit / craft"}) do
    local header=find(field,"label").parent
    header:click()
    assert(first.entry.recipe==hide,field)
    header:click()
    assert(first.entry.recipe==other,field)
end
print("Passed Cured Rugged Hide unit, craft, plan, break-even and missing-price checks.")

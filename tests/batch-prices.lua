-- Use real Small Blue Rocket 26416 and Small Green Rocket 26417, each 5 output.
local W=dofile("tests/client.lua")
local powder,leather,scroll=4364,2319,21724
local r,g=W.byID[26416],W.byID[26417]
local function close(a,b,key)
    assert(a and math.abs(a-b)<1e-8,(key or "").." got "..tostring(a).." expected "..b)
end
W.db.studied.Engineering=true
W.saveBrowseSnapshot({[r.item]=101,[powder]=200,[leather]=271,[scroll]=90},4)
local v=W.evaluate(r)
assert(v.yield==5 and v.units==5 and v.totalSell==505 and v.fee==5 and v.totalNet==480)
assert(v.materialCost==471 and v.totalProfit==9)
close(v.profit,1.8)
W.show(nil,r.name)
local right=find("Add to plan","Button").parent
local payback=right.payback:GetText()
assert(right.name:GetText()=="×5  "..r.name)
assert(payback=="Scroll pays back in 10 crafts","10 crafts at 9 copper repay a 90 copper recipe.")
W.saveCheck(powder,{1003/5,5})
W.saveCheck(scroll,{84,1})
W.refresh()
assert(right.payback:GetText()==payback,"ten crafts at 8.4 copper repay 84 copper")
local quantity=3
W.db.plan={[r.id]=quantity}
W.db.known[r.id]=true
W.saveCheck(powder,{200,1,230,2,250,20})
W.saveCheck(leather,{271,2,283,1,301,20})
bags[powder],bags[leather]=2,1
local function lookup(rows,id)
    for _,row in ipairs(rows) do if row.item==id then return row end end
end
local function plan()
    local _,shopping,parts,estimates,targets=W.plan(true)
    assert(#parts==0)
    local a,b=estimates[r.id],estimates[g.id]
    return a,b,shopping,targets
end
local a,b,shopping,targets=plan()
assert(a.units==15 and a.crafts==3)
assert(a.totalSell==1515 and a.totalNet==1440)
assert(a.materialCost==200+230*2+271*2+283)
assert(a.totalProfit==-45)
assert(a.cost==99 and a.profit==-3)
assert(lookup(shopping,powder).count==1 and lookup(shopping,powder).route.total==200)
assert(lookup(shopping,leather).count==2 and lookup(shopping,leather).route.total==542)
assert(lookup(targets,powder).goal==3 and lookup(targets,leather).goal==3)
assert(W.evaluate(r).totalProfit==9)
W.setTab(2)
local row=find(r.name,"label").parent
assert(row.output:GetText()=="Makes 15" and row.ask:GetText()=="Sale  1515c")
assert(row.state:GetText()=="Profit  "..W.ui.priceColor(-45))
row:click()
assert(find("Materials  1485c","label"))
bags[powder],bags[leather]=3,3
send("BAG_UPDATE_DELAYED")
advance(.35)
assert(find("Materials  1485c","label"))
a,b,shopping,targets=plan()
assert(#shopping==0 and a.materialCost==1485 and a.totalProfit==-45)
W.saveCheck(g.item,{150,20})
W.db.plan[g.id]=2
W.db.known[g.id]=true
a,b,shopping,targets=plan()
assert(a.materialCost==1485 and b.materialCost==1102)
assert(b.totalSell==1500 and b.totalNet==1430 and b.totalProfit==328)
assert(lookup(shopping,powder).count==2 and lookup(shopping,powder).route.total==430)
assert(lookup(shopping,leather).count==2 and lookup(shopping,leather).route.total==542)
W.db.plan={[r.id]=9999}
W.saveBrowseSnapshot({[r.item]=99999999,[powder]=200,[leather]=271,[scroll]=90},4)
a=plan()
assert(a.units==49995 and a.totalSell==49995*99999999 and a.materialCost==9999*471)
assert(a.totalNet==95000000*49995 and a.totalProfit==a.totalNet-a.materialCost)
W.refresh()
assert(row.output:GetText()=="Makes 49995")
print("Five-yield depth, bags, adjacent queue, detail and large quantity assertions passed.")

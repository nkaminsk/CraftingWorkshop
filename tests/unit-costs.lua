-- Pricing and tab transitions through the native widget handlers.
local W=dofile("tests/client.lua")
local assertions=0
local function equal(actual,expected,label)
    assert(actual==expected,label.." (got "..tostring(actual)..", expected "..tostring(expected)..")")
    assertions=assertions+1
end
local function near(actual,expected,label)
    equal(math.abs(actual-expected)<1e-8,true,label)
end
local function priceRow(id,units,cost,source)
    local row=materialButton(id)
    equal(row.count:GetText(),tostring(units),"missing units of "..W.itemName(id))
    equal(row.price:GetText(),W.money(cost),"cost of "..W.itemName(id))
    equal(row.source:GetText(),source,"source for "..W.itemName(id))
    row.iconButton.scripts.OnEnter(row.iconButton)
end
local herb,fire,vial=13463,7068,8925
local potion, sages = W.byID[17574], W.byID[1250787]
local command = SlashCmdList.CRAFTINGWORKSHOP
W.saveCheck(fire,{16000,1,21000,2},10000,1)
W.saveCheck(herb,{4000,2})
W.saveCheck(vial,{900,3})
W.saveCheck(potion.item,{32000,8})
W.saveCheck(potion.scroll,{},500,1)
W.db.known[potion.id]=true
W.db.plan={[17574]=2}
command("plan")
priceRow(fire,2,18500,"AH average")
priceRow(herb,2,4000,"Item check")
priceRow(vial,2,500,"Vendor")
equal(W.price(fire),10000,"own ask visible as market price")
equal(W.cost(fire).price,16000,"available price excludes own ask")
bags[fire]=1
send("BAG_UPDATE_DELAYED")
advance(.3)
priceRow(fire,1,16000,"Item check")
bags[fire]=0
W.changePlan(potion.id,1)
priceRow(herb,3,nil,"Check supply")
command("Greater Fire Protection Potion")
equal(W.evaluate(potion).cost,20500,"independent one-craft price")
equal(W.evaluate(potion).profit,9900,"independent one-craft margin")
equal(W.cost(potion.scroll).price,nil,"owner-only scroll unavailable")

-- A 301c lot for a three-herb craft must consume 301c, not 300c.
-- 1053c less 52c fees pays exactly 1001c. Previously reported +1c.
send("AUCTION_HOUSE_SHOW")
auctionRows={{herb,3,301},{herb,3,302},{13464,2,200},{sages.item,1,1053},{6359,2,101}}
W.scan()
send("REPLICATE_ITEM_LIST_UPDATE")
local quote=W.evaluate(sages)
near(W.price(herb),301/3,"fractional full scan")
near(quote.roi,0,"break-even return on cost")
near(quote.inputs[herb].total,301,"whole lot in recipe")
near(quote.cost,1001,"recipe cost")
equal(quote.profit,0,"break-even remains zero")
equal(quote.breakEven,1053,"lowest viable buyout")
equal(W.matches(sages,"Profitable"),false,"break-even excluded")
equal(W.evaluate(W.byID[7837]).inputs[6359].total,101,"odd total split over two units")
equal(#W.market.books[herb],4,"separate almost identical levels")
near(W.forAmount(herb,6).total,603,"both price levels")
equal(W.money(.4,true),"+<1c","small gain")
equal(W.money(-.4,true),"-<1c","small loss")
equal(W.money(0,true),"0c","exactly zero")

-- An intermediate made from one cheap bar, then bought at a vendor.
W.db.known[1245287]=true
W.saveCheck(2840,{50,1,400,9})
local route=W.forAmount(6217,3)
equal(route.origin,"Vendor + craft","do not attribute vendors to the AH")
equal(route.covered,0,"no auction purchases")
equal(route.craftUnits,1,"one crafted rod")
equal(route.vendorUnits,2,"two vendor rods")
equal(route.total,298,"mixed price")
W.saveCheck(6217,{60,1})
route=W.forAmount(6217,3)
equal(route.origin,"Mixed supply","all three sources")
equal(route.total,234,"one craft, one auction, one vendor")

print("Passed "..assertions.." unit price, bag and precision assertions.")

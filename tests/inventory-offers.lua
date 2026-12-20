local W=dofile("tests/client.lua")
local bank,reads={},{}
function C_Item.GetItemCount(id,includeBank)
    if not includeBank then return bags[id] or 0 end
    reads[id]=(reads[id] or 0)+1
    if bank[id]==false then error("bank unavailable") end
    return (bags[id] or 0)+(bank[id] or 0)
end
local function offers(filter,search,key)
    W.db.filter=filter
    return W.list(search or "",key or "cash",false)
end
local ready,partial="Bags + bank","Buy missing"
local fire,oil,mana=17574,7837,17580
W.db.known={[fire]=true,[oil]=true,[mana]=true}
W.db.plan={[fire]=4}
W.db.tracker.bagsOnly=true
bags[7068],bank[13463],bags[8925]=1,1,1
bags[6359],bank[6359],bags[3371]=1,1,1
W.saveCheck(13457,{2000,1})
W.saveCheck(13456,{99999,1}) -- unlearned
W.saveCheck(13444,{4000,1})
W.saveCheck(6371,{1101,1})
W.saveCheck(6359,{1800,2})
W.saveCheck(7068,{100,3})
W.saveCheck(13463,{90,1,150,5})
W.saveCheck(13467,{500,3})

-- Each oil cast sells twice, with the cut rounded down per item. A high
-- cash return may still be a loss if we had to replace the fish.
local rows=offers(ready)
assert(#rows==2,"rank learned crafts from the bank and bags, even in bags-only tracker mode")
assert(rows[1].recipe.id==oil and rows[1].offer.cash==2092 and rows[1].offer.spend==0)
assert(rows[1].value.totalProfit==-1512 and rows[2].offer.cash==1900)
assert(reads[13463]==1,"a shared ingredient needs only one bank read per ranking")
assert(W.db.tracker.bagsOnly and W.db.plan[fire]==4 and not W.db.plan[oil])
assert(not W.matches(W.byID[oil],"In bags"),"the existing filter checks carried items only")
assert(#offers(ready,"dreamfoil")==1)
assert(offers(partial)[1].offer.spend==590,"buy one Dreamfoil plus one Icecap")

-- More stock, changed auction levels and reservations must immediately
-- affect checkout, without mutating the replacement quote or saved plan.
bank[13463],bags[13467]=nil,1
rows=offers(partial)
assert(#rows==2 and rows[1].recipe.id==mana and rows[1].offer.spend==240)
assert(rows[1].offer.cash==3560 and rows[2].offer.cash==1810)
assert(rows[1].value.totalProfit==2560)
assert(offers(partial,"","spend")[1].recipe.id==mana)
W.saveCheck(13463,{90,1})
assert(#offers(partial)==1,"one listed herb cannot supply a two-herb shortage")
W.saveCheck(13463,{90},90,true)
assert(#offers(partial)==0,"cannot buy our own listings")
W.saveCheck(13463,{1900,4})
assert(#offers(partial)==0,"no positive cash left after fees")
bank[13463],bags[13467],bags[8925]=2,nil,nil
W.db.reserved[13463]=1
rows=offers(partial)
assert(#rows==2 and rows[1].recipe.id==fire and rows[1].offer.spend==500,"vendor vial")
assert(rows[2].recipe.id==mana and rows[2].offer.spend==2900,"keep reserved Dreamfoil")
bank[13463]=false
rows=offers(partial)
assert(#rows==1 and rows[1].offer.sale[1].item==7068 and rows[1].offer.resale==95,
    "only the Elemental Fire in bags is sellable when bank stock is unknown")
W.saveBrowseSnapshot({[13444]=10000,[13463]=100,[13467]=500,[13457]=4000},4)
rows=offers(partial)
assert(#rows==1 and rows[1].recipe.id==fire and rows[1].offer.estimated,"exclude all-purchase crafts")
advance(86401)
assert(#offers(partial)==1 and offers(partial)[1].recipe.id==fire,"yesterday's scan should still rank crafts")
advance(13*86400)
assert(#offers(partial)==0 and #offers(ready)==0,"expired prices")

-- A learned intermediate using raw materials in the bank counts as
-- owned supply, even without a quote for replacing those materials.
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.job="Engineering"
bags[2589],bags[774],bank[2770]=2,2,5
W.saveCheck(4401,{15000,1})
rows=offers(ready)
assert(#rows==1 and rows[1].offer.cash==14250 and not rows[1].value.totalProfit)
bank[2770]=4
assert(#offers(ready)==0 and #offers(partial)==0,"missing ore has no price")
W.saveCheck(2770,{200,1})
for _,make in ipairs({false,true}) do
    W.db.makeIntermediates=make
    rows=offers(partial)
    assert(#rows==1 and rows[1].offer.spend==200 and rows[1].offer.cash==14050)
end
-- A transmute produces three, but we would spend 2000 to get one
-- Elemental Fire. A 1000 purchase is cheaper for this single potion.
W.db.job="Alchemy"
W.db.makeIntermediates=false
W.db.known={[17574]=true,[25146]=true}
bags,bank={[13463]=1,[8925]=1},{}
W.db.reserved={}
W.saveCheck(13457,{1500,1})
W.saveCheck(7068,{1000,2})
W.saveCheck(7077,{2000,1})
rows=offers(partial)
assert(#rows==1 and rows[1].offer.cash==425,"compare the cost of the whole transmute to buying just one")
local _,items=W.plan(false,{[17574]=1})
assert(#items==1 and items[1].item==7068 and items[1].count==1)
assert(math.abs(W.evaluate(W.byID[17574]).inputs[7068].total-2000/3)<.001,"keep replacement unit value")
W.db.makeIntermediates=true
assert(#offers(partial)==0,"Make my own requires the full transmute")
W.saveCheck(7077,{800,1})
assert(offers(partial)[1].offer.cash==625,"count the price of a whole batch, not one third")

-- A character-specific yield and Blackwater cut both apply before
-- deducting the shopping bill. There is no price for the owned fish.
W.db.neutral=true
W.useMarket()
W.db.known={[oil]=true}
W.db.yields[oil]=3
bags,bank={},{[6359]=2}
W.saveBrowseSnapshot({[6371]=101},1)
rows=offers(partial)
assert(#rows==1 and rows[1].offer.cash==254 and not rows[1].value.totalProfit)
assert(rows[1].offer.spend==4 and rows[1].value.totalSell==303 and rows[1].value.totalNet==258)
assert(not rows[1].offer.advantage and not rows[1].offer.resale,"unknown fish price cannot imply a free input")
W.saveCheck(6359,{149,1})
local tie=offers(partial)[1].offer
assert(tie.resale==254 and tie.advantage==0,"15% fee per fish, no purchase of the vial when selling")
print("Passed one-craft cash rankings, bank stock, nested materials, fees, depth and reserves.")

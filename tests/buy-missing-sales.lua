local W=dofile("tests/client.lua")
local herb,vial,fish=13463,8925,6359
local fire,mana,oil=17574,17580,7837
local bank={[herb]=4}
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
W.db.filter="Buy missing"
W.db.known={[fire]=true,[mana]=true,[oil]=true}
bags[herb],bags[vial],bags[fish]=1,1,1
W.db.reserved[herb]=1
W.saveBrowseSnapshot({[herb]=1000,[vial]=100,[13467]=1000,[7068]=400,
    [13457]=1000,[13444]=1700,[fish]=100,[6371]=800},8)
local function list(search,key,asc)
    return W.list(search or "",key or "cash",asc or false)
end
local rows=list()

-- Each row is an alternative for one recipe, even when both would
-- use Dreamfoil. Rank by what remains after fees and any purchases.
assert(#rows==3 and rows[1].recipe.id==mana and rows[1].sort==1995)
local sale=rows[1].offer.sale
assert(rows[1].offer.saleGross==2100)
assert(#sale==2 and sale[1].item==herb and sale[1].used==2 and sale[1].proceeds==1900)
assert(sale[1].withdraw==1 and sale[1].reserved==1 and sale[2].proceeds==95)
assert(rows[1].offer.cash==615 and rows[1].offer.advantage==-1380)
assert(rows[2].recipe.id==oil and rows[2].sort==1416 and not rows[2].offer.sale)
assert(rows[3].recipe.id==fire and rows[3].sort==1045 and rows[3].offer.sale[1].used==1)
assert(list("greater fire")[1].sort==1045 and list("dreamfoil")[1].recipe.id==mana)
assert(list("","spend")[1].recipe.id==oil and list("","cash",true)[1].recipe.id==fire)
W.db.reserved[herb]=4
assert(list("dreamfoil")[1].offer.sale[1].used==1,"exclude reserved stock")
W.db.reserved[herb]=1
W.saveBrowsePage("Alliance",{[13444]=4000})
rows=list()
assert(rows[1].recipe.id==mana and not rows[1].offer.sale and rows[1].sort==2800)
assert(rows[3].recipe.id==fire and rows[3].offer.sale)
W.saveBrowseSnapshot({[herb]=1000,[13467]=1000,[13444]=1700},3)
rows=list()
assert(#rows==1 and rows[1].recipe.id==mana and rows[1].offer.unpriced==vial and not rows[1].offer.sale,
    "do not guess the winner from a missing resale price")

-- A suggestion can show an ore four steps below the finished product.
W.db.job="Engineering"
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.makeIntermediates=true
bags,bank={[2589]=2,[774]=2,[2770]=4},{}
W.saveBrowseSnapshot({[4401]=100,[2770]=5000,[2589]=5,[774]=5},4)
local nested=list()[1]
assert(nested.recipe.id==3928 and nested.offer.sale[1].item==2770)
assert(#list("copper ore")==1 and #list("2770")==1 and #list("mechanical squirrel")==1,
    "find either the sale item or the recipe using it")
assert(#list("dreamfoil")==0)
print("Passed one-craft comparisons, reagent payouts, sales, stock limits and repricing.")

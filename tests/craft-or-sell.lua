local W=dofile("tests/client.lua")
local bank={}
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
local function quote(id,filter)
    local match,offer=W.matches(W.byID[id],filter)
    assert(match and offer,"missing inventory option for "..id)
    return offer
end
local potion,elixir=3175,1250797
W.db.known={[potion]=true,[elixir]=true}
W.db.shops[8925]={price=450,limited=false}
W.saveBrowseSnapshot({[3387]=11935,[8839]=4134,[8845]=6300,[8925]=459,
    [250348]=23398,[13463]=7346,[8846]=6405},7)
bags={[8839]=1,[8845]=1,[8925]=3,[13463]=4}
bank[8839]=4
local full=quote(potion,"Bags + bank")
-- Two Blindweed net 7856, one Ghost Mushroom 5985, one Crystal Vial 437.
assert(full.cash==11339 and full.resale==14278 and full.advantage==-2939,
    "sell just the used units at auction, including one vial at its AH price")
assert(W.evaluate(W.byID[potion]).totalProfit==-3679,"ordinary replacement profit stays independent")
local partial=quote(elixir,"Buy missing")
assert(partial.cash==15824 and partial.resale==14395 and partial.advantage==1429,
    "deduct the purchase once and sell only two of the four Dreamfoil")
bags[8845]=nil
local short=quote(potion,"Buy missing")
assert(short.spend==6300 and short.resale==8293 and short.advantage==-3254)
W.saveBrowsePage(W.marketKey(),{[3387]=5000})
local loss=quote(potion,"Buy missing")
assert(loss.cash==-1550 and loss.resale==8293 and loss.advantage==-9843,
    "a craft that would cost gold still has a valid alternative sale")
W.saveBrowsePage(W.marketKey(),{[3387]=11935})

-- Only one of the two Blindweed is available after reservations. The
-- second costs the first AH ask, and cannot also be sold as owned stock.
W.db.reserved[8839]=4
bags[8845]=1
local held=quote(potion,"Buy missing")
assert(held.spend==4134 and held.resale==10350 and held.advantage==-3145)
W.saveBrowsePage(W.marketKey(),{[3387]=18000})
assert(quote(potion,"Buy missing").advantage==2616,"live scan pages update the winner")
W.saveBrowseSnapshot({[3387]=18000,[8839]=4134,[8845]=6300},3)
local unknown=quote(potion,"Buy missing")
assert(unknown.cash==12966 and not unknown.resale and not unknown.advantage and unknown.unpriced==8925,
    "a vendor quote cannot substitute for resale proceeds")

-- The remote consumes eight Bronze Bars. One is owned, seven come
-- from four smelts, and a leftover is reused for the gizmo.
local remote=9269
W.db.known={[remote]=true,[3942]=true,[2659]=true}
W.db.makeIntermediates=true
bags,bank={[2841]=1,[2840]=4,[3576]=4,[2592]=1,[814]=2,[818]=1,[774]=1},{}
W.saveBrowseSnapshot({[7506]=3000,[2841]=1000,[2840]=100,[3576]=100,
    [2592]=100,[814]=100,[818]=100,[774]=100},8)
local nested=quote(remote,"Bags + bank")
assert(nested.cash==2850 and nested.resale==2185 and nested.advantage==665,
    "do not sell newly crafted spares as owned materials")
print("Passed craft versus sell for owned stacks, bank, reservations, auction updates and intermediate spares.")

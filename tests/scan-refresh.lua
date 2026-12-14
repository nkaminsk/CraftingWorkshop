-- Keep cached prices across repeated events while reacting to real changes.
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local learned,quantity=true,1
function api.GetBaseProfessionInfo() return {professionID=197} end
function api.GetAllRecipeIDs() return {2963} end
function api.GetRecipeInfo() return {recipeID=2963,learned=learned} end
function api.GetRecipeSchematic(id)
    return sampleSchematic(id,quantity)
end
W.saveCheck(2589,{11,100})
W.saveCheck(2996,{900,100})
assert(W.cost(2996).price==900)

local invalidate,refresh=W.invalidate,W.refresh
local resets,draws=0,0
W.invalidate=function() resets=resets+1 invalidate() end
W.refresh=function() draws=draws+1 refresh() end
local function event(name,expectedResets,expectedDraws,...)
    resets,draws=0,0
    send(name,...)
    advance(.6)
    assert(resets==expectedResets,name.." invalidated prices "..resets.." times")
    assert(draws==expectedDraws,name.." refreshed "..draws.." times")
end
event("TRADE_SKILL_SHOW",1,1)
assert(W.cost(2996).price==22)
event("TRADE_SKILL_LIST_UPDATE",0,1)
quantity=2
event("TRADE_SKILL_DATA_SOURCE_CHANGED",1,1)
assert(W.cost(2996).price==11)
event("TRADE_SKILL_DATA_SOURCE_CHANGED",0,1)
learned=false
event("TRADE_SKILL_LIST_UPDATE",1,1)
assert(W.cost(2996).price==900 and not W.db.yields[2963])
event("TRADE_SKILL_LIST_UPDATE",0,1)
learned=true
-- The learn event restores the catalog estimate. The subsequent scan
-- independently confirms that this recipe still makes two bolts.
event("NEW_RECIPE_LEARNED",2,2,2963)
assert(W.cost(2996).price==11)
event("NEW_RECIPE_LEARNED",0,1,2963)

local offer={price=1500,stackCount=5,numAvailable=-1,isPurchasable=true}
C_MerchantFrame.GetItemInfo=function() return offer end
event("MERCHANT_SHOW",1,1)
assert(W.cost(8925).price==300)
event("MERCHANT_UPDATE",0,0)
mapID=1448
event("MERCHANT_UPDATE",0,1)
assert(W.db.shops[8925].map==1448)
offer.price=2000
event("MERCHANT_UPDATE",1,1)
assert(W.cost(8925).price==400)
offer.numAvailable=0
event("MERCHANT_UPDATE",1,1)
assert(W.vendorPrice(8925)==nil)
event("MERCHANT_UPDATE",0,0)
offer.hasExtendedCost=true
event("MERCHANT_UPDATE",0,1)
assert(W.db.shops[8925].restriction=="Additional cost")
print("Passed price cache checks for profession, recipe, yield, vendor and location changes.")

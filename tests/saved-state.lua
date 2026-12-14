-- Bad records from an interrupted edit or an older addon should not break
-- another profession or leave an impossible quantity in the planner.
local herb,vial=13463,8925
local stamp=1780000000
CraftingWorkshopDB={
    plan={[17574]=3,[17575]="2",[17580]=math.huge,[17571]=0,[17576]=1.5,[6624]=99999},
    reserved={[herb]=3,[vial]=-4},
    markets={Alliance={stamp=stamp,prices={[herb]=275,[vial]="bad",[8171]=123,[8839]=30,[8838]="old"},
                       checked={[vial]="never"},books={[8171]={123,0},[8839]={30,1,40}}},
             Blackwater={stamp=stamp+86400,prices={[herb]=100}}},
}
local W=dofile("tests/client.lua")
assert(W.price(herb)==275 and not W.price(vial))
local function savedDepth(book,owned)
    W.market.prices[7068],W.market.books[7068],W.market.owned[7068]=50,book,owned
    W.prepareMarket()
    W.invalidate()
end
for _,bad in ipairs({{[3]=50,[4]=5},{},{50,1,[7]=80,[8]=2}}) do
    savedDepth(bad)
    assert(not W.forAmount(7068,1000).total,"corrupt price levels cannot supply an unlimited quantity")
end
savedDepth({},2)
assert(W.price(7068)==50 and not W.forAmount(7068,1).total,"keep the ask but exclude our own auctions")
savedDepth(nil)
assert(W.price(7068)==50,"a legacy quote can legitimately have no depth record")
assert(not W.price(8171) and not W.price(8839) and not W.price(8838),"bad or incomplete prices")
assert(W.db.plan[17574]==3 and W.db.plan[6624]==9999)
assert(not W.db.plan[17575] and not W.db.plan[17580] and not W.db.plan[17571] and not W.db.plan[17576])
assert(W.db.reserved[herb]==3 and not W.db.reserved[vial])
W.plan(true)
W.db.neutral=true
W.useMarket()
assert(not W.price(herb),"a future-dated scan can never be fresh")
local unknown={}
issecretvalue=function(value) return value==unknown end
C_Item.GetItemCount=function(id) return unknown end
assert(W.bags(herb)==0 and W.planStock(herb).available==0,"private inventory count leaked into the plan")
CraftingWorkshopDB={known="stale",reserved={},markets={Alliance=false,Blackwater="missing"},plan="broken"}
W.init()
assert(not next(W.db.plan) and not W.price(herb))
W.plan(true)

-- Old characters can have a single seller, a seller directory, or both.
-- A malformed price must never win a comparison or subsidize a craft.
CraftingWorkshopDB={
    shops={[vial]={name="Old seller",price="400"},[herb]=false,[3371]={price=3.5},
           [8838]={price="bad"},[7068]={npc=0/0,price=1},
           [3372]={name="Restricted",restriction="Additional cost"},[18256]={limited=true,price=15}},
    vendorOffers={[vial]={[1]="corrupt",[2]={price=-5},[3]={price=math.huge},
        [4]={name="Valid",npc=4,price=415,map="bad",seen="bad",x=0.5,y=0.5},[5]={removed=true}},
        [herb]="broken",[8171]={[6]={price=0/0}},[8839]={[7]={name={},price=200}}},
}
W.init()
W.saveBrowseSnapshot({[vial]=550,[herb]=275,[7068]=100},3)
assert(W.evaluate(W.byID[17574]).materialCost==415+275+100)
assert(W.vendorPrice(vial)==415 and W.vendorOffers(vial)[5].removed)
assert(not W.db.shops[vial].seen and not W.db.shops[vial].x and not W.db.shops[8838])
assert(not W.vendorOffers(vial)[1] and not W.vendorOffers(vial)[2] and not W.vendorOffers(vial)[3])
assert(not W.vendorOffers(herb) and not W.vendorPrice(8171) and not W.vendorPrice(8839))
assert(W.vendorPrice(3371)==3.5 and not W.vendorPrice(3372) and not W.vendorPrice(18256))
assert(W.db.shops[3372].restriction=="Additional cost" and W.db.shops[18256].limited)
assert(W.vendorSources(vial)[1].seller=="Valid")
print("Verified saved plans, scan prices, restricted counts and merchant records.")

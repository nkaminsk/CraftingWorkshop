-- Price ownership and recipe acquisition from full auction snapshots only.
local W=dofile("tests/client.lua")
local N=0
local function eq(a,b,label)
    assert(a==b,label.." (got "..tostring(a)..", expected "..tostring(b)..")")
    N=N+1
end
local AH=C_AuctionHouse
local fire,herb,vial=7068,13463,8925
local recipe=W.byID[17574]
local command=SlashCmdList.CRAFTINGWORKSHOP
command("Greater Fire Protection Potion")
eq(W.evaluate(recipe).inputs[herb].first,nil,"no fictitious price level before first scan")
eq(find(W.spots[herb][1].method,"label"):IsVisible(),true,"sources before scanning")
send("AUCTION_HOUSE_SHOW")
W.db.studied.Alchemy=true
W.saveCheck(recipe.item,{33000,3})
W.saveCheck(fire,{16100,5})
W.saveCheck(herb,{4100,5})
W.refresh()
local addLine=GameTooltip.AddLine
local function payback()
    local result
    GameTooltip.AddLine=function(_,line)
        if line:find("Scroll pays back",1,true) then result=line end
    end
    local icon=find(recipe.name,"label").parent.iconButton
    icon.scripts.OnEnter(icon)
    GameTooltip.AddLine=addLine
    return result
end
W.saveCheck(recipe.scroll,{100000,1},100,1)
eq(payback(),"Scroll pays back in 10 crafts at this margin.","ignore our cheaper scroll")
W.saveCheck(recipe.scroll,{},100,1)
eq(payback(),nil,"skip owner-only scroll")


-- Replication may omit owner names. Treat only identified sellers as ours.
advance(901)
GetNormalizedRealmName=function() return "MyRealm" end
local full={{herb,3,300,"Alchemist","Alchemist-MyRealm"},
            {herb,5,1000,"Alchemist","Alchemist-Elsewhere"},
            {herb,1,300,nil,nil},{fire,2,200,"Alchemist",nil}}
AH.GetNumReplicateItems=function() return #full end
AH.GetReplicateItemInfo=function(i)
    local row=full[i+1]
    return nil,nil,row[2],1,nil,1,nil,0,0,row[3],0,nil,nil,row[4],row[5],0,row[1],true
end
W.scan()
send("REPLICATE_ITEM_LIST_UPDATE")
eq(W.price(herb),100,"full scan includes own ask")
eq(W.market.owned[herb],3,"match realm when available")
eq(W.market.books[herb][2],5,"same name on other realm")
eq(W.market.books[herb][4],1,"unidentified sellers retained")
eq(W.cost(fire).price,nil,"owner-only full scan")
eq(W.market.itemCount,2,"catalog count includes owner-only items")
W.init()
eq(W.cost(fire).price,nil,"owned flags survive reload")
eq(W.cost(herb).price,200,"market depth survives reload")

-- Automatic market selection commits only when all results have arrived.
local player,npc,present="Alliance","Neutral",true
UnitFactionGroup=function(unit) if unit=="player" then return player end return npc end
UnitExists=function() return present end
local scans=0
AH.ReplicateItems=function() scans=scans+1 end
local function start()
    advance(901)
    local button=AuctionHouseFrame.children[1]
    button.scripts.OnUpdate(button,1)
    button:click()
end
local function finish()
    send("REPLICATE_ITEM_LIST_UPDATE")
    advance(.1)
end
local alliance=W.market
full={{herb,1,700},{fire,1,1200},{recipe.item,1,5000}}
start()
eq(W.market,alliance,"starting neutral scan keeps active prices")
eq(W.cut,5,"do not change fees mid-scan")
finish()
eq(W.cut,15,"neutral fee from auctioneer")
eq(W.price(herb),700,"neutral price")
eq(W.evaluate(recipe).profit,1850,"neutral fee applied")
eq(W.db.markets.Alliance.prices[herb],100,"faction snapshot isolated")
local neutral=W.market
npc="Alliance"
start()
npc="Neutral"
finish()
eq(W.market,neutral,"abort if market identity changes")
eq(W.db.markets.Alliance.prices[herb],100,"no cross-market publication")
npc="Alliance"
start()
send("AUCTION_HOUSE_CLOSED")
finish()
eq(W.market,neutral,"abort keeps previous market selected")
send("AUCTION_HOUSE_SHOW")
full={{herb,1,1900}}
start()
finish()
eq(W.market,alliance,"return to faction")
eq(W.price(herb),1900,"new faction quote")
eq(W.cut,5,"faction rate restored")
eq(W.market.checked[herb],nil,"discard older individual timestamps after full scan")
eq(W.db.markets.Blackwater.prices[herb],700,"neutral price preserved")
local before=scans
present=false
start()
eq(scans,before,"missing NPC cannot be guessed")
present=true
npc=nil
mapID=1447
start()
eq(scans,before,"unknown auctioneer leaves market alone")
for _,map in ipairs({1434,1446,1452}) do
    mapID=map
    start()
    finish()
    eq(W.marketKey(),"Blackwater","factionless auctioneer in neutral zone")
end
player,npc="Horde","Horde"
full={{herb,1,450}}
start()
finish()
eq(W.marketKey(),"Horde","recognize Horde auctioneer")
eq(W.cut,5,"Horde cut")
eq(W.price(herb),450,"Horde quote")
eq(W.db.markets.Alliance.prices[herb],1900,"all markets isolated")
print("Passed "..N.." automatic market, ownership and payback assertions.")

local addon, W = ...
local floor = math.floor
local DAY = 24 * 60 * 60
W.browseSource = "Browse est."

function W.vendorPrice(id)
    local observed = W.db.shops[id]
    if not observed then return W.vendors[id] end
    -- Do not fall through to the catalog price for an observed restriction.
    if not observed.limited and not observed.restriction then return observed.price end
end

-- Legacy saves kept just one offer per item, identified by name and zone.
-- Upgrade that key to an NPC ID the next time the same seller is seen.
local function oldKey(name,zone)
    return (name or "").."|"..(zone or "")
end

function W.vendorOffers(id)
    local offers=W.db.vendorOffers[id]
    local shop=W.db.shops[id]
    if not offers and shop then
        offers={[shop.npc or oldKey(shop.name,shop.zone)]=shop}
        W.db.vendorOffers[id]=offers
    end
    return offers
end

local function rank(offer)
    if offer.restriction or not offer.price then return 0 end
    return offer.limited and 1 or 2
end

local function better(offer,best)
    if not best then return true end
    local a,b=rank(offer),rank(best)
    if a~=b then return a>b end
    if offer.price~=best.price then return (offer.price or math.huge)<(best.price or math.huge) end
    return (offer.npc or math.huge)<(best.npc or math.huge)
end

local function bestOffer(offers)
    local best
    for _,offer in pairs(offers) do
        if not offer.removed and better(offer,best) then best=offer end
    end
    return best
end

local function validID(value)
    return type(value)=="number" and value>0 and value<math.huge and value==floor(value)
end

local function validSeller(shop,now)
    if type(shop)~="table" then return false end
    if shop.removed then return shop.removed==true end
    if (shop.name~=nil and type(shop.name)~="string")
        or (shop.zone~=nil and type(shop.zone)~="string")
        or (shop.restriction~=nil and type(shop.restriction)~="string")
        or (shop.limited~=nil and type(shop.limited)~="boolean")
        or (shop.npc~=nil and not validID(shop.npc)) then return false end
    if type(shop.seen)~="number" or not (shop.seen>0 and shop.seen<=now) then shop.seen=nil end
    if not validID(shop.map) then shop.map=nil end
    if not shop.map or type(shop.x)~="number" or type(shop.y)~="number"
        or not (shop.x>=0 and shop.x<=1 and shop.y>=0 and shop.y<=1) then shop.x,shop.y=nil,nil end
    local price=shop.price
    if type(price)=="number" and price>0 and price<math.huge then return true end
    -- A restriction still rules out buying even if the price is missing.
    shop.price=nil
    return shop.restriction or shop.limited
end

-- The directory is authoritative. Rebuild the chosen seller once per
-- login and import legacy single sellers only where no directory survives.
function W.prepareVendors()
    local db,now=W.db,W.now()
    if type(db.vendorOffers)~="table" then db.vendorOffers={} end
    for id,offers in pairs(db.vendorOffers) do
        if type(offers)=="table" then
            for key,shop in pairs(offers) do
                if not validSeller(shop,now) then offers[key]=nil end
            end
        end
        if type(offers)~="table" or not next(offers) then db.vendorOffers[id]=nil
        else db.shops[id]=bestOffer(offers) end
    end
    for id,shop in pairs(db.shops) do
        if not db.vendorOffers[id] then
            if validSeller(shop,now) and not shop.removed then W.vendorOffers(id)
            else db.shops[id]=nil end
        end
    end
end

local function unfiltered()
    if MerchantFrame and MerchantFrame.selectedTab==2 then return false end
    local disabled=Enum and Enum.GameRule and Enum.GameRule.MerchantFilterDisabled
    if disabled and C_GameRules and C_GameRules.IsGameRuleActive
        and C_GameRules.IsGameRuleActive(disabled) then return true end
    if GetMerchantFilter then
        return LE_LOOT_FILTER_ALL~=nil and GetMerchantFilter()==LE_LOOT_FILTER_ALL
    end
    return not (MerchantFrame and MerchantFrame.FilterDropdown)
end

local function merchantID()
    local guid=UnitGUID and UnitGUID("npc")
    if issecretvalue and issecretvalue(guid) then return end
    if type(guid)~="string" then return end
    local kind,id=guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind=="Creature" or kind=="Vehicle" then return tonumber(id) end
end

local function readOffer(info)
    if type(info)~="table" or type(info.stackCount)~="number" or info.stackCount<=0
        or type(info.numAvailable)~="number" or info.numAvailable< -1
        or type(info.price)~="number" or type(info.isPurchasable)~="boolean" then return end
    local restriction
    if info.hasExtendedCost then restriction="Additional cost"
    elseif info.numAvailable==0 then restriction="Out of stock"
    elseif not info.isPurchasable then restriction="Unavailable"
    elseif info.price<=0 then return end
    local offer={available=info.numAvailable,limited=info.numAvailable~=-1,restriction=restriction}
    if not restriction then offer.price=info.price/info.stackCount end
    return offer
end

-- Stage one read before changing any saved prices. Even an unrelated
-- missing slot makes this snapshot unsuitable for retiring an old seller.
local function readMerchant()
    local npc=merchantID()
    if UnitGUID and not npc then return end
    local name,zone=UnitName("npc"),GetZoneText()
    local count=GetMerchantNumItems()
    if not name or not zone or not count or count<1 then return end
    local legacy=oldKey(name,zone)
    local complete=npc and unfiltered()
    local map=C_Map.GetBestMapForUnit("player")
    -- GetPlayerMapPosition only accepts the player or a party member.
    local pos=map and C_Map.GetPlayerMapPosition(map,"player")
    local x,y
    if pos then
        x,y=pos:GetXY()
        if not (x and y and x>=0 and x<=1 and y>=0 and y<=1 and x+y>0) then x,y=nil,nil end
    end
    local items={}
    for i=1,count do
        local id=GetMerchantItemID(i)
        local offer=readOffer(C_MerchantFrame.GetItemInfo(i))
        if not offer or type(id)~="number" or id<=0 then complete=false
        elseif W.names[id] and better(offer,items[id]) then
            offer.name,offer.zone,offer.map,offer.x,offer.y=name,zone,map,x,y
            items[id]=offer
        end
    end
    if npc~=merchantID() or count~=GetMerchantNumItems() or name~=UnitName("npc") then return end
    if complete and unfiltered() then
        local function missing(id)
            if not items[id] then items[id]={removed=true} end
        end
        for id,offers in pairs(W.db.vendorOffers) do
            if offers[npc] or offers[legacy] then missing(id) end
        end
        local catalog=W.supplyVendors and W.supplyVendors[npc]
        if catalog then
            for id in pairs(catalog.items) do
                if W.names[id] then missing(id) end
            end
        end
    end
    return items,npc,legacy
end

-- A timestamp update alone does not need to redraw the Workshop.
local offerFields={"name","zone","map","x","y","price","available","limited","restriction","removed","build"}
local function sameOffer(a,b)
    for _,field in ipairs(offerFields) do
        if a[field]~=b[field] then return false end
    end
    return true
end

local function updateOffer(id,shop,key,legacy)
    local offers=W.vendorOffers(id) or {}
    local previous=offers[key]
    if previous and not shop.x and shop.map and previous.map==shop.map and previous.zone==shop.zone then
        shop.x,shop.y=previous.x,previous.y
    end
    local oldPrice=W.vendorPrice(id)
    if shop.npc then offers[legacy]=nil end
    offers[key]=shop
    W.db.vendorOffers[id]=offers
    W.db.shops[id]=bestOffer(offers)
    if previous and sameOffer(previous,shop) then return end
    return true,W.vendorPrice(id)~=oldPrice
end

function W.scanVendor()
    local ok,items,npc,legacy=pcall(readMerchant)
    if not ok or not items then return end
    local build=GetBuildInfo and select(2,GetBuildInfo())
    local now=W.now()
    local changed,pricesChanged=false,false
    for id,offer in pairs(items) do
        offer.npc,offer.seen,offer.build=npc,now,build
        local saved,reprice=updateOffer(id,offer,npc or legacy,legacy)
        changed,pricesChanged=changed or saved,pricesChanged or reprice
    end
    if pricesChanged then W.invalidate() end
    if changed then
        W.vendorRevision=(W.vendorRevision or 0)+1
        W.refresh()
    end
end

-- Validate saved price levels once when loading a market. A broken pair
-- must not turn a limited offer into unlimited supply.
local function validBook(book,owned)
    if type(book)~="table" or #book%2~=0 then return false end
    -- Lua's length operator can stop at the first hole. Never treat a
    -- sparse table as a complete book, or an empty one as unlimited stock.
    local size=#book
    for key in pairs(book) do
        if type(key)~="number" or key<1 or key>size or key~=floor(key) then return false end
    end
    if size==0 then
        return type(owned)=="number" and owned>0 and owned<math.huge and owned==floor(owned)
    end
    local previous=0
    for i=1,size,2 do
        local price,count=book[i],book[i+1]
        if type(price)~="number" or not (price>previous and price<math.huge)
            or type(count)~="number" or count<1 or count>=math.huge or count~=floor(count) then return false end
        previous=price
    end
    return true
end

function W.prepareMarket()
    local market=W.market
    for _, key in ipairs({"prices","books","checked","partial","owned"}) do
        if type(market[key])~="table" then market[key]={} end
    end
    local now=W.now()
    local function validTime(stamp)
        return type(stamp)=="number" and stamp>0 and stamp<=now
    end
    if not validTime(market.stamp) then market.stamp=nil end
    for _,dates in ipairs({market.checked,market.partial}) do
        for id,stamp in pairs(dates) do
            if not validTime(stamp) then dates[id],market.prices[id]=nil,nil end
        end
    end
    for id,price in pairs(market.prices) do
        local book=market.books[id]
        if type(price)~="number" or not (price>0 and price<math.huge)
            or (book~=nil and not validBook(book,market.owned[id])) then
            market.prices[id],market.books[id],market.partial[id]=nil,nil,nil
        end
    end
    W.importLastScan(market,now)
end

local function saveSnapshot(prices, count, details)
    local market = W.market
    market.prices,market.checked,market.partial=prices,{},{}
    market.books = details.books or {}
    market.owned = details.owned or {}
    market.shared = details.shared or nil
    market.browse = details.browse
    market.stamp, market.itemCount = W.now(), count
    W.recordScan(prices,market.stamp)
    W.invalidate()
end

function W.saveSnapshot(prices, books, count, owned, shared)
    saveSnapshot(prices, count, {books=books,owned=owned,shared=shared})
end

-- A completed browse gives the lowest unit ask. Total listed quantity
-- says nothing about the quantity at that price or who is selling it.
function W.saveBrowseSnapshot(prices, count)
    saveSnapshot(prices, count, {browse=true})
end

-- A page describes only the items it contains. Replace the previous
-- scan's ask even when it was lower, then use the minimum within this
-- scan. A browse summary cannot confirm prior supply or ownership.
function W.saveBrowsePage(house,prices)
    if W.marketKey()~=house then
        W.db.neutral=house=="Blackwater"
        W.useMarket(house)
    end
    local market,now=W.market,W.now()
    for id,price in pairs(prices) do
        market.prices[id],market.partial[id]=price,now
        market.books[id],market.owned[id],market.checked[id]=nil,nil,nil
    end
    W.invalidate(prices)
end

local function ageWarning(age)
    if age<DAY or age>=W.scanWindow then return end
    local elapsed=age<2*DAY and floor(age/3600).."h" or floor(age/DAY).."d "..floor(age%DAY/3600).."h"
    return "|cffffbf66"..elapsed.." old|r"
end

function W.priceStatus(compact)
    local now=W.now()
    local stamp = W.lastPartial or W.lastCheck or W.market.stamp
    if stamp and now-stamp<W.scanWindow then
        local age = math.max(0,now-stamp)
        local oldest=W.oldestScan and ageWarning(now-W.oldestScan)
        if oldest then
            local source=W.lastPartial and "Partial scan" or "Saved estimates"
            if W.lastPartial or W.lastCheck then oldest="up to "..oldest end
            local provider=W.canUseAuctionator() and "  ·  Auctionator" or ""
            return source.."  ·  "..oldest..provider
        end
        local elapsed = age<60 and "just now" or floor(age/60).." min ago"
        if age>=3600 then elapsed=floor(age/3600).." hr ago" end
        local source = W.market.shared and "Shared scan" or "Full scan"
        if W.lastPartial then source="Partial scan"
        elseif W.lastCheck then source = "Last check"
        elseif W.market.browse then source = compact and W.browseSource or "Browse estimates" end
        return "Saved prices  ·  "..source.." "..elapsed
    end
    local hint=compact and "/cwork scan" or W.scanHint()
    if W.canUseAuctionator() then return "Auctionator fallback  ·  "..hint end
    return (stamp and "Prices expired" or "No scan yet").."  ·  "..hint
end

function W.auctionatorAPI()
    if type(Auctionator) ~= "table" or type(Auctionator.API) ~= "table" then return end
    local api = Auctionator.API.v1
    if type(api) == "table" and type(api.GetAuctionPriceByItemID) == "function" then return api end
end

function W.canUseAuctionator()
    return not W.db.neutral and W.db.useAuctionator ~= false and W.auctionatorAPI() ~= nil
end

function W.auctionatorPrice(id)
    if not W.canUseAuctionator() then return end
    -- W.cachedPrice keeps both hits and misses until the next invalidation.
    if not W.fallbackReadAt then W.fallbackReadAt=W.now() end
    local ok, amount = pcall(W.auctionatorAPI().GetAuctionPriceByItemID,addon,id)
    if ok and type(amount)=="number" and amount>=1 and amount<=100000000000 then
        return floor(amount+0.5)
    end
end

function W.quoteTime(id)
    return W.market.partial[id] or W.market.checked[id] or W.market.stamp
end

function W.quoteAge(id,source)
    if source=="Auctionator" then return end
    local stamp=W.quoteTime(id)
    if stamp then return ageWarning(W.now()-stamp) end
end

-- A change to ore affects bars and everything made with those bars.
-- Visit each product once, including cycles in alchemy transmutes.
local function unaffectedValues(changed)
    local affected,keep={},{}
    local function visit(id)
        if affected[id] then return end
        affected[id]=true
        local uses=W.byReagent[id]
        if uses then for _,output in ipairs(uses) do visit(output) end end
    end
    for id in pairs(changed) do
        W.quotes[id]=nil
        visit(id)
    end
    for id,value in pairs(W.values) do
        local recipe=W.byID[id]
        if recipe and not affected[recipe.item] then keep[id]=value end
    end
    return keep
end

function W.invalidate(changed)
    local now = W.now()
    if changed and now<W.nextExpiry then
        W.values=unaffectedValues(changed)
    else
        W.quotes,W.values,W.ingredientOrders={},{},{}
        W.fallbackReadAt=nil
    end
    W.costs,W.batchValues={},{}
    -- Refresh labels and provider priority after a day, then retire the
    -- estimate with its scan. Each partial page keeps its own timestamp.
    W.scanExpiry,W.oldestScan=nil,nil
    local function track(stamp,window)
        if not stamp or stamp+window<=now then return false end
        local deadline=stamp+DAY>now and stamp+DAY or stamp+window
        W.scanExpiry=math.min(W.scanExpiry or math.huge,deadline)
        if window==W.scanWindow then W.oldestScan=math.min(W.oldestScan or stamp,stamp) end
        return true
    end
    track(W.market.stamp,W.scanWindow)
    local function latest(dates,window)
        local newest
        for _,stamp in pairs(dates) do
            if track(stamp,window) and (not newest or stamp>newest) then newest=stamp end
        end
        return newest
    end
    W.lastCheck=latest(W.market.checked,DAY)
    W.lastPartial=latest(W.market.partial,W.scanWindow)
    W.nextExpiry=W.scanExpiry or now+DAY
end

function W.expireQuotes()
    if W.now() >= W.nextExpiry then W.invalidate() return true end
    return false
end

-- Gathering includes page updates, even after expiry. External quotes
-- and older individual checks are not part of scan history.
function W.lastScanAsk(id)
    local partial=W.market.partial[id]
    local now=W.now()
    if not id and next(W.market.partial) then
        if not W.lastPartial then return nil,"14d+ · Reference only" end
        if now-W.lastPartial>=DAY then return nil,"Partial scan (over 24h)" end
        return nil,"Partial scan"
    end
    local stamp=partial or W.market.stamp
    if not stamp then return nil,"No AH scan" end
    local price=not W.market.checked[id] and W.market.prices[id] or nil
    if now-stamp>=W.scanWindow then return price,"14d+ · Reference only",stamp end
    if partial or W.market.browse then
        return price,now-stamp>=DAY and "Browse est. (over 24h)" or "Browse estimate",stamp
    end
    return price,now-stamp>=DAY and "Last scan (over 24h)" or "Last AH scan",stamp
end

function W.nativeQuote(id)
    local stamp = W.quoteTime(id)
    if not stamp then return nil, "No scan" end
    local age=W.now()-stamp
    if age>=W.scanWindow or (age>=DAY and W.market.checked[id]) then return nil,"Expired" end
    local price = W.market.prices[id]
    if not price then return nil, "No buyout", age<DAY end
    if W.market.partial[id] then return price,W.browseSource,age<DAY end
    if W.market.checked[id] then return price, "Item check", true end
    return price, W.market.browse and W.browseSource or "AH scan", age<DAY
end

local function quote(id)
    local native, source, fresh = W.nativeQuote(id)
    -- A fresh, complete empty result wins over a stale external listing.
    if fresh then return native, source end
    local fallback = W.auctionatorPrice(id)
    if fallback then return fallback, "Auctionator" end
    -- A missing external quote must not erase a usable saved ask.
    return native, source
end

function W.cachedPrice(id)
    local entry = W.quotes[id]
    if not entry then
        local price, source = quote(id)
        entry = {price=price, source=source}
        W.quotes[id] = entry
    end
    return entry.price, entry.source
end

function W.price(id)
    W.expireQuotes()
    return W.cachedPrice(id)
end

function W.quoteLabel(id,source)
    if source=="Auctionator" then return "Auctionator · fallback" end
    if source==W.browseSource then source="Browse estimate" end
    if source=="AH scan" and W.market.shared then source="Shared scan" end
    local stamp = W.quoteTime(id)
    if not stamp then return source end
    return source.." · "..(ageWarning(W.now()-stamp) or date("%b %d, %H:%M",stamp))
end

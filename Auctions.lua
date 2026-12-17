local _, W = ...
local floor = math.floor
local COOLDOWN, TIMEOUT = 15 * 60, 45
local LEVELS, CHUNK, SHARED_CHUNK = 4, 800, 400
local session,button,active = false,nil,nil
local observedAPI,requesting,earlyRequest,lastFailure
local readyAt=0
local browseAPI,sendingBrowse,finishedUntil=nil,false,0
local otherBrowses,otherDeadline=0,0
local PAGE_DELAY=0.8

function W.busy() return active~=nil end

local function remaining(stamp,now)
    -- Tolerate a small clock rollback without trusting a corrupt future date.
    if type(stamp)~="number" or stamp~=stamp or stamp>now+COOLDOWN then return 0 end
    return math.max(0, COOLDOWN-math.max(0,now-stamp))
end

function W.fullCooldown()
    -- Server timestamps survive reloads but have only whole-second precision.
    return math.max(remaining(CraftingWorkshopScanDB.lastScan,W.now()),readyAt-GetTime())
end

local function reserveCooldown(started)
    CraftingWorkshopScanDB.lastScan=started
    readyAt=GetTime()+COOLDOWN
end

function W.initScanCooldown(db)
    if type(CraftingWorkshopScanDB)~="table" then CraftingWorkshopScanDB={} end
    -- Migrate a recent per-character request from 0.5 to the account.
    local now = W.now()
    if remaining(db.requested,now)>remaining(CraftingWorkshopScanDB.lastScan,now) then
        CraftingWorkshopScanDB.lastScan=db.requested
    end
    db.requested=nil
end

local function canRead(api)
    return api and type(api.ReplicateItems)=="function" and type(api.GetNumReplicateItems)=="function"
        and type(api.GetReplicateItemInfo)=="function"
end

-- Forever can expose ReplicateItems without ever replying to it. Prefer
-- the paged browse API for a player-requested price scan on this client.
local function canBrowse(api)
    return api and type(api.SendBrowseQuery)=="function" and type(api.GetBrowseResults)=="function"
        and type(api.HasFullBrowseResults)=="function" and type(api.RequestMoreBrowseResults)=="function"
end

-- Auctionator can route the same Full Scan button to a browse query.
-- Only its replication mode supplies the individual listings we need.
local function usesReplication()
    local config = Auctionator.Config
    if type(config)~="table" or type(config.Options)~="table"
        or config.Options.REPLICATE_SCAN==nil then
        return true -- Older full scanners have no mode switch.
    end
    local ok,enabled = pcall(config.Get,config.Options.REPLICATE_SCAN)
    return ok and enabled==true
end

local function preferAuctionator()
    return observedAPI and observedAPI==C_AuctionHouse and canRead(observedAPI)
        and W.db.useAuctionator~=false and W.auctionatorAPI()
        and type(AuctionatorFullScanFrameMixin)=="table"
        and type(AuctionatorFullScanFrameMixin.InitiateScan)=="function"
        and usesReplication()
end

function W.scanHint()
    if preferAuctionator() then return "Use Auctionator's Full Scan at an auctioneer." end
    return "Use Workshop Scan at an auctioneer."
end

-- A missing interaction API leaves the session and frame as our evidence.
local function interacting()
    local kind = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Auctioneer
    local check = C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType
    if kind and check then
        local ok,open = pcall(check,kind)
        return ok and open==true
    end
    return nil
end

local function auctionOpen()
    if not session or not AuctionHouseFrame then return false end
    local ok,visible=pcall(AuctionHouseFrame.IsVisible,AuctionHouseFrame)
    return ok and visible and interacting()~=false
end

-- Goblin auctioneers may report a nil faction. Require a real NPC in a
-- known neutral auction zone before accepting that ambiguous result.
local neutralZones = {[1434]=true,[1446]=true,[1452]=true}
local function identifyMarket()
    if not auctionOpen() or (UnitExists and not UnitExists("npc")) then return end
    local home = UnitFactionGroup("player")
    local faction = UnitFactionGroup("npc")
    if (home=="Alliance" or home=="Horde") and faction==home then return home end
    if faction=="Neutral" or (not faction and UnitExists and neutralZones[C_Map.GetBestMapForUnit("player")]) then
        return "Blackwater"
    end
end

local function auctionMarket()
    local ok,house=pcall(identifyMarket)
    if ok then return house end
end

-- Auctionator owns the shared browse results from the moment it queues
-- a summary scan until its last page, even if price imports are off.
local function auctionatorBrowsing()
    local state=type(Auctionator)=="table" and Auctionator.State
    local frame=type(state)=="table" and state.IncrementalScanFrameRef
    return type(frame)=="table" and frame.doingFullScan==true
end

local function blocked(api)
    local browse=canBrowse(api)
    if not browse and not canRead(api) then return "Unavailable","Full scans are unavailable in this client." end
    if browse and auctionatorBrowsing() then
        return "Busy","Auctionator is scanning. If it stalls, reopen the Auction House."
    end
    if browse and otherBrowses>0 and GetTime()<otherDeadline then
        return "Busy","Another auction search is still in progress."
    end
    if api.IsThrottledMessageSystemReady then
        local ok,ready=pcall(api.IsThrottledMessageSystemReady)
        if not ok or ready~=true then return "Busy","The Auction House is busy. Try again shortly." end
    end
end

local function countdown()
    if canBrowse(C_AuctionHouse) then return end
    local seconds=math.ceil(W.fullCooldown())
    if seconds>0 then return ("%d:%02d"):format(floor(seconds/60),seconds%60) end
end

function W.scanStatus()
    if active then
        if active.browse and active.pages>0 then
            if active.rows then return ("Pricing %d of %d results."):format(active.next,active.count) end
            if not active.baseline then
                return ("Read %d pages and %d results. Waiting for more."):format(active.pages,active.next)
            end
            return ("Read %d pages and %d results. About %d%% complete."):format(active.pages,active.next,active.percent)
        end
        if active.count then return ("Reading auctions (%d of %d, %d%%)."):format(active.next,active.count,active.percent) end
        return "Waiting for auction listings. Keep the Auction House open."
    end
    local left=countdown()
    if left then
        return (lastFailure and lastFailure.." Prices unchanged. " or "").."Scan cooldown "..left.."."
    end
    if auctionOpen() then
        local _,message=blocked(C_AuctionHouse)
        if message then return message end
    end
    return (lastFailure and lastFailure.." " or "")..W.scanHint()
end

local function updateButton()
    if not button then return end
    local finished=GetTime()<finishedUntil
    local show = session and (active~=nil or finished or not preferAuctionator())
    button:SetShown(show)
    if not show then return end
    local label
    if active then
        if active.rows then label=("Pricing %d"):format(active.count)
        elseif active.next==0 then label="Waiting 0%"
        elseif active.browse and not active.baseline then label=("%d results"):format(active.next)
        else label=("Workshop %s%d%%"):format(active.browse and "~" or "",active.percent) end
    elseif finished then
        label="Workshop 100%"
    else
        local reason=countdown() or blocked(C_AuctionHouse)
        if reason then label="Workshop "..reason end
    end
    button:SetText(label or "Workshop Scan")
    button:SetEnabled(not label and auctionOpen())
end

local function failed(message)
    if not active then return end
    local name = active.name
    local outcome=active.savedPage and " Received prices kept." or " Prices unchanged."
    active.rows=nil
    lastFailure=message
    active=nil
    updateButton()
    W.note(name.." stopped. "..message..outcome)
end

-- A first-page reply has no request ID and can arrive after reopening the
-- auction window. Keep its original deadline so closing adds no extra wait.
local function outstanding(started)
    local now=GetTime()
    otherBrowses=now<otherDeadline and otherBrowses+1 or 1
    otherDeadline=math.max(otherDeadline,(started or now)+TIMEOUT)
end

local function interrupt(message)
    if active and active.browse and active.pages==0 and active.waiting and not active.earlyReply then
        outstanding(active.progress)
    end
    failed(message)
end

function W.auctionClosed()
    session=false
    finishedUntil=0
    earlyRequest=nil
    interrupt("Auction House closed.")
    updateButton()
end

local function guarded(task, fn)
    if active~=task then return end
    if auctionMarket()~=task.house then failed("Auctioneer changed.") return end
    local ok,message=pcall(fn,task)
    if not ok then
        if active~=task then error(message) end
        failed("The Auction House could not finish this read.")
    end
end

-- Bounded ascending pairs of unit copper and units at that price.
-- No per-listing tables and no seller names are kept in SavedVariables.
local function addLevel(book, price, quantity)
    for i=1, LEVELS*2, 2 do
        if not book[i] then book[i],book[i+1] = price,quantity return end
        if price == book[i] then book[i+1] = book[i+1]+quantity return end
        if price < book[i] then
            for j=math.min(#book+2, LEVELS*2),i+2,-1 do book[j] = book[j-2] end
            book[i],book[i+1] = price,quantity
            return
        end
    end
end

local function playerIdentity()
    local player = UnitName("player")
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    return player,player and realm and player.."-"..realm
end

local function beginRead(house,shared,browse)
    local ok,player,fullName=pcall(playerIdentity)
    if not ok then
        lastFailure="Could not identify your auction listings."
        if not shared then W.note(lastFailure) end
        return
    end
    local task = {next=0, prices={}, books={}, owned={}, found=0, house=house, player=player,
                  browse=browse, pages=0, percent=0, name=shared and "Shared scan" or "Scan",
                  fullName=fullName, shared=shared, started=W.now(), progress=GetTime()}
    W.prepareRecipePrices(task)
    if browse then
        local prior=W.db.markets[house] and W.db.markets[house].browseRows
        if type(prior)=="number" and prior>0 and prior<math.huge then task.baseline=prior end
    end
    active=task
    finishedUntil=0
    lastFailure=nil
    earlyRequest=nil
    -- Time out on inactivity, not total duration. Large lists can take
    -- longer than the response deadline on a low frame rate client.
    local function checkTimeout()
        if active~=task then return end
        local left=TIMEOUT-(GetTime()-task.progress)
        if left>0 then C_Timer.After(left,checkTimeout)
        elseif task.browse and task.pages>0 then
            failed(("No new page for %d seconds after page %d. Try again when the Auction House is free."):format(TIMEOUT,task.pages))
        elseif task.browse then failed("No auction results arrived in 45 seconds. Try again at the auctioneer.")
        else failed("Auction read timed out.") end
    end
    C_Timer.After(TIMEOUT,checkTimeout)
    updateButton()
    W.note(task.name.." started at the "..house.." Auction House. Waiting for listings.")
    return task
end

-- Button progress follows every percentage change. Chat reports only the
-- first update in each quarter, even when cache events arrive in bursts.
local function reportProgress(task,percent)
    task.progress=GetTime()
    if percent<=task.percent then return end
    local milestone=floor(percent/25)>floor(task.percent/25)
    task.percent=percent
    updateButton()
    if milestone then
        local unit=task.browse and "results" or "listings"
        W.note(("%s %s%d%% complete. Read %d %s."):format(task.name,task.browse and "about " or "",percent,task.next,unit))
    end
end

local function finish(task)
    if active~=task then return end
    if auctionMarket()~=task.house then failed("Auctioneer changed.") return end
    if task.found==0 then failed("No catalog buyouts found.") return end
    W.db.neutral = task.house=="Blackwater"
    W.useMarket(task.house)
    if task.browse then
        W.saveBrowseSnapshot(task.prices,task.found)
        W.market.browseRows=task.next
    else
        W.saveSnapshot(task.prices,task.books,task.found,task.owned,task.shared)
    end
    active=nil
    finishedUntil=GetTime()+1.5
    updateButton()
    W.note(("%s 100%% complete. Updated %d item prices from %d %s."):format(
        task.name,task.found,task.next,task.browse and "browse results" or "listings")..W.shareRecipePrices(task))
    W.refresh()
end

-- Accept only requests witnessed at an auctioneer. Another addon's
-- AUCTION_HOUSE_SHOW handler can run just before ours in the same frame.
local function acceptShared()
    local pending=earlyRequest
    if not pending then return end
    -- A secure post-hook receives no result. A confirmed interaction
    -- reserves the window even when Blizzard's frame is still loading.
    if not pending.reserved and (session or pending.confirmed) then
        reserveCooldown(pending.started)
        pending.reserved=true
        lastFailure="Could not verify the auction window."
    end
    if not auctionOpen() then return end
    earlyRequest=nil
    local house = auctionMarket()
    if house then beginRead(house,true)
    else lastFailure="Unable to identify the auctioneer." end
    if not active then updateButton() end
end

local function observeRequest()
    if requesting then return end
    if active then
        -- The shared buffer may have been replaced with one of equal size.
        if active.browse then
            -- A separate replication consumes its own cooldown even
            -- though the interrupted browse never reserved one.
            if W.fullCooldown()<=0 then reserveCooldown(W.now()) end
            interrupt("Another full scan interrupted this read.")
        elseif active.received then failed("Another full scan interrupted this read.") end
        return
    end
    if earlyRequest or W.fullCooldown()>0 then return end
    local confirmed=interacting()
    if confirmed==false then return end
    local token = {started=W.now(),confirmed=confirmed}
    earlyRequest=token
    acceptShared()
    if not earlyRequest then return end
    C_Timer.After(0,function()
        if earlyRequest~=token then return end
        acceptShared()
        earlyRequest=nil
    end)
end

function W.installScanObserver()
    local api = C_AuctionHouse
    if browseAPI~=api and canBrowse(api) and type(hooksecurefunc)=="function" then
        -- A player's own search or another addon's query replaces the
        -- shared buffer. Stop immediately and leave their search alone.
        local function otherQuery()
            if not sendingBrowse and api==C_AuctionHouse and active and active.browse then
                interrupt("Another search started.")
            end
        end
        local function otherBrowse()
            if sendingBrowse or api~=C_AuctionHouse then return end
            outstanding()
            otherQuery()
        end
        local ok,result=pcall(hooksecurefunc,api,"SendBrowseQuery",otherBrowse)
        if ok and result~=false then
            browseAPI=api
            for _,key in ipairs({"SearchForFavorites","SearchForItemKeys"}) do
                if type(api[key])=="function" then pcall(hooksecurefunc,api,key,otherBrowse) end
            end
            for _,key in ipairs({"SendSearchQuery","SendSellSearchQuery"}) do
                if type(api[key])=="function" then pcall(hooksecurefunc,api,key,otherQuery) end
            end
            -- Scrolling Blizzard's own list can already request our next
            -- page. Wait for that response instead of sending it twice.
            pcall(hooksecurefunc,api,"RequestMoreBrowseResults",function()
                if not sendingBrowse and api==C_AuctionHouse and active and active.browse and not active.rows then
                    active.waiting=true
                end
            end)
        end
    end
    if observedAPI==api or not canRead(api) or type(hooksecurefunc)~="function" then return end
    -- Post-hook the common request, never replace the API or call it here.
    local ok,result = pcall(hooksecurefunc,api,"ReplicateItems",function()
        if api==C_AuctionHouse then pcall(observeRequest) end
    end)
    if ok and result~=false then observedAPI=api end
end

function W.scan()
    local api = C_AuctionHouse
    local browse=canBrowse(api)
    if active or requesting or earlyRequest or (not browse and W.fullCooldown()>0) or preferAuctionator() then return end
    local house = auctionMarket()
    if not house then W.note("Unable to identify the open auctioneer. Previous prices kept.") return end
    local _,message=blocked(api)
    if message then updateButton() W.note(message) return end
    local task = beginRead(house,false,browse)
    if not task then return end
    if browse then
        task.waiting=true
        sendingBrowse=true
        local ok,result=pcall(api.SendBrowseQuery,{searchString="",sorts={},filters={},itemClassFilters={}})
        sendingBrowse=false
        if not ok or result==false then
            if active==task then failed("Auction browse request failed.") end
        elseif active==task and task.earlyReply then W.receiveBrowse(task.earlyReply) end
        return
    end
    requesting=true
    local ok,result=pcall(api.ReplicateItems)
    requesting=false
    if not ok or result==false then
        if active==task then failed("Auction request failed.") end
        return
    end
    -- ReplicateItems normally returns nothing. Missing a reply does not
    -- mean the server rejected the request, even on logout or close.
    reserveCooldown(task.started)
    if active==task and task.earlyReply then W.receiveScan() end
end

local function isMyListing(task,owner,fullName)
    if not task.player then return false end
    if fullName and fullName~="" and fullName~=task.player then
        return fullName==task.fullName
    end
    return owner==task.player or fullName==task.player
end

local function whole(value,minimum)
    return type(value)=="number" and value>=minimum and value<math.huge and value==floor(value)
end

-- Browse returns a minimum unit price and total quantity across sellers.
-- Neither the number available at that price nor the seller is known.
local function collectBrowse(rows,start,stop,prices)
    local found=0
    for i=start,stop do
        local row=rows[i]
        local id=row and row.itemKey and row.itemKey.itemID
        if not whole(id,1) or not whole(row.totalQuantity,0) or not whole(row.minPrice,0) then
            return
        end
        if W.names[id] and row.totalQuantity>0 and row.minPrice>0 then
            if not prices[id] then found=found+1 end
            prices[id]=math.min(prices[id] or row.minPrice,row.minPrice)
        end
    end
    return found
end

local function readBrowseChunk(task)
    local stop=math.min(task.next+CHUNK,task.count)
    local found=collectBrowse(task.rows,task.next+1,stop,task.prices)
    if not found then failed("Incomplete browse results.") return end
    task.found=task.found+found
    task.next=stop
    if stop<task.count then
        task.progress=GetTime()
        C_Timer.After(0,function() guarded(task,readBrowseChunk) end)
    else
        task.rows=nil
        finish(task)
    end
end

local requestPage
local function schedulePage(task,delay)
    local pages=task.pages
    C_Timer.After(delay,function()
        if task.pages==pages then guarded(task,requestPage) end
    end)
end

requestPage=function(task)
    if task.waiting or task.rows then return end
    local api=C_AuctionHouse
    if not canBrowse(api) then failed("Auction browsing is unavailable.") return end
    -- Poll local readiness only. Never resend a request that's awaiting a reply.
    if blocked(api) then
        schedulePage(task,0.4)
        return
    end
    task.waiting=true
    sendingBrowse=true
    local ok,result=pcall(api.RequestMoreBrowseResults)
    sendingBrowse=false
    if active~=task then return end
    if not ok or result==false then failed("Could not load the next auction page.")
    elseif task.earlyReply then W.receiveBrowse(task.earlyReply,task.earlyRows) end
end

-- Validate a whole page before changing saved data. The open Workshop
-- picks up a new quote cache on its normal half-second refresh.
local function savePage(task,rows,start)
    local page={}
    if not collectBrowse(rows,start,#rows,page) then return false end
    for id,price in pairs(page) do
        local prior=task.prices[id]
        if prior and prior<=price then page[id]=nil
        else task.prices[id]=price end
    end
    if next(page) then
        W.saveBrowsePage(task.house,page)
        task.savedPage=true
        local revision=W.values
        C_Timer.After(0,function()
            if revision==W.values and (not W.frame or not W.frame:IsShown()) then W.refresh() end
        end)
    end
    return true
end

local function browsePage(task)
    local api=C_AuctionHouse
    local complete=api.HasFullBrowseResults()
    local added=task.earlyRows
    task.earlyReply,task.earlyRows=nil,nil
    local rows
    if complete or not added then rows=api.GetBrowseResults() end
    local count=rows and #rows or task.next+#added
    if type(complete)~="boolean" or count<task.next or (not complete and count==task.next)
        or (complete and added and count~=task.next+#added) then
        failed("Auction results changed or stopped loading.")
        return
    end
    task.pages=task.pages+1
    -- Keep the last page too if final pricing will span several frames.
    local previous=task.next
    if (not complete or (count>CHUNK and previous>0))
        and not savePage(task,added or rows,added and 1 or previous+1) then
        failed("Incomplete browse results.")
        return
    end
    if complete then
        -- Rebuild from the authoritative final buffer. Prices on earlier
        -- pages may have changed, and only this result can be shared.
        task.prices={}
        task.rows,task.count,task.next=rows,count,0
        task.progress=GetTime()
        updateButton()
        readBrowseChunk(task)
        return
    end
    task.next=count
    -- The server gives us no total. Once the market outgrows the last
    -- complete scan, a live count is more useful than a stalled percentage.
    if task.baseline and count<task.baseline then
        reportProgress(task,floor(100*count/task.baseline))
    else
        task.progress=GetTime()
        local exceeded=task.baseline~=nil
        task.baseline=nil
        updateButton()
        if previous==0 or exceeded or floor(count/5000)>floor(previous/5000) then
            W.note(("Scan in progress. Read %d results."):format(count))
        end
    end
    schedulePage(task,PAGE_DELAY)
end

function W.receiveBrowse(event,added)
    local task=active
    if not task or not task.browse then
        if otherBrowses>0 and event~="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            otherBrowses=otherBrowses-1
        end
        return
    end
    if event=="AUCTION_HOUSE_BROWSE_FAILURE" then failed("The Auction House rejected this search.") return end
    -- An automatic scan can queue before we observe its first query.
    if auctionatorBrowsing() then failed("Auctionator started a scan.") return end
    -- A new first page replaces the cumulative results, including during
    -- the delay between requests when an external search hook was missed.
    if event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" and task.pages>0 then
        failed("The auction search changed.")
        return
    end
    if not task.waiting then return end
    -- A follow-up page from a prior window cannot answer our first query.
    if task.pages==0 and event~="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then return end
    if sendingBrowse then
        task.earlyReply,task.earlyRows=event,added
        return
    end
    task.waiting=false
    task.earlyRows=added
    guarded(task,browsePage)
end

local function readChunk(task)
    local api = C_AuctionHouse
    local size = api.GetNumReplicateItems()
    if not whole(size,1) then failed("Missing or invalid auction list.") return end
    if task.count and task.count ~= size then failed("Auction snapshot changed.") return end
    task.count = size
    local stop = math.min(task.next + (task.shared and SHARED_CHUNK or CHUNK), size)
    -- Replication is zero-based. The name and icon may still be uncached,
    -- but item ID, count and buyout must be available to price a listing.
    for i=task.next,stop-1 do
        local _, _, quantity, _, _, _, _, _, _, buyout, _, _, _, owner, fullName, status, id = api.GetReplicateItemInfo(i)
        if not whole(id,1) or (status~=0 and status~=1) then
            failed("Incomplete auction snapshot.")
            return
        end
        -- AuctionStatus is 0 for active and 1 for sold.
        local relevant = status==0 and W.names[id]
        if relevant and (not whole(quantity,1) or not whole(buyout,0)) then
            failed("Invalid auction quantity or buyout.")
            return
        end
        if relevant and buyout>0 then
            -- Keep the fractional copper here. Rounding before multiplying
            -- by a recipe quantity can turn a loss into an apparent profit.
            local price = buyout/quantity
            local book = task.books[id]
            if not book then
                task.found = task.found+1
                book = {}
                task.books[id] = book
            end
            if isMyListing(task,owner,fullName) then
                task.owned[id] = (task.owned[id] or 0)+quantity
            else
                addLevel(book,price,quantity)
            end
            -- The asking price includes our listings. Reagent purchases cannot.
            task.prices[id] = math.min(task.prices[id] or price,price)
        end
    end
    if active~=task then return end
    task.next=stop
    if stop<size then
        reportProgress(task,floor(100*stop/size))
        C_Timer.After(0,function() guarded(task,readChunk) end)
        return
    end
    if api.GetNumReplicateItems()~=size then failed("Auction snapshot changed.") return end
    finish(task)
end

function W.receiveScan()
    if earlyRequest then acceptShared() end
    local task=active
    -- Item-cache fills can repeat this event thousands of times per scan.
    -- Only a new request followed by its first reply can start a read.
    if not task or task.browse or task.received then return end
    if requesting then task.earlyReply=true return end
    task.received=true
    task.progress=GetTime()
    if task.shared then
        -- Leave the original scanner's first frame to it.
        C_Timer.After(0,function() guarded(task,readChunk) end)
    else
        guarded(task,readChunk)
    end
end

-- The only Workshop control attached to Blizzard's Auction House.
function W.attachScan()
    if not session or not AuctionHouseFrame or InCombatLockdown() then return end
    if not button then
        button = CreateFrame("Button",nil,AuctionHouseFrame,"UIPanelButtonTemplate")
        button:SetSize(138,24)
        button:SetPoint("TOPRIGHT",AuctionHouseFrame,"BOTTOMRIGHT",-10,-4)
        button:SetScript("OnClick",W.scan)
        W.ui.tip(button,function()
            GameTooltip:SetText("Crafting Workshop")
            local house=auctionMarket()
            if house then
                W.ui.line("Save "..house.." prices for crafting estimates. Keep the Auction House open until the scan finishes.")
                if observedAPI then W.ui.line("Full scans from compatible addons also update Workshop.") end
            else
                W.ui.line("Waiting for a recognizable auctioneer.")
            end
        end)
        local elapsed=0
        button:SetScript("OnUpdate",function(_,dt)
            elapsed=elapsed+dt
            if elapsed<0.5 then return end
            elapsed=0
            if active and not auctionOpen() then W.auctionClosed() else updateButton() end
        end)
        AuctionHouseFrame:HookScript("OnShow",updateButton)
        AuctionHouseFrame:HookScript("OnHide",W.auctionClosed)
    end
    updateButton()
end

function W.auctionShown()
    session=true
    W.installScanObserver()
    if earlyRequest then acceptShared() end
    W.attachScan()
    if not button then C_Timer.After(0.2,W.attachScan) end
end

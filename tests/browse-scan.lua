-- Run from the addon directory with lua tests/browse-scan.lua ./
-- Model a client where replication exists but only browse queries answer.
local replications=0
function hooksecurefunc(api,key,after)
    local original=assert(api[key])
    api[key]=function(...)
        if key=="ReplicateItems" then replications=replications+1 end
        local result=original(...)
        after(...)
        return result
    end
end
local W=dofile("tests/client.lua")
local api=C_AuctionHouse
local herb,fire,potion=13463,7068,13457
local updated="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"
local added="AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
local checks,queries,pages,writes=0,0,0,0
local ready,house=true,"Alliance"
local rows,complete,lastQuery,fault
local function eq(got,want,why)
    assert(got==want,why.." (got "..tostring(got)..", wanted "..tostring(want)..")")
    checks=checks+1
end
local function row(id,price,quantity)
    return {itemKey={itemID=id},minPrice=price,totalQuantity=quantity or 10,containsOwnerItem=false}
end
W.note=function() end
function UnitFactionGroup(unit) return unit=="npc" and house or "Alliance" end
local save=W.saveBrowseSnapshot
W.saveBrowseSnapshot=function(...)
    writes=writes+1
    return save(...)
end

-- A previous, unanswered replication still has most of its cooldown left.
local requested=clock-46
CraftingWorkshopScanDB.lastScan=requested
W.saveCheck(herb,{4200,2})
function api.IsThrottledMessageSystemReady() return ready end
function api.SendBrowseQuery(query)
    queries,lastQuery=queries+1,query
    if fault=="start" then error("query unavailable") end
    if fault=="refused" then return false end
end
function api.SearchForFavorites() end
function api.SearchForItemKeys() end
function api.RequestMoreBrowseResults()
    pages=pages+1
    if fault=="page" then error("page unavailable") end
end
function api.HasFullBrowseResults() return complete end
function api.GetBrowseResults()
    if fault=="read" then error("buffer unavailable") end
    return rows
end
local function first(results,full)
    rows,complete=results,full
    send(updated)
    advance(.01)
end
local function append(results,full)
    for _,result in ipairs(results) do rows[#rows+1]=result end
    complete=full
    send(added,results)
    advance(.01)
end

send("AUCTION_HOUSE_SHOW")
first({row(herb,1)},true)
eq(writes,0,"unsolicited browse results ignored")
ready=false
W.scan()
eq(queries,0,"respect throttle before starting")
ready=true
W.scan()
W.scan()
eq(queries,1,"one browse request despite an existing replication cooldown")
eq(lastQuery.searchString,"","search the whole market")
eq(next(lastQuery.sorts),nil,"no sort requested")
eq(next(lastQuery.filters),nil,"no filters requested")
eq(next(lastQuery.itemClassFilters),nil,"no class restriction")
send("REPLICATE_ITEM_LIST_UPDATE")
advance(24)
eq(pages,0,"wait for the first browse reply")
eq(writes,0,"ignore stale results and unrelated replication events")
ready=false
local mixed=row(herb,4000,20)
mixed.containsOwnerItem=true
first({mixed,row(fire,800)},false)
advance(2)
eq(pages,0,"wait for readiness between pages")
eq(W.price(herb),4000,"a valid page updates its own quotes immediately")
ready=true
send("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
advance(1)
eq(pages,1,"resume a held page once")
send("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
advance(22)
eq(pages,1,"no repeat request while a page is outstanding")
eq(W.busy(),true,"recent progress extends the scan beyond 45 seconds")
append({row(herb,3200,5)},false)
advance(.7)
eq(pages,1,"pace additional page requests")
advance(.2)
eq(pages,2,"request the next page after the interval")
eq(writes,0,"no full snapshot between added pages")
append({row(potion,30000),row(herb,5,0),row(fire,0)},true)
eq(W.busy(),false,"the final page completes the scan")
eq(writes,1,"one snapshot for all pages")
eq(W.market.itemCount,3,"one quote per distinct catalog item")
eq(W.price(herb),3200,"minimum unit price across summaries")
eq(W.price(fire),800,"retain an item from the first page")
eq(W.price(potion),30000,"include an item from the last page")
eq(W.market.browse,true,"mark estimates separately from individual listings")
eq(next(W.market.books),nil,"group totals cannot establish depth at the minimum")
eq(next(W.market.owned),nil,"summary data cannot establish owned quantities")
eq(CraftingWorkshopScanDB.lastScan,requested,"keep the old replication timestamp unchanged")
advance(2)
eq(pages,2,"no page after completion")

-- A ready throttle does not identify which search owns the next page.
-- An earlier search can still be in flight when Workshop Scan is clicked.
api.SendBrowseQuery({searchString="Dreamfoil",sorts={}})
local pendingSearch=queries
W.scan()
first({row(herb,1)},true)
eq(W.price(herb),3200,"a single-item search must never replace a full scan")
eq(queries,pendingSearch,"wait for the outstanding browse before sending a scan")
api.SearchForFavorites({})
api.SearchForItemKeys({{itemID=fire}},{})
send("AUCTION_HOUSE_BROWSE_FAILURE")
W.scan()
eq(queries,pendingSearch,"one failed query cannot release a second outstanding query")
first({row(fire,1)},true)
eq(writes,1,"external searches cannot publish Workshop prices")
W.scan()
api.SendBrowseQuery({searchString="Dreamfoil",sorts={}})
first({row(herb,3100)},true)
W.scan()
first({row(herb,1)},true)
eq(W.price(herb),3200,"a cancelled scan reply cannot release the other addon's outstanding search")
eq(writes,1,"discard both ambiguous replies before resuming")

-- An auction window can reopen before the previous search replies. Its
-- single-item result must not be accepted as a complete market snapshot.
local function reopen()
    send("AUCTION_HOUSE_CLOSED")
    send("AUCTION_HOUSE_SHOW")
end
api.SendBrowseQuery({searchString="Dreamfoil",sorts={}})
pendingSearch=queries
reopen()
W.scan()
first({row(herb,1)},true)
eq(W.price(fire),800,"late search after reopening cannot erase unrelated quotes")
eq(queries,pendingSearch,"wait for the previous window's search")
W.scan()
eq(queries,pendingSearch+1,"the late first page releases the search immediately")
reopen()
reopen()
W.scan()
eq(queries,pendingSearch+1,"count the interrupted Workshop request only once")
send("AUCTION_HOUSE_BROWSE_FAILURE")
W.scan()
eq(queries,pendingSearch+2,"one failure releases one interrupted scan")
advance(40)
reopen()
W.scan()
eq(queries,pendingSearch+2,"the interrupted scan can still reply")
advance(6)
W.scan()
eq(queries,pendingSearch+3,"closing does not restart the response deadline")
first({row(9999999,1)},false)
reopen()
W.scan()
eq(queries,pendingSearch+4,"reopen immediately after a first page has been processed")
append({row(herb,1)},true)
eq(W.busy(),true,"an old follow-up page cannot cancel a fresh first-page request")
eq(W.price(herb),3200,"a late follow-up page cannot be priced as a first page")
send("AUCTION_HOUSE_BROWSE_FAILURE")
eq(writes,1,"reopening never commits an interrupted scan")
api.SearchForItemKeys({{itemID=fire}},{})
advance(46)

-- Only a validated page can select the neutral market. It must not refresh
-- faction prices or claim to have completed a full scan.
house="Neutral"
local market,prices,stamp=W.market,W.market.prices,W.market.stamp
local function start()
    local before=queries
    W.scan()
    eq(queries,before+1,"a manual browse is available without a 15-minute wait")
end
local function discarded(reason)
    local sent=queries+pages
    advance(46)
    eq(queries+pages,sent,reason.." does not retry")
    eq(W.busy(),false,reason.." releases the scan")
    eq(writes,1,reason.." cannot publish a complete scan")
    eq(market.prices,prices,reason.." keeps the faction snapshot")
    eq(market.stamp,stamp,reason.." keeps the faction timestamp")
    eq(prices[herb],3200,reason.." keeps the faction prices")
end
for _,failure in ipairs({"start","refused","read","page"}) do
    fault=failure
    start()
    if failure=="read" then first({row(herb,1)},true) end
    if failure=="page" then first({row(herb,1)},false) advance(1) end
    fault=nil
    eq(W.busy(),false,failure.." API failure ends the scan promptly")
    discarded(failure)
    eq(W.marketKey(),failure=="page" and "Blackwater" or "Alliance","only a valid page changes markets")
end
eq(W.price(herb),1,"retain the valid neutral page on failure")
eq(W.market.stamp,nil,"do not date the whole market from a single page")
start()
send("AUCTION_HOUSE_BROWSE_FAILURE")
eq(W.busy(),false,"browse failure does not wait for timeout")
discarded("server failure")
for _,search in ipairs({
    function() api.SendBrowseQuery({searchString="silk",sorts={}}) end,
    function() api.SearchForFavorites({}) end,
    function() api.SearchForItemKeys({{itemID=herb}},{}) end,
}) do
    start()
    first({row(herb,1)},false)
    search()
    eq(W.busy(),false,"a competing search ends the scan immediately")
    first({row(herb,5)},true)
    discarded("another search")
end
start()
first({row(herb,1)},false)
send("AUCTION_HOUSE_CLOSED")
send("AUCTION_HOUSE_SHOW")
append({row(fire,2)},true)
discarded("close and reopen")
start()
first({row(herb,1)},false)
house="Alliance"
advance(1)
append({row(fire,2)},true)
discarded("auctioneer change")
house="Neutral"
start()
local pending=queries
advance(44)
eq(W.busy(),true,"still waiting just before the response deadline")
advance(2)
eq(W.busy(),false,"no response times out")
eq(queries,pending,"no retry while waiting or on timeout")
first({row(herb,1)},true)
discarded("late reply")
start()
first({row(herb,1)},false)
advance(1)
local requestedPages=pages
advance(46)
eq(W.busy(),false,"stalled pagination times out")
eq(pages,requestedPages,"do not retry a stalled page")
append({row(fire,2)},true)
discarded("late page")
start()
first({row(herb,1)},false)
advance(1)
append({},false)
eq(W.busy(),false,"an empty nonfinal page terminates pagination")
discarded("no progress")
start()
first({row(herb,1)},false)
advance(1)
first({row(fire,5)},true)
discarded("a new first page during pagination")
-- A replacement list can arrive in the delay between pages even when
-- the external query was not witnessed by a secure hook. Equal lengths
-- do not prove these are the same search.
start()
first({row(herb,1)},false)
first({row(fire,5)},false)
advance(1)
append({row(potion,900)},true)
discarded("a replacement first page between requests")
start()
first({row(herb,1)},false)
advance(1)
rows={} -- the client discarded the first page before the last reply
append({row(fire,5)},true)
discarded("a shortened final buffer")
for _,bad in ipairs({row(nil,1),row(fire,-1),row(fire,1,-2),row(fire,0/0)}) do
    start()
    first({row(herb,1),bad},true)
    discarded("malformed summary")
end
start()
first({},true)
discarded("empty result")
advance(901)
eq(W.fullCooldown(),0,"the old replication cooldown has expired")
start()
first({row(herb,2300)},true)
eq(writes,2,"a fresh one-page scan recovers after failures")
eq(W.marketKey(),"Blackwater","finish on the scanned market")
eq(W.price(herb),2300,"new neutral quote")
eq(market.prices[herb],3200,"faction quote stays separate")

-- Blizzard's scroll handler can request the next page before Workshop's
-- timer fires. Either ordering of the timer and reply must be safe.
local function blizzardPage()
    advance(2)
    start()
    first({row(herb,1800)},false)
    local before=pages
    advance(.3)
    api.RequestMoreBrowseResults()
    eq(pages,before+1,"Blizzard requests a page during the delay")
    return before
end
local before=blizzardPage()
advance(.2)
append({row(fire,600)},false)
advance(.32)
eq(pages,before+1,"the original timer cannot request a page after Blizzard's reply")
advance(.4)
eq(pages,before+1,"delay is measured from the latest added page")
advance(.12)
eq(pages,before+2,"request one more page after the new delay")
append({row(potion,21000)},true)
eq(writes,3,"a scan including a page requested by Blizzard completes")
eq(W.price(fire),600,"the intermediate page contributes to the snapshot")
before=blizzardPage()
advance(.6)
eq(pages,before+1,"do not duplicate a Blizzard request still awaiting its reply")
append({row(fire,700)},true)
advance(2)
eq(writes,4,"a final Blizzard page after the old timer completes the scan")
eq(W.price(fire),700,"late Blizzard page updates prices")
eq(pages,before+1,"no additional request after the final Blizzard page")
eq(CraftingWorkshopScanDB.lastScan,requested,"browse never reserves a replication window")
eq(replications,0,"no replication request or fallback after browse errors")
start()
first({row(herb,1)},false)
api.ReplicateItems()
eq(W.busy(),false,"separate full scan interrupts browse")
eq(W.fullCooldown(),900,"reserve the observed replication window even during browse")
eq(writes,4,"interruption keeps prior prices")
start()
pendingSearch=queries
api.ReplicateItems()
W.scan()
eq(queries,pendingSearch,"a replication can also interrupt a pending first page")
first({row(herb,1)},true)
eq(writes,4,"the interrupted browse cannot replace the market")

-- Auctionator queues its first query and keeps the browse buffer through
-- all later pages, even with its price integration disabled in Workshop.
local incremental={doingFullScan=true}
Auctionator={State={IncrementalScanFrameRef=incremental}}
W.db.useAuctionator=false
local button=AuctionHouseFrame.children[1]
local saved=W.price(herb)
pendingSearch=queries
W.scan()
eq(queries,pendingSearch,"do not race Auctionator's queued query")
api.SendBrowseQuery({searchString="",sorts={}})
first({row(herb,41)},false)
advance(46)
button.scripts.OnUpdate(button,1)
eq(button.enabled,false,"the first page and request timeout do not release Auctionator's scan")
W.scan()
eq(queries,pendingSearch+1,"do not replace Auctionator's search between pages")
append({row(fire,42)},true)
eq(W.price(herb),saved,"Auctionator's browse pages are not Workshop quotes")
incremental.doingFullScan=false
button.scripts.OnUpdate(button,1)
eq(button.enabled,true,"return the scan button when Auctionator releases the buffer")

-- An automatic scan can start after ours, before the new query's
-- secure post-hook. Do not price an ambiguous response as our own.
start()
first({row(herb,2500)},false)
advance(1)
incremental.doingFullScan=true
append({row(herb,5)},true)
eq(W.busy(),false,"yield to an incoming Auctionator scan")
eq(writes,4,"no snapshot from overlapping scans")
eq(W.price(herb),2500,"keep only the valid Workshop page")
incremental.doingFullScan=false
start()
first({row(herb,2600)},true)
eq(writes,5,"a new Workshop scan can complete after Auctionator")
eq(W.price(herb),2600,"normal pricing resumes")
print("Passed "..checks.." paged auction browse assertions.")

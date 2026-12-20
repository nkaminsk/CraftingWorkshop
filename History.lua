local _,W=...
W.scanWindow=14*86400
local weekdays={"Sun","Mon","Tue","Wed","Thu","Fri","Sat"}
local months={"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
local offsets={0,3,2,5,0,3,5,1,4,6,2,4}

local function localTime(stamp)
    return date("%a %b %d %H:%M",stamp).." local"
end

-- Capture the realm calendar at scan time. The computer's timezone and
-- today's daylight-saving offset need not match the date on the realm.
local function scanTime(stamp)
    local calendar=C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    if calendar then
        local ok,c=pcall(calendar)
        if ok and c and months[c.month] and c.year and c.monthDay and c.hour and c.minute then
            local y=c.year-(c.month<3 and 1 or 0)
            local day=(y+math.floor(y/4)-math.floor(y/100)+math.floor(y/400)+offsets[c.month]+c.monthDay)%7
            return ("%s %s %02d %02d:%02d"):format(weekdays[day+1],months[c.month],c.monthDay,c.hour,c.minute)
        end
    end
    return localTime(stamp)
end

local cached
function W.pruneHistory(now)
    cached=nil
    for _,market in pairs(W.db.markets) do
        local list=market.history
        local keep={}
        if type(list)=="table" then
            for _,scan in ipairs(list) do
                if type(scan)=="table" and type(scan.stamp)=="number"
                    and scan.stamp>now-W.scanWindow and scan.stamp<=now
                    and type(scan.when)=="string" and #scan.when<=32 and not scan.when:find("|",1,true)
                    and type(scan.prices)=="string" and scan.prices:sub(1,1)==";" then
                    keep[#keep+1]=scan
                end
            end
        end
        market.history=#keep>0 and keep or nil
    end
end

-- Store only unit asks in one immutable string per scan. In particular,
-- incremental pages must never mutate a previous scan's price table.
local function encode(prices)
    local entries={}
    for id,ask in pairs(prices) do
        if W.names[id] and type(ask)=="number" and ask>0 and ask<math.huge then
            entries[#entries+1]=("%d:%.17g"):format(id,ask)
        end
    end
    if #entries>0 then return ";"..table.concat(entries,";")..";",#entries end
end

-- An older version saved one dated result, but a page or individual
-- check can have changed it since then. Only import an intact snapshot.
function W.importLastScan(market,now)
    local stamp=market.stamp
    if market.history or not stamp or stamp<=now-W.scanWindow or not market.itemCount
        or next(market.partial) or next(market.checked) then return end
    local data,count=encode(market.prices)
    if data and count==market.itemCount then
        market.history={{stamp=stamp,when=localTime(stamp),prices=data}}
    end
end

function W.recordScan(prices,stamp)
    local data=encode(prices)
    if not data then return end
    W.pruneHistory(stamp)
    local list=W.market.history or {}
    list[#list+1]={stamp=stamp,when=scanTime(stamp),prices=data}
    W.market.history=list
end

local function readAsk(data,key)
    local _,start=data:find(key,1,true)
    if not start then return end
    local stop=data:find(";",start+1,true)
    if stop and stop-start<32 then
        local price=tonumber(data:sub(start+1,stop-1))
        if price and price>0 and price<math.huge then return price end
    end
end

-- Only inspect the hovered item. Retain gaps so graph segments never
-- imply a listing existed during a scan that returned none for this ID.
function W.itemHistory(id)
    local list=W.market.history
    if not list or not id then return end
    local now=W.now()
    if list[1].stamp<=now-W.scanWindow then
        W.pruneHistory(now)
        list=W.market.history
        if not list then return end
    end
    if cached and cached.list==list and cached.id==id then return cached.result end
    local key=";"..id..":"
    local points,values={},{}
    local low,high
    for i,scan in ipairs(list) do
        local price=readAsk(scan.prices,key)
        local point={stamp=scan.stamp,when=scan.when,price=price}
        points[i]=point
        if price then
            values[#values+1]=price
            if not low or price<low.price then low=point end
            if not high or price>high.price then high=point end
        end
    end
    cached={list=list,id=id}
    local count=#values
    if count==0 then return end
    table.sort(values)
    local mid=math.floor((count+1)/2)
    local median=count%2==1 and values[mid] or (values[mid]+values[mid+1])/2
    cached.result={points=points,count=count,median=median,low=low,high=high}
    return cached.result
end

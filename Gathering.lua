local _, W = ...

function W.zoneName(map)
    local info = C_Map.GetMapInfo(map)
    return (info and info.name) or W.zoneNames[map] or ("Map "..map)
end

-- Use the first two values shown by the world map. The other pair is for pets.
function W.zoneLevelRange(map)
    local fallback=W.zoneLevels[map]
    if not fallback or not C_Map.GetMapLevels then return fallback end
    local ok,low,high=pcall(C_Map.GetMapLevels,map)
    if ok and type(low)=="number" and type(high)=="number" and low>0 and high>=low then
        return low==high and tostring(low) or low.."-"..high
    end
    return fallback
end

-- Keep waypoint titles, search text and sort keys independent of the label.
function W.zoneLabel(name,map)
    local range=W.zoneLevelRange(map)
    return range and (name.." ("..range..")") or name
end

local pinCursor, previousPin, observedTomTom = {}, nil, nil

local function removeWorkshopPin()
    local pin = previousPin
    previousPin = nil
    if not pin or not pin.owner.RemoveWaypoint then return end
    -- A temporary waypoint can be saved by the player after placement.
    if pin.owner.UIDIsSaved then
        local ok,saved = pcall(pin.owner.UIDIsSaved,pin.owner,pin.uid)
        if not ok or saved then return end
    end
    pcall(pin.owner.RemoveWaypoint,pin.owner,pin.uid)
end

local function waypointRemoved(_,uid)
    if previousPin and previousPin.uid==uid then previousPin=nil end
end

local function canPlaceNative(map)
    if not (C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if not C_Map.CanSetUserWaypointOnMap then return true end
    local ok,allowed=pcall(C_Map.CanSetUserWaypointOnMap,map)
    return ok and allowed==true
end

function W.canWaypoint(row)
    if not row or not row.map or not row.points or #row.points<2 then return false end
    return (TomTom and type(TomTom.AddWaypoint)=="function") or canPlaceNative(row.map)
end

local function placeWaypoint(map,x,y,title)
    if TomTom and TomTom.AddWaypoint then
        if observedTomTom~=TomTom and TomTom.RegisterCallback then
            if pcall(TomTom.RegisterCallback,W,"WaypointRemoved",waypointRemoved) then observedTomTom=TomTom end
        end
        -- AddWaypoint can return an existing pin with the same coordinates
        -- and title. Only clean up pins created by our own request.
        local existing
        if TomTom.WaypointExists then
            local ok,exists = pcall(TomTom.WaypointExists,TomTom,map,x,y,title)
            if ok then existing=exists end
        end
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, map, x, y, {
            title=title, source="Crafting Workshop", persistent=false, crazy=true, minimap=true, world=true,
        })
        if ok and uid then
            -- AddWaypoint returns an existing pin without moving the arrow.
            if existing and type(uid)=="table" and type(uid.arrivaldistance)=="number" and TomTom.SetCrazyArrow then
                pcall(TomTom.SetCrazyArrow,TomTom,uid,uid.arrivaldistance,title)
            end
            if previousPin and previousPin.owner==TomTom and previousPin.uid==uid then return "TomTom" end
            removeWorkshopPin()
            if existing==false then previousPin = {owner=TomTom,uid=uid} end
            return "TomTom"
        end
    end
    if canPlaceNative(map) then
        local ok, placed = pcall(function()
            return C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map,x,y)) ~= false
        end)
        if ok and placed then
            removeWorkshopPin()
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint,true)
            end
            return "native"
        end
    end
    return false
end

local function restoreWorkshopLayer(frame,layer)
    EventRegistry:UnregisterCallback("WorldMapOnHide",frame)
    frame:SetFrameStrata(layer)
end

local function openMap(map,provider)
    local ok,opened
    -- Only ping a native pin we just placed. With TomTom the player's
    -- native waypoint may be in an entirely different zone.
    if provider=="native" and OpenMapToUserWaypoint then
        ok,opened=pcall(OpenMapToUserWaypoint)
    end
    local open=OpenWorldMap or C_Map.OpenWorldMap
    if (not ok or opened==false) and open then ok,opened=pcall(open,map) end
    if not ok or opened==false or (WorldMapFrame and not WorldMapFrame:IsShown()) then
        W.note("Open the map for "..W.zoneName(map)..".")
        return
    end
    -- Workshop is a dialog above the map. Lower only our own window
    -- while the map is visible, preserving the selected row and search.
    local frame=W.frame
    if WorldMapFrame and EventRegistry and frame and frame:IsShown() then
        local layer=frame:GetFrameStrata()
        if layer~="LOW" then
            EventRegistry:RegisterCallback("WorldMapOnHide",restoreWorkshopLayer,frame,layer)
            frame:SetFrameStrata("LOW")
        end
    end
end

-- The guide, row click and direct button share one sequence per source.
function W.nextWaypoint(row)
    local points = row.points
    if not points or #points<2 then return end
    local index = (pinCursor[points] or 0) % (#points / 2) + 1
    return points[index*2-1], points[index*2], index
end

local function markLocation(row,showMap)
    if not row or not row.map then return end
    if InCombatLockdown() then W.note("Try the location again after combat.") return end
    local x,y,index=W.nextWaypoint(row)
    if not index then
        if showMap then openMap(row.map) end
        return
    end
    local destination=row.seller or row.bonus or (row.kind=="Hint" and row.detail) or row.title
    local title = (row.item and W.itemName(row.item).." · " or "")..destination
    local provider = placeWaypoint(row.map,x,y,title)
    -- Only advance after a successful placement. Single-location vendor
    -- rows use transient coordinates and never need a cursor.
    if provider and #row.points>2 then pinCursor[row.points]=index end
    if showMap then openMap(row.map,provider) end
    local location=("%s  %.1f, %.1f  (%d/%d)"):format(W.zoneName(row.map), x*100, y*100, index, #row.points/2)
    W.note(provider and location or location.."  ·  Pin unavailable")
end

function W.pin(row)
    markLocation(row,true)
end

function W.setWaypoint(row)
    markLocation(row,false)
end

function W.waypointButton(row,x,y,width,after)
    return W.ui.button(row,x,y,width,"Set waypoint",function()
        W.setWaypoint(row.entry)
        if after then after(row,row.entry) end
    end,function()
        local entry=row.entry
        if not W.canWaypoint(entry) then return end
        return entry.map,entry.item or 0,entry.bonus or entry.title,W.nextWaypoint(entry)
    end)
end

-- Show the selected reagent's replacement value once. A zone tells us
-- where a material is reported, not how many a player can get per hour.
function W.gatherSavings(item,route)
    if W.spots[item] or W.drops[item] then return route.price end
end

-- Compare the recipe's other direct inputs (or the plan's unfilled items)
-- across the reported zones. Each material counts once per zone.
local function nearbyMaterials(recipe,shopping,selected)
    local byMap,seen = {},{}
    local function add(id)
        if id==selected or seen[id] then return end
        seen[id]=true
        local maps={}
        for _,spot in ipairs(W.spots[id] or {}) do
            local map=spot.map
            if not maps[map] then
                maps[map]=true
                byMap[map]=byMap[map] or {}
                local name=W.itemName(id)
                table.insert(byMap[map],spot.chance and (name.." ("..spot.chance..")") or name)
            end
        end
    end
    if shopping then
        for _,entry in ipairs(shopping) do add(entry.item) end
    elseif recipe then
        for _,mat in ipairs(recipe.mats) do add(mat[1]) end
    end
    return byMap
end

function W.findSources(recipe,item,shopping,zoneLookup)
    local zoneName=zoneLookup or W.zoneName
    local rows = {}
    local scroll=W.scrollSources[item]
    if W.supplyIndex[item] or W.db.shops[item] or (scroll and scroll.vendors) then
        rows=W.vendorSources(item)
    end
    if scroll and not scroll.vendors and #rows==0 then
        for _,place in ipairs(scroll.locations or {scroll}) do
            if not place.faction or W.pendingFaction or place.faction==UnitFactionGroup("player") then
                rows[#rows+1]={kind="Hint",title=zoneName(place.map),map=place.map,
                    detail=place.detail,points=place.x and {place.x,place.y}}
            end
        end
    end
    if #rows==0 and W.vendors[item] then
        local supply=W.vials[item] and "Alchemy supplies" or "Trade supplies"
        table.insert(rows, {title=supply,detail="No confirmed seller here. Check a specialty merchant.",kind="Vendor"})
    end
    local zones = {}
    if W.spots[item] then
        local others = nearbyMaterials(recipe,shopping,item)
        for i,spot in ipairs(W.spots[item]) do
            local names = others[spot.map] or {}
            zones[i] = {map=spot.map,title=zoneName(spot.map),points=spot.points,kind="Zone",
                method=spot.method,levels=spot.levels,note=spot.note,
                detail=spot.bonus and ((spot.chance or "Chance").." from "..spot.bonus) or spot.creature and ("Skinning  ·  "..spot.creature) or spot.note or spot.method,
                bonus=spot.bonus,chance=spot.chance,
                creature=spot.creature,also=table.concat(names,", "),matches=#names,order=i}
        end
        table.sort(zones,function(a,b)
            if (a.bonus==nil)~=(b.bonus==nil) then return a.bonus==nil end
            if a.matches~=b.matches then return a.matches>b.matches end
            return a.order<b.order
        end)
        for _,zone in ipairs(zones) do table.insert(rows,zone) end
    end
    for _, option in ipairs(W.byProduct[item] or {}) do
        table.insert(rows, {title=option.name, detail=option.job.." · "..W.status(option), recipe=option, kind="Recipe"})
    end
    for _, drop in ipairs(W.drops[item] or {}) do
        local map,instance,points=drop[4],drop[5],drop[6]
        local zone=map and zoneName(map)
        -- Gathering renders the live level range separately, on visible rows.
        if zone and not instance and not zoneLookup then zone=W.zoneLabel(zone,map) end
        local place=instance and zone and (instance.."  ·  "..zone) or instance or zone or "Location unknown"
        table.insert(rows,{title=drop[1],detail=place,kind="Mob",map=map,points=points,instance=instance,
            rate=("Seen %d of %d"):format(drop[2],drop[3])})
    end
    for _,hint in ipairs(W.sourceHints[item] or {}) do
        rows[#rows+1]={kind="Hint",group=hint.group,title=hint.title,detail=hint.detail,
            map=hint.map,instance=hint.instance}
    end
    if #rows==0 then
        local detail=W.boundScroll(item) and "No confirmed location for this bound recipe." or "Check a vendor or the Auction House."
        table.insert(rows, {title="No location on file",detail=detail,kind="Market"})
    end
    for _,row in ipairs(rows) do row.item=item end
    return rows
end

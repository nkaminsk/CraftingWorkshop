local _,W=...

-- Invert once. A reagent lookup should never walk every merchant or ask
-- the server for inventory. The bundled locations are hints, not quotes.
W.supplyIndex={}
for npc,shop in pairs(W.supplyVendors) do
    for id in pairs(shop.items) do
        W.supplyIndex[id]=W.supplyIndex[id] or {}
        W.supplyIndex[id][npc]=shop
    end
end
W.vials={[3371]=true,[3372]=true,[8925]=true,[18256]=true}
local cities={[1453]=true,[1454]=true,[1455]=true,[1456]=true,[1457]=true,[1458]=true}

local function before(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    if a.localMap~=b.localMap then return a.localMap end
    if a.city~=b.city then return a.city end
    if a.recent~=b.recent then return a.recent>b.recent end
    if a.title~=b.title then return a.title<b.title end
    return a.seller<b.seller
end

function W.vendorSources(id,here)
    local rows,seen={},{}
    local offers=W.vendorOffers(id) or {}
    local faction=UnitFactionGroup("player")
    local side=faction=="Horde" and "H" or faction=="Alliance" and "A"
    here=here or C_Map.GetBestMapForUnit("player")
    local function add(shop,observed,catalog)
        local name=shop.name or "Merchant"
        local map=shop.map
        local zone=shop.zone or W.zoneNames[map] or (map and W.zoneName(map)) or "Unknown area"
        local condition=shop.restriction or (shop.limited and "Limited stock")
        local status
        if condition then status=condition
        elseif observed then status=shop.seen and ("Seen "..date("%b %d",shop.seen)) or "Visited"
        else status="Reported" end
        local pin=shop.x and shop.y and shop.x>0 and shop.y>0 and {shop.x,shop.y} or nil
        -- An indoor visit can confirm a price without yielding a position.
        -- Reuse only the same seller's pin on this map, never as saved evidence.
        local fallback=not pin and catalog and catalog.map==map
        if fallback then pin={catalog.x,catalog.y} end
        rows[#rows+1]={item=id,kind="Vendor",method="Vendor",seller=name,observed=observed,
            title=zone,detail=name..(condition and " ("..condition..")" or ""),coords=name,
            map=map,points=pin,also=status,price=shop.price,condition=condition,
            reported=not observed,reportDate=shop.reportDate,reportedPin=fallback or nil,
            rank=shop.restriction and 4 or (shop.limited and 3 or (observed and 1 or 2)),
            recent=observed and (shop.seen or 0) or (shop.reportDate or ""),
            localMap=map~=nil and here==map,city=cities[map] or false}
        seen[name]=true
    end
    local scroll=W.scrollSources[id]
    local sellers=W.supplyIndex[id] or (scroll and scroll.vendors) or {}
    for npc,offer in pairs(offers) do
        if not offer.removed then
            local catalog=sellers[npc] or W.supplyVendors[npc] or (scroll and scroll.npc==npc and scroll)
            add(offer,true,catalog)
        end
    end
    for npc,shop in pairs(sellers) do
        if not offers[npc] and not seen[shop.name] and (shop.faction==side or shop.faction=="N") then
            add(shop,false)
        end
    end
    table.sort(rows,before)
    return rows
end

function W.supplyItems()
    local result={}
    local function include(id)
        if W.names[id] and not result[id] then
            result[id]={item=id,name=W.itemName(id),method="Vendor",uses={}}
        end
    end
    for id in pairs(W.supplyIndex) do include(id) end
    -- Keep discovered items searchable and trackable when their last
    -- seller retires. Filter removed sellers in vendorSources instead.
    for id in pairs(W.db.vendorOffers) do include(id) end
    for id in pairs(W.db.shops) do include(id) end
    for _,recipe in ipairs(W.recipes) do
        for _,mat in ipairs(recipe.mats) do
            local item=result[mat[1]]
            if item then item.uses[#item.uses+1]={recipe=recipe,ingredient=mat[1],quantity=mat[2]} end
        end
    end
    return result
end

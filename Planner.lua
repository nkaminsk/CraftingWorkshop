local _, W = ...
local floor, ceil, min = math.floor, math.ceil, math.min
local unlimited = math.huge

-- Reserve direct requirements before trying optional ways to make another
-- ingredient from them. Follow learned subcrafts, including nested ones,
-- without changing the order of ingredients shown in the recipe.
local function allocationOrder(recipe)
    if #recipe.mats<2 then return recipe.mats end
    if W.ingredientOrders[recipe.id] then return W.ingredientOrders[recipe.id] end
    local direct,visited,ordered = {},{},{}
    for _,mat in ipairs(recipe.mats) do direct[mat[1]]=mat end
    local function visit(id)
        if visited[id] then return end -- Transmutes can form cycles.
        visited[id]=true
        local options = W.byProduct[id]
        if options then
            for _,option in ipairs(options) do
                if W.learned(option) then
                    for _,mat in ipairs(option.mats) do visit(mat[1]) end
                end
            end
        end
        if direct[id] then ordered[#ordered+1]=direct[id] end
    end
    for _,mat in ipairs(recipe.mats) do visit(mat[1]) end
    W.ingredientOrders[recipe.id]=ordered
    return ordered
end

-- A bank-inclusive count already contains the bags. Never add it to the
-- carried count or reuse a saved bank estimate after moving items.
function W.planStock(id,includeBank)
    local bags = W.readBagCount(id)
    local ok,total = pcall(C_Item.GetItemCount,id,true,false,true,false)
    local bank
    if bags and ok and not (issecretvalue and issecretvalue(total)) and type(total)=="number"
        and total>=bags and total<math.huge and total==floor(total) then
        bank=total-bags
    end
    bags=bags or 0
    local have = bags + ((includeBank or not W.db.tracker.bagsOnly) and bank or 0)
    -- A finished item from the queue is set aside until the plan ends.
    -- Only the remaining units can supply other recipes.
    local reserved = min(have,W.db.reserved[id] or 0)
    return {item=id,bags=bags,bank=bank,have=have,used=0,reserved=reserved,
            available=have-reserved,availableBags=min(bags,have-reserved)}
end

-- Read the bank only for items reserved as final outputs. Tell readiness
-- checks how many units are spendable while still showing physical stock.
function W.bagSupply(id)
    if W.db.reserved[id] then
        local stock=W.planStock(id)
        return stock.availableBags,stock.bags,stock.reserved
    end
    local bags=W.bags(id)
    return bags,bags,0
end

-- A few materials have two producing recipes. Preserve first-use order
-- when the cheapest one runs out and later becomes available again.
local function addProducer(split,recipe,units)
    for _,part in ipairs(split) do
        if part.recipe==recipe then part.units=part.units+units return end
    end
    split[#split+1]={recipe=recipe,units=units}
end

-- A request can consume some listings, some crafted output and some vendor
-- stock. This same summary drives recipe tooltips and the final shopping list.
local function summary(amount, total, bought, vendor, made, recipe, source, first, estimated)
    local result = {
        price=total/amount, total=total, covered=bought, vendorUnits=vendor,
        craftUnits=made, first=first, origin=source, estimated=estimated,
    }
    -- An aggregate minimum can value a shopping goal, but cannot
    -- establish how many of the requested units are available to buy.
    if source==W.browseSource then
        result.estimated,result.covered,result.first=true,nil,nil
    end
    if made>0 then
        if bought+vendor>0 then
            result.origin = vendor==0 and "AH + craft" or (bought==0 and "Vendor + craft" or "Mixed supply")
            result.supplement = recipe
        else
            result.origin, result.recipe = "Craft", recipe
        end
    elseif vendor>0 then
        result.origin = bought>0 and "AH + vendor" or "Vendor"
    elseif result.first then
        result.origin = "AH average"
    end
    return result
end

-- Return only the next available price level. The next decision is made
-- when this supply or the supply for an intermediate runs out.
local function purchase(id, taken)
    local price, source = W.cachedPrice(id)
    local available = unlimited
    if price and (source=="AH scan" or source=="Item check") then
        local book = W.market.books[id]
        if book and not book[2] and W.market.owned[id] then
            price, source = nil, "Your listings"
        elseif book and book[2] then
            price = nil
            for i=1,#book,2 do
                if taken<book[i+1] then
                    price, available = book[i], book[i+1]-taken
                    break
                end
                taken = taken-book[i+1]
            end
            if not price then source = "Check supply" end
        end
    end
    local vendor = W.vendorPrice(id)
    if vendor and (not price or vendor<=price) then return vendor,"Vendor",unlimited end
    return price,source,available
end

-- A batch can be repeated at the same price only while all of its inputs
-- remain on the same level. Count repeated use of the same input once here.
local function repeatLimit(steps)
    local limit, limits = unlimited, {}
    for _, step in ipairs(steps) do
        if step.kind=="spare" then return 1 end
        if step.kind=="buy" or step.kind=="stock" then
            local key = step.kind=="buy" and step.id or -step.id
            local slot = limits[key]
            if not slot then
                slot = {available=step.available, used=0}
                limits[key] = slot
            end
            slot.used = slot.used+step.count
            if slot.available~=unlimited then
                limit = min(limit,floor(slot.available/slot.used))
                if limit<=1 then return 1 end
            end
        end
    end
    return limit
end

-- In make-first mode, choose a consistent learned route per item, even
-- without prices. Stop at a raw material instead of reversing a transmute
-- or requiring the very product the player has queued.
local function learnedRoutes(queue)
    local routes,inputs,order = {},{},{}
    local function include(recipe)
        local list = inputs[recipe.item] or {}
        for _,mat in ipairs(recipe.mats) do list[#list+1]=mat[1] end
        inputs[recipe.item]=list
    end
    local function requires(item,id,visited)
        if item==id then return true end
        if not inputs[item] or visited[item] then return false end
        visited[item]=true
        for _,input in ipairs(inputs[item]) do
            if requires(input,id,visited) then return true end
        end
        return false
    end
    local function visit(id)
        local options = W.byProduct[id]
        if not options or routes[id]~=nil then return end
        routes[id]=false
        for _,recipe in ipairs(options) do
            local usable = W.learned(recipe)
            if usable then
                for _,mat in ipairs(recipe.mats) do
                    if requires(mat[1],id,{}) then usable=false break end
                end
            end
            if usable then
                routes[id]=recipe
                include(recipe)
                for _,mat in ipairs(recipe.mats) do visit(mat[1]) end
                -- Record the route before inventory can move the first
                -- shortage for a shared part to a different queued recipe.
                order[#order+1]=recipe.id
                break
            end
        end
    end
    for _,recipe in ipairs(queue) do include(recipe) end
    for _,recipe in ipairs(queue) do
        for _,mat in ipairs(recipe.mats) do visit(mat[1]) end
    end
    return routes,order
end

-- A recipe's first batch may use stock while later batches require another
-- craft. Sort the committed totals by their inputs, not first occurrence.
local function craftOrder(crafts,made,trail,stock,routeOrder)
    local order,visiting,done = {},{},{}
    local function schedule(work)
        if done[work] then return true end
        if visiting[work] then return false end
        visiting[work]=true
        for _,mat in ipairs(work.recipe.mats) do
            local options = W.byProduct[mat[1]]
            if options then
                for _,option in ipairs(options) do
                    local dependency=made[option.id]
                    if dependency and not schedule(dependency) then return false end
                end
            end
        end
        visiting[work],done[work]=nil,true
        order[#order+1]={recipe=work.recipe,times=work.times}
        return true
    end
    -- Prefer one forge visit. Only reorder traversal roots so that a
    -- required non-mining input still runs before its smelt.
    local roots,parts={},{}
    local function include(work)
        if not work then return end -- Already covered by inventory.
        local group=work.recipe.job=="Mining" and roots or parts
        group[#group+1]=work
    end
    if routeOrder then
        for _,id in ipairs(routeOrder) do include(made[id]) end
    else
        for _,work in ipairs(crafts) do include(work) end
    end
    for _,work in ipairs(parts) do roots[#roots+1]=work end
    for _,work in ipairs(roots) do
        if not schedule(work) then
            -- Reciprocal conversions can both win against different prices.
            -- The original trail always puts inputs before their consumers.
            order={}
            for _,step in ipairs(trail) do
                if step.kind=="make" then
                    order[#order+1]={recipe=step.recipe,times=step.count}
                end
            end
            break
        end
    end
    local last={}
    for _,step in ipairs(order) do
        step.output=step.times*W.yield(step.recipe)
        step.extra=0
        last[step.recipe.item]=step
    end
    -- Only unconsumed excess from the final batch is a spare. Earlier
    -- batches may have supplied other recipes in the same plan.
    for id,step in pairs(last) do step.extra=stock[id] end
    return order
end

-- Keep purchases and leftover units local to one quote or one queue. Each
-- alternative recipe is tried against the current balances, then rolled
-- back. Only the selected path reserves stock and creates work orders.
local function allocator(inventory,routes,includeBank)
    local stock, value, bought, trail, path = {}, {}, {}, {}, {}
    local consume,protected,remaining,competing

    local function apply(step, scale)
        if scale and scale~=1 then
            step = {kind=step.kind,id=step.id,count=step.count*scale,price=step.price,
                    source=step.source,available=step.available,recipe=step.recipe}
        end
        local id = step.id
        if step.kind=="buy" then
            bought[id] = (bought[id] or 0)+step.count
        elseif step.kind=="stock" then
            stock[id] = stock[id]-step.count
        elseif step.kind=="spare" then
            stock[id],value[id] = stock[id]+step.count,step.price
        end
        trail[#trail+1] = step
    end

    local function undo(mark, keep)
        local steps = keep and {} or nil
        for i=#trail,mark+1,-1 do
            local step = trail[i]
            local id = step.id
            if step.kind=="buy" then
                bought[id] = bought[id]-step.count
            elseif step.kind=="stock" then
                stock[id],value[id] = stock[id]+step.count,step.price
            elseif step.kind=="spare" then
                stock[id] = stock[id]-step.count
            end
            if steps then steps[i-mark] = step end
            trail[i] = nil
        end
        return steps
    end

    local function quoteCraft(recipe, ceiling, times)
        local mark, cost = #trail, 0
        local output = W.yield(recipe)*times
        for _,mat in ipairs(allocationOrder(recipe)) do
            local part = consume(mat[1],mat[2]*times,true)
            if not part.total then undo(mark,false) return end
            cost = cost+part.total
            if ceiling and cost>=ceiling*output then undo(mark,false) return end
        end
        return cost/output,undo(mark,true)
    end

    local function make(recipe,times,left,price)
        local id,output = recipe.item,times*W.yield(recipe)
        apply({kind="make",id=id,count=times,recipe=recipe})
        if output>left then apply({kind="spare",id=id,count=output-left,price=price,recipe=recipe}) end
        return min(left,output)
    end

    -- A single craft may leave spares at several levels. Try a group that
    -- can use whole batches of those ingredients (two yields of two need
    -- four crafts). Its actual steps still have to pass the price and
    -- supply checks before the group can repeat.
    local function batchSize(steps,times)
        local size=1
        for _,step in ipairs(steps) do
            if step.kind=="spare" then
                size=size*W.yield(step.recipe)
                if size>=times then return times end
            end
        end
        return size
    end

    consume = function(id, quantity, trial)
        if path[id] then return {origin="Check inputs",shortage=true} end
        if stock[id]==nil then
            if inventory then inventory[id]=inventory[id] or W.planStock(id,includeBank) end
            stock[id],value[id] = inventory and inventory[id].available or 0,0
        end
        local available=stock[id]
        if competing and (competing.sources[id] or competing.block[id]) then available=0 end
        if protected and protected[id] then
            -- A cyclic conversion can use surplus stock, but must leave
            -- enough for the direct inputs still waiting to be assigned.
            available=available-(remaining and remaining[id] or 0)
            if available<quantity then return {origin="Check inputs",shortage=true} end
        end
        local held = min(quantity,available)
        local total = held*value[id]
        if held>0 then
            apply({kind="stock",id=id,count=held,available=available,price=value[id]})
        end
        local left = quantity-held
        if left<=0 then return {price=total/quantity,total=total,origin="On hand"} end

        -- Only the inventory pass receives routes. Unknown prices for
        -- leaves still create shopping goals, never a zero-cost estimate.
        if routes and routes[id] then
            local recipe=routes[id]
            local times=ceil(left/W.yield(recipe))
            for _,mat in ipairs(allocationOrder(recipe)) do consume(mat[1],mat[2]*times) end
            make(recipe,times,left,0)
            return
        end

        path[id] = true
        local orders,fromVendor,produced = 0,0,0
        local first,source,chosen,split,estimated
        local options = not routes and W.byProduct[id]
        local bulkFailed=false
        while left>0 do
            local price,origin,supply
            if not competing then price,origin,supply=purchase(id,bought[id] or 0) end
            local best,steps,attempted,quoted
            if options then
                for _,recipe in ipairs(options) do
                    if W.learned(recipe) then
                        attempted = true
                        -- If there is only one way to fill the rest, request
                        -- all batches together. This avoids simulating thousands
                        -- of partial batches when nested recipes have odd yields.
                        local output=W.yield(recipe)
                        local batches = not price and #options==1 and not bulkFailed and ceil(left/output) or 1
                        local ceiling=price
                        -- Buying just the last one or two units can cost less
                        -- than paying for a full batch and keeping its spares.
                        -- Keep per-unit comparisons for margins and shared parts.
                        if inventory and price and not best and not trial and not remaining
                            and left<output and supply>=left then
                            ceiling=price*left/output
                        end
                        local unit,actions = quoteCraft(recipe,ceiling,batches)
                        if not unit and batches>1 then
                            -- Work through the available supply without
                            -- retrying the entire shortage after each batch.
                            bulkFailed=true
                            batches = 1
                            unit,actions = quoteCraft(recipe,price,batches)
                        end
                        if unit then price,best,steps,quoted = unit,recipe,actions,batches end
                    end
                end
            end
            if not price then
                if competing then path[id]=nil return {uncovered=left} end
                local covered = quantity-left
                local reason = attempted and "Check inputs" or origin
                apply({kind="missing",id=id,count=left,source=reason})
                path[id] = nil
                return {origin=reason,covered=covered,first=first,shortage=attempted}
            end
            local amount
            if best then
                local output = W.yield(best)
                local times = ceil(left/output)
                if quoted==1 and times>1 then
                    local limit = repeatLimit(steps)
                    local group = limit==1 and batchSize(steps,times) or 1
                    if group>1 then
                        local bulk,actions = quoteCraft(best,nil,group)
                        if bulk and math.abs(bulk-price)<0.000001 then
                            steps,quoted,limit = actions,group,repeatLimit(actions)
                        end
                    end
                    times = quoted*min(floor(times/quoted),limit)
                end
                local repeats=floor(times/quoted)
                for _,step in ipairs(steps) do
                    if step.source==W.browseSource then estimated=true end
                    apply(step,repeats)
                end
                amount=make(best,times,left,price)
                -- Only allocate a breakdown when recipes actually differ.
                if chosen and chosen~=best then
                    split={{recipe=chosen,units=produced}}
                    chosen=nil
                end
                if split then addProducer(split,best,amount) else chosen=best end
                produced=produced+amount
            else
                amount = min(left,supply)
                apply({kind="buy",id=id,count=amount,available=supply,price=price,source=origin})
                if origin=="Vendor" then fromVendor = fromVendor+amount
                else
                    if orders==0 and (amount<left or produced>0) then first=amount end
                    orders,source = orders+amount,origin
                end
            end
            left = left-amount
            total = total+amount*price
        end
        path[id] = nil
        local result=summary(quantity,total,orders,fromVendor,produced,chosen,source,first,estimated)
        result.split=split
        return result
    end

    local function finish(routeOrder)
        local shopping,crafts,needs,made = {},{},{},{}
        for _,step in ipairs(trail) do
            if step.kind=="stock" then
                -- Stock can include spare output from a planned craft.
                -- Only already-owned units belong in a collection goal.
                local item=inventory[step.id]
                item.used=min(item.available,item.used+step.count)
            elseif step.kind=="make" then
                local recipe = step.recipe
                if not made[recipe.id] then
                    made[recipe.id] = {recipe=recipe,times=0}
                    crafts[#crafts+1] = made[recipe.id]
                end
                made[recipe.id].times = made[recipe.id].times+step.count
            elseif step.kind=="buy" or step.kind=="missing" then
                local item = needs[step.id]
                if not item then
                    item = {item=step.id,count=0,amount=0,vendor=0,covered=0}
                    needs[step.id] = item
                    shopping[#shopping+1] = item
                end
                item.count = item.count+step.count
                if step.kind=="missing" then item.missing=step.source
                else
                    item.amount = item.amount+step.count*step.price
                    if step.source=="Vendor" then item.vendor = item.vendor+step.count
                    elseif step.source==W.browseSource then item.source,item.covered=step.source,nil
                    else
                        item.covered = item.covered+step.count
                        if not item.low then item.low, item.source = step.price,step.source end
                        if step.price==item.low then item.atLow = (item.atLow or 0)+step.count end
                    end
                end
            end
        end
        for _,item in ipairs(shopping) do
            if item.missing then
                item.route = {origin=item.missing,covered=item.covered,first=item.atLow,
                              shortage=item.missing=="Check inputs"}
            else
                local first = item.atLow and item.atLow<item.count and item.atLow or nil
                item.route = summary(item.count,item.amount,item.covered,item.vendor,0,nil,item.source,first)
            end
        end
        -- Only committed steps contribute. Quoted but rejected crafting
        -- alternatives may have looked up inventory without using it.
        local targets={}
        for id,item in pairs(inventory) do
            local need=needs[id]
            item.missing=need and need.count or 0
            item.goal=item.used+item.missing
            if item.goal>0 then item.goal=item.goal+item.reserved end
            -- Do not cap actual holdings at the amount reserved for crafting.
            item.extra=math.max(0,item.have-item.goal)
            item.withdraw=math.max(0,item.used-item.availableBags)
            item.route=need and need.route
            if item.goal>0 then targets[#targets+1]=item end
        end
        local function alphabetical(a,b)
            local left,right=W.itemName(a.item),W.itemName(b.item)
            if left==right then return a.item<b.item end
            return left<right
        end
        table.sort(shopping,alphabetical)
        table.sort(targets,alphabetical)
        return shopping,crafts,targets,craftOrder(crafts,made,trail,stock,routeOrder)
    end
    -- The finished product is already on the path when pricing or
    -- collecting its inputs. A different goal may still use that item.
    local function allocate(id,quantity,product,blocked,direct,other)
        if not product then return consume(id,quantity) end
        path[product]=true
        protected,remaining=blocked,direct
        -- For competing conversions, cover the shortfall first with
        -- stock only this goal can use. Allow shared inputs and purchases
        -- for the rest. Both passes still exclude the finished product.
        if other then
            local shortfall=min(quantity,quantity+direct[id]-inventory[id].available)
            competing=other
            local pending=consume(id,shortfall).uncovered
            competing=nil
            quantity=quantity-shortfall+(pending or 0)
        end
        local result=quantity>0 and consume(id,quantity)
        protected,remaining=nil,nil
        path[product]=nil
        return result
    end
    return allocate,finish,trail
end

local function allocateInputs(recipe,count,consume)
    for _,mat in ipairs(allocationOrder(recipe)) do consume(mat[1],mat[2]*count,recipe.item) end
end

-- Compare one craft at a time. Reuse only the read-only stock snapshot
-- across alternatives. Each allocator keeps its own balances and purchases.
local function oneCraft(recipe,inventory)
    local routes,order
    if W.db.makeIntermediates then routes,order=learnedRoutes({recipe}) end
    local consume,finish,trail=allocator(inventory,routes,true)
    allocateInputs(recipe,1,consume)
    return trail,finish,order
end

-- A shallow auction book can leave a whole chain of conversions short
-- (scraps to Light Leather through Rugged Leather). Bound the supply of
-- each item once per list before trying detailed routes. Shared inputs
-- can only lower the bound. Leave cycles to the allocator.
local function maxSupply(id,inventory,allowPurchases)
    local item=inventory[id] or W.planStock(id,true)
    inventory[id]=item
    if item.limit then return item.limit end
    item.limit=unlimited
    local listed=0
    if allowPurchases then
        local price,_,amount=purchase(id,0)
        if price then
            -- Only an actual auction book limits the quantity. A vendor
            -- can cover the balance after any cheaper listings run out.
            if amount==unlimited or W.vendorPrice(id) then return unlimited end
            local book=W.market.books[id]
            for i=2,#book,2 do listed=listed+book[i] end
        end
    end
    local total=item.available+listed
    for _,recipe in ipairs(W.byProduct[id] or {}) do
        if W.learned(recipe) then
            local crafts=unlimited
            for _,mat in ipairs(recipe.mats) do
                crafts=min(crafts,floor(maxSupply(mat[1],inventory,allowPurchases)/mat[2]))
                if crafts==0 then break end
            end
            total=total+crafts*W.yield(recipe)
        end
    end
    item.limit=total
    return total
end

local function auctionFee(price)
    return floor(price*W.cut/100)
end

-- Value only what the character could list instead of crafting. A vendor
-- price or a cheaper recipe is a purchase option, never an auction bid.
function W.materialProceeds(id,count)
    local price=W.cachedPrice(id)
    if price then return (price-auctionFee(price))*count,price*count end
end

-- Keep the inventory shared by competing crafts read-only. Only units
-- this craft consumes from existing, unreserved stock can be sold.
local function saleRows(used,inventory)
    local rows={}
    for id,count in pairs(used) do
        local stock=inventory[id]
        rows[#rows+1]={item=id,used=count,available=stock.available,bags=stock.bags,bank=stock.bank,
            reserved=stock.reserved,withdraw=math.max(0,count-stock.availableBags),
            proceeds=W.materialProceeds(id,count)}
    end
    table.sort(rows,function(a,b)
        if a.proceeds~=b.proceeds then return a.proceeds>b.proceeds end
        return a.item<b.item
    end)
    return rows
end

function W.inventoryOffer(recipe,inventory,allowPurchases)
    for _,mat in ipairs(recipe.mats) do
        if maxSupply(mat[1],inventory,allowPurchases)<mat[2] then return end
    end
    local trail=oneCraft(recipe,inventory)
    local spend,used,estimated=0,{},false
    -- Like finish(), cap consumed stock at the original available count.
    -- The trail can also spend newly crafted spares on later steps.
    for _,step in ipairs(trail) do
        if step.kind=="missing" then return end
        if step.kind=="stock" then
            local available=inventory[step.id].available
            if available>0 then used[step.id]=min(available,(used[step.id] or 0)+step.count) end
        elseif step.kind=="buy" then
            spend=spend+step.count*step.price
            if step.source==W.browseSource or step.source=="Auctionator" then estimated=true end
        end
    end
    if not next(used) or (spend>0)~=allowPurchases then return end
    local cash=W.cachedEvaluation(recipe).totalNet-spend
    if cash<1e-8 and not allowPurchases then return end
    local offer={cash=cash,spend=spend,estimated=estimated}
    local resale,gross=0,0
    for id,count in pairs(used) do
        local net,amount=W.materialProceeds(id,count)
        if not net then
            if cash<1e-8 then return end
            offer.unpriced=id
            return offer
        end
        resale=resale+net
        gross=gross+amount
    end
    offer.resale=resale
    offer.advantage=math.abs(cash-resale)<1e-8 and 0 or cash-resale
    if allowPurchases and offer.advantage<0 then
        offer.sale=saleRows(used,inventory)
        offer.saleGross=gross
    end
    return offer
end

-- Only the selected recipe needs the full shopping list and craft order.
-- finish updates the targets, so it must have a private inventory.
function W.inventoryMaterials(recipe)
    local _,finish,order=oneCraft(recipe,{})
    local shopping,_,targets,steps=finish(order)
    local function priority(t)
        return t.missing>0 and 1 or t.withdraw>0 and 2 or 3
    end
    table.sort(targets,function(a,b)
        if priority(a)~=priority(b) then return priority(a)<priority(b) end
        if W.itemName(a.item)==W.itemName(b.item) then return a.item<b.item end
        return W.itemName(a.item)<W.itemName(b.item)
    end)
    return targets,steps,shopping
end

function W.forAmount(id, needed)
    W.expireQuotes()
    local consume = allocator(false)
    return consume(id,needed)
end

function W.cost(id)
    W.expireQuotes()
    if not W.costs[id] then W.costs[id] = W.forAmount(id,1) end
    return W.costs[id]
end

-- Keep depth-aware pricing for an actual shortfall, including an unknown
-- price if the supply is insufficient. At zero, quote one replacement.
function W.planQuote(target)
    return target.route or W.cost(target.item)
end

local function priceRecipe(recipe,count,consume,inputs)
    local price, source = W.cachedPrice(recipe.item)
    local output = W.yield(recipe)
    local units = output*count
    local result = {sell=price,source=source,yield=output,crafts=count,units=units,inputs={}}
    local sum = 0
    for _,mat in ipairs(allocationOrder(recipe)) do
        local need = mat[2]*count
        local route = inputs and inputs[mat[1]] or consume(mat[1],need,recipe.item)
        result.inputs[mat[1]] = route
        if not route.total then sum = nil
        elseif sum then sum = sum+route.total end
    end
    if sum then
        result.materialCost = sum
        result.cost = sum/units
        -- Unit division may put a mathematically integral cost a few
        -- floating-point steps above a whole copper.
        result.breakEven = floor((ceil(result.cost-1e-8)-1)*100/(100-W.cut))+1
    end
    if price then
        -- The AH quote and cut apply to one finished item. Scale those
        -- amounts by the output, never the materials already costed above.
        result.fee = auctionFee(price)
        result.net = price-result.fee
        result.totalSell = price*units
        result.totalNet = result.net*units
        if sum then
            result.profit = result.net-result.cost
            if math.abs(result.profit)<1e-8 then result.profit = 0 end
            result.totalProfit = result.profit==0 and 0 or result.totalNet-sum
            if result.cost>0 then result.roi = 100*result.profit/result.cost end
        end
    end
    return result
end

function W.cachedEvaluation(recipe)
    if not W.values[recipe.id] then
        local consume=allocator(false)
        W.values[recipe.id] = priceRecipe(recipe,1,consume)
    end
    return W.values[recipe.id]
end

function W.evaluate(recipe)
    W.expireQuotes()
    return W.cachedEvaluation(recipe)
end

-- Intermediate rows can serve multiple parent recipes. Quote the entire
-- step independently, keeping at most one batch size per recipe in cache.
function W.evaluateBatch(recipe,count)
    if count==1 then return W.evaluate(recipe) end
    W.expireQuotes()
    local value=W.batchValues[recipe.id]
    if not value or value.crafts~=count then
        local consume=allocator(false)
        value=priceRecipe(recipe,count,consume)
        W.batchValues[recipe.id]=value
    end
    return value
end

-- Group direct claims by ingredient. A conversion cannot use its own
-- finished product, so split off claims with a restricted set of sources.
local function requirements(queue,plan)
    local groups,byItem={},{}
    local direct={}
    for _,r in ipairs(queue) do
        for _,m in ipairs(r.mats) do direct[m[1]]=(direct[m[1]] or 0)+m[2]*plan[r.id] end
    end
    local function create(id,product)
        local group={block=product and {} or nil,id=id,needs={},items={},sources={}}
        local function visit(item)
            if item==product or group.sources[item] then return end
            -- A transmute may not borrow another goal's direct input
            -- to work its way back around the conversion cycle.
            if product and item~=id and direct[item] then
                group.block[item]=true
                return
            end
            group.sources[item]=true
            group.items[#group.items+1]=item
            local options=W.byProduct[item]
            if not options then return end
            for _,r in ipairs(options) do
                if W.learned(r) then
                    for _,m in ipairs(r.mats) do visit(m[1]) end
                end
            end
        end
        visit(id)
        local same=byItem[id] or {}
        byItem[id]=same
        same[#same+1]=group
        groups[#groups+1]=group
        return group
    end
    for _,r in ipairs(queue) do
        for _,m in ipairs(allocationOrder(r)) do
            local id=m[1]
            local group=byItem[id] and byItem[id][1] or create(id)
            if group.sources[r.item] then group=create(id,r.item) end
            group.needs[#group.needs+1]={recipe=r,count=m[2]*plan[r.id]}
        end
    end
    return groups,byItem,direct
end

-- Reserve direct inputs before potential subcrafts across the whole plan.
-- If two conversions can consume each other's ingredients, serve the one
-- with less available stock first. Margins never count owned items.
local function assign(groups,byItem,consume,inventory,direct)
    local done,counts,quotes={},{},{}
    local function count(group)
        if not inventory then return 0 end
        if not counts[group] then
            local total=0
            for _,id in ipairs(group.items) do
                inventory[id]=inventory[id] or W.planStock(id)
                total=total+inventory[id].available
            end
            counts[group]=total
        end
        return counts[group]
    end
    local function first(a,b)
        if not a.sources[b.id] then return true end
        if count(a)~=count(b) then return count(a)<count(b) end
        return #a.items<#b.items
    end
    local function reserve(group)
        if done[group] or #group.needs==0 then return end
        done[group]=true
        for _,id in ipairs(group.items) do
            local same=byItem[id]
            if same then
                for _,other in ipairs(same) do
                    if not done[other] and #other.needs>0 and first(other,group) then reserve(other) end
                end
            end
        end
        for _,need in ipairs(group.needs) do
            local recipe=need.recipe
            if direct then direct[group.id]=direct[group.id]-need.count end
            local competing
            if inventory and group.block and direct[group.id]>0 and inventory[group.id]
                and inventory[group.id].available<direct[group.id]+need.count then
                for _,other in ipairs(byItem[group.id]) do
                    if other~=group and other.block and #other.needs>0 then competing=other break end
                end
            end
            local result=consume(group.id,need.count,recipe.item,group.block,direct,competing)
            if not inventory then
                quotes[recipe]=quotes[recipe] or {}
                quotes[recipe][group.id]=result
            end
        end
    end
    for _,group in ipairs(groups) do reserve(group) end
    return quotes
end

-- An optional complete queue supports previews without changing saved goals.
function W.plan(withMargins,plan)
    plan=plan or W.db.plan
    W.expireQuotes()
    local queue,estimates = {},{}
    for id,count in pairs(plan) do
        if W.byID[id] and count>0 then queue[#queue+1] = W.byID[id] end
    end
    table.sort(queue,function(a,b) return a.id<b.id end)
    local routes,routeOrder
    if W.db.makeIntermediates then routes,routeOrder=learnedRoutes(queue) end
    local inventory={}
    local consume,finish = allocator(inventory,routes)
    local replacement = withMargins and allocator(false)
    local groups,byItem,direct,quotes
    if #queue>1 and (replacement or not routes) then
        groups,byItem,direct=requirements(queue,plan)
        if not routes then assign(groups,byItem,consume,inventory,direct) end
        if replacement then quotes=assign(groups,byItem,replacement) end
    end
    for _,recipe in ipairs(queue) do
        local count = plan[recipe.id]
        if replacement then estimates[recipe.id] = priceRecipe(recipe,count,replacement,quotes and quotes[recipe]) end
        if routes or not groups then allocateInputs(recipe,count,consume) end
    end
    local shopping,crafts,targets,steps = finish(routeOrder)
    return queue,shopping,crafts,estimates,targets,steps
end

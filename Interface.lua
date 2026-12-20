local _, W = ...
local UI = W.ui
local frame, browse, plan, sources, guide
local tabLabels = {"Opportunities","Crafting Plan","Gathering"}
local tab, sortKey, ascending = 1, "totalProfit", false
local current, material, planMaterial, planFocus
local headers = {}

-- The game supplies icons for trained professions. Native asset names
-- cover the full catalog, reference searches and early login.
local portraits={
    Alchemy="Trade_Alchemy", Blacksmithing="Trade_BlackSmithing", Cooking="INV_Misc_Food_15",
    Enchanting="Trade_Engraving", Engineering="Trade_Engineering", ["First Aid"]="Spell_Holy_SealOfSacrifice",
    Leatherworking="INV_Misc_ArmorKit_17", Mining="Trade_Mining", Tailoring="Trade_Tailoring",
    Fishing="Trade_Fishing", Herbalism="Spell_Nature_NatureTouchGrow", Skinning="INV_Misc_Pelt_Wolf_01",
    Workshop="INV_Misc_Book_09",
}

function UI.professionTexture(job)
    return W.professionIcons[job] or "Interface\\Icons\\"..portraits[job]
end

function UI.portrait(view,job)
    if not frame or not frame:IsShown() or not view:IsVisible() then return end
    if not portraits[job] then
        job=W.defaultJob==W.myJobs and W.jobOptions[2] or W.defaultJob
        if not portraits[job] then job="Workshop" end
    end
    local texture=UI.professionTexture(job)
    W.portraitJob=job
    if W.portraitTexture==texture then return end
    W.portraitTexture=texture
    if frame.SetPortraitToAsset then
        frame:SetPortraitToAsset(texture)
    else
        local portrait=frame.PortraitContainer and frame.PortraitContainer.portrait or frame.portrait
        if portrait and portrait.SetTexture then portrait:SetTexture(texture) end
    end
end

local function describeSupply(route,needed)
    if route.estimated then
        local label=route.origin==W.browseSource and "Browse estimate." or "Estimated ingredient cost."
        UI.line(label.." The seller and supply at this price are unknown.")
        return
    end
    if route.shortage then
        UI.line("An intermediate is missing prices or supply. Check its ingredients in the plan.")
        return
    end
    if route.origin=="Your listings" then
        UI.line("Your own auctions cannot supply this recipe.")
        return
    end
    if not route.first and not route.supplement and not route.split and route.origin~="Check supply" then return end
    if not route.price then
        UI.line(("Only %d of %d units priced. Check supply at the auctioneer."):format(route.covered,needed))
    elseif route.supplement or route.split then
        if route.covered>0 then UI.line(("Buy %d at auction."):format(route.covered)) end
        if route.vendorUnits>0 then UI.line(("Buy %d from a vendor."):format(route.vendorUnits)) end
        if route.split then
            for _,part in ipairs(route.split) do
                UI.line(("Craft %d with %s."):format(part.units,part.recipe.name))
            end
        else
            UI.line(("Craft %d with %s."):format(route.craftUnits,route.supplement.name))
        end
    elseif route.vendorUnits>0 then
        UI.line(("Average for %d auction and %d vendor units."):format(route.covered,route.vendorUnits))
    else
        UI.line(("Only %d at the lowest buyout. Cost averages the cheapest %d units."):format(route.first,needed))
    end
end

local function roiText(v)
    if v.roi==nil then return "—" end
    return ("%.1f%%"):format(v.roi)
end

local function scrollPayback(r,v)
    if not r.scroll or W.boundScroll(r.scroll) or W.learned(r) then return end
    local price = W.cost(r.scroll).price
    if price and v.totalProfit and v.totalProfit>0 then
        -- Fractional stack prices can place an exact payoff a few
        -- floating-point steps above an integer.
        return math.max(1,math.ceil(price*v.crafts/v.totalProfit-1e-8))
    end
end

local function comparisonText(offer,detail)
    local delta=offer.advantage
    if not delta then
        return detail and ("No AH price for "..W.itemName(offer.unpriced)) or W.money(nil)
    end
    if delta==0 then return detail and "Crafting and selling materials earn the same" or "Tie" end
    local craft=delta>0
    local color=craft and "|cff60e684" or "|cffffbf66"
    local action=craft and "Craft" or (detail and "Sell materials" or "Sell")
    local amount=W.money(math.abs(delta),not detail)
    return color..action..(detail and " for "..amount.." more" or " "..amount).."|r"
end

local function detailsTip(r, planned, offer)
    UI.itemTip(r.item)
    local v = planned or W.evaluate(r)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(r.job .. "  ·  " .. W.status(r))
    local color,label,chance=W.recipeSkill(r)
    if chance then
        UI.pair("Estimated skill-up chance",color..label.."|r")
    elseif label=="Train" then
        UI.line("Train the next profession rank to gain skill.")
    elseif label then
        UI.pair("Required skill",color..label.."|r")
    end
    UI.line(W.source(r))
    if r.station then UI.line("Requires "..r.station) end
    if r.tools then UI.line("Tools  "..r.tools) end
    if r.scroll and not W.learned(r) and not W.boundScroll(r.scroll) then
        local scroll = W.cost(r.scroll)
        UI.pair(W.itemName(r.scroll).." · "..scroll.origin,W.money(scroll.price))
        local crafts = scrollPayback(r,v)
        if crafts then UI.line(("Scroll pays back in %d crafts at this margin."):format(crafts)) end
    end
    GameTooltip:AddLine(" ")
    if planned then UI.line(("Plan · %d craft(s). Direct ingredients take priority over optional parts."):format(v.crafts)) end
    local units=v.units
    UI.pair("AH price each · "..W.quoteLabel(r.item,v.source), W.money(v.sell))
    UI.pair("Fee each ("..W.cut.."%)", W.money(v.fee))
    UI.pair("After fees each", W.money(v.net))
    if offer then
        if units>1 then UI.pair(("After fees for all %d"):format(units),W.money(v.totalNet)) end
        UI.pair("Buy missing materials",W.money(offer.spend))
        UI.pair("Craft net",W.money(offer.cash))
        UI.pair("Sell owned materials",W.money(offer.resale))
        UI.line(comparisonText(offer,true))
        UI.line("Both totals deduct auction fees. Selling counts only the materials you own and would use.")
        if offer.estimated then UI.line("Confirm quantities and prices at the auctioneer.") end
        return
    end
    for _, mat in ipairs(r.mats) do
        local route = v.inputs[mat[1]]
        local needed = mat[2]*v.crafts
        UI.pair(needed.." × "..W.itemName(mat[1]).." · "..route.origin,W.money(route.total))
        describeSupply(route,needed)
    end
    if units>1 then
        UI.pair(("Sale value for %d items"):format(units),W.money(v.totalSell))
        UI.pair(("Materials for %d items"):format(units),W.money(v.materialCost))
        UI.pair(("After fees for all %d"):format(units),W.money(v.totalNet))
        UI.pair("Total estimated profit",UI.priceColor(v.totalProfit))
    end
    UI.pair("Cost per item", W.money(v.cost))
    UI.pair("Estimated profit per item", UI.priceColor(v.profit))
    UI.pair("Break-even listing", W.money(v.breakEven))
    UI.pair("ROI · profit divided by cost",roiText(v))
    if not v.profit then UI.line("A dash means a price or enough supply is missing.") end
    if planned then
        UI.pair("Profit each for one craft alone",UI.priceColor(W.evaluate(r).profit))
        UI.line("Bags reduce purchases. Profit uses the cost to replace all materials.")
    end
end

local function clearMaterial()
    material = nil
    sources.rows.offset = 0
end

local function selectRecipe(recipe)
    W.db.selected = recipe.id
    clearMaterial()
    W.refresh()
end

local function jump(recipe)
    W.db.job, W.db.filter = recipe.job, W.filters[1]
    browse.jobs:GenerateMenu()
    browse.filters:GenerateMenu()
    browse.search:SetText("")
    browse.pickFirst = false
    browse.revealID = recipe.id
    W.db.selected = recipe.id
    clearMaterial()
    W.setTab(1)
    for i, row in ipairs(browse.rows.data) do
        if row.recipe == recipe then
            browse.rows.offset = i-(W.db.byCategory and 2 or 1)
            browse.rows:draw()
            break
        end
    end
end

local function sourceTitle(entry)
    if entry.kind=="Zone" or entry.seller then return W.zoneLabel(entry.title,entry.map) end
    return entry.title
end

local function sourceTip(row)
    local entry = row.entry
    GameTooltip:SetText(sourceTitle(entry))
    UI.line(entry.detail)
    if entry.seller then
        if entry.reported then
            local stamp=entry.reportDate and "  ·  "..entry.reportDate or ""
            UI.line("Community report"..stamp..". Stock can change.")
        else UI.line(entry.also) end
        if entry.price then UI.pair("Last seen per item",W.money(entry.price)) end
    end
    if entry.recipe then
        UI.line(W.source(entry.recipe))
        UI.line("Click to view the intermediate recipe.")
    elseif entry.map then
        if entry.points and #entry.points >= 2 then
            local coords = {}
            for i=1,#entry.points,2 do
                table.insert(coords, ("%.1f, %.1f"):format(entry.points[i]*100,entry.points[i+1]*100))
            end
            UI.line(table.concat(coords,"  /  "))
            UI.line("Set waypoint marks the next point. Click the row to open the map too.")
        else UI.line("Click to open the zone map.") end
    end
    if entry.kind=="Zone" and entry.also and entry.also~="" then
        UI.line("Also needed here · "..entry.also)
    end
    if entry.kind=="Mob" then
        UI.line("Observed drops  ·  "..entry.rate)
        if entry.points then UI.line("Approximate location from reported kills.") end
        UI.line("Small samples can be unreliable.")
    end
    if entry.kind=="Zone" or entry.kind=="Mob" then
        UI.pair("Estimated savings per unit",W.money(sources.savings))
        if not sources.savings then
            UI.line("A current price and enough supply are needed to estimate savings.")
        elseif sources.covered then
            UI.line("Your goal is met. This is the cost to replace one item. Extra items do not increase plan profit.")
        else
            UI.line("Average cost avoided if you gather the needed units. Travel and gathering time are excluded.")
        end
    end
end

local function createSources()
    sources = UI.box(frame,10,419,1050,159)
    sources.heading = UI.label(sources,14,8,261,23,"GameFontNormalLarge")
    sources.info = UI.label(sources,14,34,260,36,"GameFontHighlightSmall")
    sources.info:SetWordWrap(true)
    sources.value = UI.label(sources,14,72,260,20,"GameFontNormal")
    sources.hint = UI.label(sources,14,94,262,22,"GameFontDisableSmall")
    UI.label(sources,293,8,208,20,"GameFontNormalSmall","Location or source")
    sources.method=UI.label(sources,491,8,217,20,"GameFontNormalSmall","How to get it")
    sources.also = UI.label(sources,716,8,270,20,"GameFontNormalSmall")
    sources.rows = UI.list(sources,286,31,756,4,28,function(row)
        row.title = UI.label(row,7,0,194,27,"GameFontHighlight")
        row.detail = UI.label(row,205,0,219,27,"GameFontHighlightSmall")
        row.also = UI.label(row,430,0,154,27,"GameFontNormalSmall")
        row.waypoint=W.waypointButton(row,589,2,110)
        row.infoButton = UI.hit(row,705,3,21,21,function(self) self:GetScript("OnEnter")(self) end)
        UI.tip(row.infoButton,function() sourceTip(row) end)
        UI.background(row.infoButton,0.28,0.25,0.18,0.55)
        UI.label(row.infoButton,0,0,21,21,"GameFontNormal","i","CENTER")
        row:SetScript("OnClick",function(self)
            local entry = self.entry
            if entry.recipe then jump(entry.recipe)
            elseif entry.map then W.pin(entry) end
        end)
    end,function(row,entry)
        local pin=W.canWaypoint(entry)
        row.waypoint:SetShown(pin)
        row.also:SetSize(pin and 154 or 270,27)
        row.detail:SetSize((entry.rate or (entry.also and entry.also~="")) and 219 or (pin and 380 or 495),27)
        UI.priceText(row.title,sourceTitle(entry))
        UI.priceText(row.detail,entry.seller or entry.detail)
        local also=entry.rate or entry.also or ""
        if pin and #also>25 and entry.matches and entry.matches>1 then
            also=also:match("^[^,]+").." +"..(entry.matches-1)
        end
        row.also:SetText(also)
    end)
end

local function showSources(recipe,item,target,shopping)
    sources.heading:SetText(item and W.itemName(item) or "Reagent sources")
    local rows = item and W.findSources(recipe,item,shopping) or {}
    local hint,location,overlap,gatherable,drops
    for _,entry in ipairs(rows) do
        if entry.map then location=true end
        if entry.kind=="Mob" then drops=true end
        if entry.kind=="Zone" or entry.kind=="Mob" then gatherable=true end
        if entry.matches and entry.matches>0 then overlap=true end
    end
    -- The plan quote still values one replacement when nothing is missing.
    local route = item and (target and W.planQuote(target) or recipe and W.evaluate(recipe).inputs[item] or W.cost(item))
    sources.savings = route and W.gatherSavings(item,route)
    sources.covered = target and target.missing==0
    local value = ""
    if gatherable then
        value="Gathering saves  "..W.money(sources.savings)..(sources.savings and " each" or "")
    end
    if W.boundScroll(item) then
        hint="This recipe binds on pickup."
    elseif target and target.manual then
        hint="Tracked from Gathering.\n"..target.bags.." in bags  ·  "..(target.bank or "?").." in bank"
    elseif sources.covered then
        hint=target.withdraw>0 and ("Withdraw "..target.withdraw.." from your bank.") or "Goal met in bags."
        local progress=target.extra>0 and ("Need 0  ·  "..target.extra.." extra") or "Need 0"
        if gatherable then hint=hint.."\n"..progress else value=progress end
    elseif item then
        hint = route.origin.."  "..W.money(route.price).." each"
        if sources.savings then
            if route.origin=="AH scan" or route.origin=="Item check" or route.origin=="AH average"
                or route.origin=="Auctionator" or route.origin==W.browseSource then
                hint = W.quoteLabel(item,route.origin)
            else
                hint = route.origin.."  ·  Replacement cost"
            end
        elseif route.shortage then hint = "Check the inputs for this intermediate."
        elseif route.origin=="Your listings" then hint = "Only your own buyouts were found."
        elseif route.origin=="Check supply" then hint = "Only "..route.covered.." units priced. Check supply."
        elseif not route.price then hint = route.origin..". Check prices at an auctioneer." end
        if W.vendors[item] and not W.db.shops[item] then hint=hint.."\nBase vendor price before discounts." end
    end
    sources.info:SetText(hint or "Select a reagent to find its sources.")
    UI.priceText(sources.value,value)
    sources.hint:SetText(rows[1] and rows[1].creature and "Click a zone to open its map."
        or location and "Click a location to open the map." or "")
    local vendor=rows[1] and rows[1].seller
    sources.method:SetText(vendor and "Merchant" or drops and "Source or area" or "How to get it")
    sources.also:SetText(vendor and "Stock information" or overlap and (drops and "Also needed / Observed drops" or "Also needed here")
        or drops and "Observed drops" or "")
    sources.rows:set(rows,"Select a reagent or recipe.")
end

-- Searching temporarily opens the matching branches, without changing
-- the character's normal tree. Folding only rebuilds the visible rows.
local function closedGroups()
    if browse.search:GetText()~="" then return browse.searchClosed end
    if type(W.db.closedCategories)~="table" then W.db.closedCategories={} end
    return W.db.closedCategories
end

local function recipeRows()
    local groups=W.db.byCategory and not browse.ranked
    local results=browse.results
    local data=groups and W.categoryRows(results,closedGroups(),browse.revealID) or results
    browse.revealID=nil
    browse.group:SetText(groups and "Flat list" or "Categories")
    browse.group:SetShown(not browse.ranked)
    browse.fold:SetShown(groups==true)
    browse.hint:SetSize(browse.ranked and 550 or 342,22)
    local count=#results..(#results==1 and " recipe" or " recipes")
    browse.hint:SetText(count.."  ·  "..(W.db.filter=="Buy missing"
        and "One craft per row. Net gold deducts fees and purchases. Rows can share stock."
        or browse.ranked
        and "Craft net deducts fees and purchases. Sell compares your materials after fees."
        or "|cffffcd64*|r Unlearned  ·  ? Unchecked"))
    if groups then
        local open=false
        for _,entry in ipairs(data) do
            if entry.category and not entry.collapsed then open=true break end
        end
        browse.collapseAll=open
        browse.fold:SetText(open and "Collapse all" or "Expand all")
        browse.fold:SetEnabled(#data>0)
    end
    return data
end

local function showRecipeRows(data)
    local empty="No matching recipes. Open your profession to check learned recipes, or change the filters."
    if W.db.filter=="Buy missing" then
        empty="No matches using both owned and missing materials. Check your bags and bank, open your profession and run Workshop Scan."
    elseif browse.ranked then
        empty="No learned recipe can earn gold without purchases. Check your bags and bank, open your profession and run Workshop Scan."
    end
    browse.rows:set(data,empty)
end

local function toggleGroup(entry)
    local closed=closedGroups()
    closed[entry.key]=not entry.collapsed or nil
    local rows=recipeRows()
    if entry.collapsed then
        for i,row in ipairs(rows) do
            if row.key==entry.key then
                browse.rows.offset=math.max(browse.rows.offset,i+math.min(3,entry.count)-#browse.rows.rows)
                break
            end
        end
    end
    showRecipeRows(rows)
end

local function foldCategories()
    local closed=closedGroups()
    for _,entry in ipairs(W.categoryRows(browse.results,{})) do
        if entry.category then closed[entry.key]=browse.collapseAll or nil end
    end
    browse.rows.offset=0
    showRecipeRows(recipeRows())
end

local function saleTip(recipe,offer)
    local lead=offer.sale[1]
    UI.itemTip(lead.item)
    UI.line("Instead of crafting "..recipe.name)
    for _,entry in ipairs(offer.sale) do
        UI.pair(entry.used.." × "..W.itemName(entry.item),W.money(entry.proceeds))
    end
    UI.pair("Sell after fees",W.money(offer.resale))
    UI.pair("Craft after fees and purchases",W.money(offer.cash))
    UI.line(comparisonText(offer,true))
end

local recipeHeight=23
local function makeRecipeRow(row)
    local function cell(x,width,align,font)
        return UI.label(row,x,0,width,recipeHeight,font or "GameFontHighlightSmall","",align)
    end
    row.icon = UI.icon(row,12,2,19)
    row.title = cell(36,234)
    row.context=UI.label(row,36,15,205,14,"GameFontDisableSmall")
    row.output = cell(36,24,"LEFT","GameFontNormalSmall")
    row.status = cell(0,12,"CENTER","GameFontNormal")
    row.skill = cell(224,47,"RIGHT")
    row.sell = cell(274,84,"RIGHT")
    row.cost = cell(360,82,"RIGHT")
    row.profit = cell(444,87,"RIGHT")
    row.band=UI.background(row,0.45,0.32,0.13,0.4)
    row.category=cell(9,420,"LEFT","GameFontNormal")
    row.count=cell(433,89,"RIGHT","GameFontNormalSmall")
    UI.iconTip(row,function(self)
        local e=self.entry
        if e.offer and e.offer.sale then return saleTip(e.recipe,e.offer) end
        detailsTip(e.recipe,nil,e.offer)
    end)
    row:SetScript("OnClick",function(self)
        if self.entry.category then toggleGroup(self.entry)
        else selectRecipe(self.entry.recipe) end
    end)
end

local function paintRecipe(row, entry)
    local header=entry.category==true
    local sale=entry.offer and entry.offer.sale
    row.context:SetShown(sale~=nil)
    if row.header~=header then
        row.header=header
        row.band:SetShown(header)
        row.category:SetShown(header)
        row.count:SetShown(header)
        row.icon:SetShown(not header)
        row.iconButton:SetShown(not header)
        row.title:SetShown(not header)
        row.status:SetShown(not header)
        row.sell:SetShown(not header)
        row.cost:SetShown(not header)
        row.profit:SetShown(not header)
    end
    if header then
        row.skill:Hide()
        row.output:Hide()
        row.selection:Hide()
        local indent=entry.depth==0 and "" or "      "
        row.category:SetText(indent..(entry.collapsed and "[+]  " or "[-]  ")..entry.name)
        row.count:SetText(entry.count..(entry.count==1 and " recipe" or " recipes"))
        return
    end
    local r, v = entry.recipe, entry.value
    local lead=sale and sale[1]
    UI.itemIcon(row.icon,lead and lead.item or r.item)
    local color,label
    if not sale then color,label=W.recipeSkill(r) end
    local count=lead and lead.used or v.yield
    local multiple=count>1
    row.output:SetShown(multiple)
    if multiple then UI.priceText(row.output,count.."×") end
    local inset=multiple and (count<10 and 18 or 26) or 0
    local height=sale and 15 or row:GetHeight()
    UI.place(row.title,36+inset,0,(not label and 234 or tonumber(label) and 210 or 188)-inset-browse.compareSpace,height)
    row.output:SetSize(24,height)
    if sale then
        local more=#sale>1 and (" + "..(#sale-1).." more") or ""
        UI.priceText(row.title,W.itemName(lead.item)..more)
        UI.priceText(row.context,r.name)
    else
        UI.priceText(row.title,color and color..r.name.."|r" or r.name)
    end
    row.skill:SetShown(label~=nil)
    if label then row.skill:SetText(color..label.."|r") end
    local status=W.status(r)
    row.status:SetText(status=="Unlearned" and "|cffffcd64*|r" or status=="Unchecked" and "|cffaaaaaa?|r" or "")
    if entry.offer then
        UI.priceText(row.sell,sale and "—" or W.money(entry.offer.spend>0 and entry.offer.spend or v.totalSell))
        UI.priceText(row.cost,comparisonText(entry.offer))
        UI.priceText(row.profit,W.money(sale and entry.offer.resale or entry.offer.cash))
    else
        UI.priceText(row.sell,W.money(v.totalSell))
        UI.priceText(row.cost,W.money(v.materialCost))
        UI.priceText(row.profit,UI.priceColor(v.totalProfit))
    end
    row.selection:SetShown(current == r)
end

local function inventoryTip(entry)
    UI.itemTip(entry.item)
    if entry.craft then
        UI.pair("Craft first",entry.count.." × "..entry.craft.name)
        UI.pair("Output",tostring(entry.output))
        return
    end
    if entry.proceeds then
        local price,source=W.price(entry.item)
        UI.pair("AH each · "..W.quoteLabel(entry.item,source),W.money(price))
    else
        UI.pair("From stock and purchases",tostring(entry.used+entry.missing))
    end
    UI.pair("Bags",tostring(entry.bags))
    UI.pair("Bank",entry.bank and tostring(entry.bank) or "Unknown")
    if entry.used>0 then
        local proceeds=entry.proceeds or W.materialProceeds(entry.item,entry.used)
        UI.pair("Sell "..entry.used.." after fees",W.money(proceeds))
    end
    if entry.reserved>0 then UI.pair("Reserved",tostring(entry.reserved)) end
    if entry.withdraw>0 then UI.pair("Withdraw",tostring(entry.withdraw)) end
    if entry.route then
        UI.pair("Buy "..entry.missing.." · "..entry.route.origin,W.money(entry.route.total))
        describeSupply(entry.route,entry.missing)
    end
    UI.line("Click to see sources.")
end

local function makeMaterial(row)
    row.icon = UI.icon(row,3,2,20)
    row.title = UI.label(row,28,0,149,24,"GameFontHighlightSmall")
    row.stock = UI.label(row,181,0,43,24,"GameFontHighlightSmall","","RIGHT")
    row.price = UI.label(row,228,0,75,24,"GameFontHighlightSmall","","RIGHT")
    row.origin = UI.label(row,310,0,109,24,"GameFontNormalSmall")
    UI.iconTip(row,function(self)
        if self.entry.item then return inventoryTip(self.entry) end
        local id, quantity = self.entry[1], self.entry[2]
        UI.itemTip(id)
        local route = W.evaluate(current).inputs[id]
        local ah, source = W.price(id)
        local available,carried=W.bagSupply(id)
        UI.line(("Need %d per craft. In bags  %d"):format(quantity,carried))
        if available<carried then UI.line(("%d set aside for finished crafts."):format(carried-available)) end
        UI.pair(W.quoteLabel(id,source),W.money(ah))
        if W.vendorPrice(id) then UI.pair("Vendor",W.money(W.vendorPrice(id))) end
        if route.recipe then UI.pair("Make "..route.recipe.name, W.money(route.price)) end
        describeSupply(route,quantity)
        UI.line("Click for gathering locations and sources.")
    end)
    row:SetScript("OnClick",function(self)
        material = self.entry.item and W.trackingKey(self.entry) or self.entry[1]
        sources.rows.offset = 0
        W.refresh()
    end)
end

local function inventoryAction(entry)
    if entry.craft then return "Craft ×"..entry.count end
    if entry.missing==0 then
        return entry.withdraw>0 and ("Withdraw "..entry.withdraw) or "In bags"
    end
    local source=entry.route.origin
    if entry.withdraw>0 then source="Withdraw "..entry.withdraw
    elseif source=="AH + vendor" then source="AH + NPC"
    elseif source~="Vendor" then source="AH" end
    return "Buy "..entry.missing.." · "..source
end

local function paintMaterial(row, mat)
    local id = mat.item or mat[1]
    UI.itemIcon(row.icon,id)
    local need=mat[2] or (mat.craft and mat.missing or mat.used+(mat.missing or 0))
    row.title:SetText((need>1 and need.." × " or "")..W.itemName(id))
    row.selection:SetShown(material==(mat.item and W.trackingKey(mat) or id))
    if mat.proceeds then
        row.stock:SetText(tostring(mat.available))
        UI.priceText(row.price,W.money(mat.proceeds))
        local bank=mat.withdraw>0 and (" · Bank "..mat.withdraw) or ""
        UI.priceText(row.origin,"Sell "..mat.used..bank)
        return
    end
    if mat.item then
        row.stock:SetText(mat.craft and "" or W.goalColor(mat)..mat.available.."|r")
        UI.priceText(row.price,mat.route and W.money(mat.route.total) or "")
        UI.priceText(row.origin,inventoryAction(mat))
        return
    end
    local available,count=W.bagSupply(id)
    row.stock:SetText((available>=mat[2] and "|cff91df9a" or "|cffbac4ce")..count.."|r")
    local route = W.evaluate(current).inputs[id]
    UI.priceText(row.price,W.money(route.price))
    local spot = W.spots[id] and W.spots[id][1]
    local source
    if route.first or route.supplement or route.split or route.origin=="Your listings" or route.origin=="Check supply" then source = route.origin
    elseif route.recipe then source = "Craft"
    elseif route.origin=="Vendor" then source = "Vendor"
    elseif spot then source = spot.method
    elseif W.drops[id] then source = "Mob drops"
    elseif W.byProduct[id] then source = "Recipe"
    else source = "Auction House" end
    UI.priceText(row.origin,source)
end

local function createDetails()
    local right = UI.box(browse,592,70,468,343)
    browse.right = right
    local function selectedRecipe()
        local sale=browse.offer and browse.offer.sale
        return current,sale and sale[1].item or 0
    end
    local title = UI.hit(right,10,9,446,40,function()
        if browse.offer and browse.offer.sale then jump(current)
        elseif not W.browseOnly(current) then W.openRecipe(current) end
    end)
    title.icon = UI.icon(title,3,2,36)
    right.icon = title.icon
    local portrait = UI.iconTip(title,function()
        if browse.offer and browse.offer.sale then return saleTip(current,browse.offer) end
        detailsTip(current,nil,browse.offer)
    end)
    UI.guardClick(title,selectedRecipe,portrait)
    right.name = UI.label(title,47,0,394,21,"GameFontNormalLarge")
    right.status = UI.label(title,47,21,394,18,"GameFontHighlightSmall")
    local source = UI.hit(right,12,51,444,29,function()
        if current.scroll and not W.learned(current) then
            material=current.scroll
            sources.rows.offset=0
            W.refresh()
        end
    end)
    UI.guardClick(source,selectedRecipe)
    right.source = UI.label(source,1,0,440,29,"GameFontNormalSmall")
    right.source:SetWordWrap(true)
    local summary = UI.place(CreateFrame("Frame",nil,right),12,83,444,25)
    UI.background(summary,0.22,0.35,0.5,0.35)
    right.profit = UI.label(summary,6,0,166,25,"GameFontHighlightSmall")
    right.roi = UI.label(summary,175,0,103,25,"GameFontHighlightSmall","","CENTER")
    right.net = UI.label(summary,280,0,157,25,"GameFontHighlightSmall","","RIGHT")
    UI.label(right,16,112,171,20,"GameFontNormalSmall","Reagent")
    right.stockLabel=UI.label(right,188,112,48,20,"GameFontNormalSmall","In bags","RIGHT")
    right.costLabel=UI.label(right,241,112,74,20,"GameFontNormalSmall","Cost each","RIGHT")
    right.actionLabel=UI.label(right,322,112,109,20,"GameFontNormalSmall","Where to get it")
    right.mats = UI.list(right,12,135,445,6,24,makeMaterial,paintMaterial)
    right.math = UI.place(CreateFrame("Frame",nil,right),12,282,444,21)
    right.mathText = UI.label(right.math,2,0,440,21,"GameFontNormalSmall")
    right.payback = UI.label(right,14,307,209,24,"GameFontHighlightSmall")
    right.held = UI.label(right,14,307,209,24,"GameFontHighlightSmall")
    right.open = UI.button(right,228,307,111,"Profession",function() W.openRecipe(current) end,selectedRecipe)
    right.view = UI.button(right,344,307,113,"View recipe",function() jump(current) end,selectedRecipe)
    right.add = UI.button(right,344,307,113,"Add to plan",function()
        W.changePlan(current.id,1)
        W.note(current.name.." added to the plan.")
    end,selectedRecipe)
end

local function drawSale(right,r,offer)
    local rows=offer.sale
    local lead=rows[1]
    local selected
    local gross=offer.saleGross
    for _,entry in ipairs(rows) do
        if entry.item==material then selected=entry end
    end
    if not selected then
        material=lead.item
        sources.rows.offset,right.mats.offset=0,0
    end
    UI.itemIcon(right.icon,lead.item)
    local more=#rows>1 and (" + "..(#rows-1).." more") or ""
    UI.priceText(right.name,"Sell "..lead.used.." × "..W.itemName(lead.item)..more)
    UI.priceText(right.status,"Instead of crafting "..r.name)
    right.source:SetText(comparisonText(offer,true).."\nOnly the materials you already own for one craft.")
    UI.priceText(right.profit,"Sell net  "..W.money(offer.resale))
    UI.priceText(right.roi,"Fee  "..W.money(gross-offer.resale))
    UI.priceText(right.net,"Craft net  "..W.money(offer.cash))
    right.stockLabel:SetText("Have")
    right.costLabel:SetText("After fees")
    right.actionLabel:SetText("Action")
    right.mats:set(rows)
    UI.priceText(right.mathText,"Sell  "..W.money(gross).."     AH fee  "..W.cut.."%     Purchases avoided  "..W.money(offer.spend))
    right.held:SetText("Bags + personal bank")
    showSources(nil,material)
end

local function drawInventory(right,r,v,offer)
    local targets,steps,shopping=W.inventoryMaterials(r)
    local rows=W.materialRows(targets,steps)
    local selected,unknown
    for _,entry in ipairs(rows) do
        if W.trackingKey(entry)==material then selected=entry end
        if not entry.craft and not entry.bank then unknown=true end
    end
    if not selected then
        selected=rows[1]
        material=selected and W.trackingKey(selected)
        sources.rows.offset=0
        right.mats.offset=0
    end
    local hint="Bags + bank  ·  One craft"
    if unknown then hint=hint.."  ·  Some bank counts unavailable"
    elseif W.db.tracker.bagsOnly then hint=hint.."  ·  Plan is set to bags only"
    elseif offer.estimated then hint=hint.."  ·  Check AH supply"
    elseif r.station or r.tools then hint=hint.."  ·  "..(r.station or r.tools) end
    right.source:SetText(comparisonText(offer,true).."\n"..hint)
    UI.priceText(right.profit,"Craft net  "..W.money(offer.cash))
    UI.priceText(right.roi,"Buy  "..W.money(offer.spend))
    UI.priceText(right.net,"Sell mats  "..W.money(offer.resale))
    UI.priceText(right.mathText,"Sale  "..W.money(v.totalSell).."     After fees  "..W.money(v.totalNet)
        .."     AH fee  "..W.money(v.fee*v.units))
    right.mats:set(rows)
    showSources(nil,selected and selected.item,selected and not selected.craft and selected or nil,shopping)
end

local function drawDetails()
    local right = browse.right
    right:SetShown(current ~= nil)
    if not current then showSources(nil,nil) return end
    local r=current
    local status=W.status(r)
    local selling=browse.offer and browse.offer.sale~=nil or false
    right.open:SetShown(not selling)
    right.add:SetShown(not selling)
    right.view:SetShown(selling)
    right.payback:SetShown(not selling and status~="Learned")
    right.held:SetShown(selling or status=="Learned")
    if selling then return drawSale(right,r,browse.offer) end
    local v=W.evaluate(r)
    UI.itemIcon(right.icon,r.item)
    UI.priceText(right.name,(v.yield>1 and ("×"..v.yield.."  ") or "")..r.name)
    UI.priceText(right.status,r.job..(r.skill and " "..r.skill or "").."  ·  "..status..
        (v.yield>1 and ("  ·  |cffffd1001 craft makes "..v.yield.."|r") or ""))
    right.stockLabel:SetText(browse.offer and "Have" or "In bags")
    right.costLabel:SetText(browse.offer and "Buy cost" or "Cost each")
    right.actionLabel:SetText(browse.offer and "Action" or "Where to get it")
    if status=="Learned" then right.held:SetText("In bags  "..W.bags(r.item)) end
    right.add:SetEnabled((W.db.plan[r.id] or 0)<9999)
    right.open:SetEnabled(not W.browseOnly(r) and not InCombatLockdown())
    if browse.offer then return drawInventory(right,r,v,browse.offer) end
    local caption = W.source(r)
    if status=="Learned" then
        caption = r.station or r.tools
        if not caption then
            caption = W.matches(r,"In bags") and "You have all reagents for one craft." or "Missing reagents for one craft."
        end
    end
    right.source:SetText(caption)
    UI.priceText(right.profit,"Profit per craft  "..UI.priceColor(v.totalProfit))
    UI.priceText(right.roi,"ROI  "..roiText(v))
    UI.priceText(right.net,"After fees  "..W.money(v.totalNet))
    right.mats:set(r.mats)
    if v.yield>1 then
        UI.priceText(right.mathText,"AH each  "..W.money(v.sell).."       Cost each  "..W.money(v.cost)
            .."       Profit each  "..UI.priceColor(v.profit))
    else
        UI.priceText(right.mathText,"AH fee  "..W.money(v.fee).."       Break-even  "..W.money(v.breakEven))
    end
    local crafts = scrollPayback(r,v)
    local info = v.source
    if r.scroll and status~="Learned" then
        if W.boundScroll(r.scroll) then info="Recipe binds on pickup"
        elseif crafts then info="Scroll pays back in "..crafts.." crafts"
        else info="Scroll  "..W.money(W.cost(r.scroll).price) end
    elseif v.sell then info = W.quoteLabel(r.item,v.source) end
    UI.priceText(right.payback,info)
    showSources(r,material)
end

local function resetBrowse()
    browse.rows.offset = 0
    browse.pickFirst = true
    W.refresh()
end

local function createBrowse()
    browse = CreateFrame("Frame",nil,frame)
    browse:SetAllPoints()
    browse.search = UI.place(CreateFrame("EditBox",nil,browse,"SearchBoxTemplate"),75,35,180,23)
    browse.search:SetAutoFocus(false)
    browse.search:SetMaxLetters(72)
    browse.searchClosed={}
    browse.search:HookScript("OnTextChanged",function()
        browse.searchClosed={}
        if browse.rows then resetBrowse() end
    end)
    browse.search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    browse.jobs = UI.dropdown(browse,268,34,153,"job",W.jobOptions,resetBrowse)
    browse.filters = UI.dropdown(browse,427,34,149,"filter",W.filters,resetBrowse)
    local left = UI.box(browse,10,70,574,343)
    browse.skillHeader=UI.label(left,222,5,58,23,"GameFontNormalSmall","Skill up","RIGHT")
    local columns = {{"name","Recipe",10,210},{"totalSell","Sale / craft",279,88},
                     {"materialCost","Cost / craft",369,82},{"totalProfit","Profit / craft",452,90}}
    for _, col in ipairs(columns) do
        local key = col[1]
        local header = UI.hit(left,col[3],5,col[4],23,function()
            if sortKey==key then ascending=not ascending else sortKey=key ascending=key=="name" end
            resetBrowse()
        end)
        headers[key] = {name=col[2],label=UI.label(header,0,0,col[4],23,"GameFontNormalSmall","",key=="name" and "LEFT" or "RIGHT")}
    end
    browse.rows = UI.list(left,9,30,557,12,recipeHeight,makeRecipeRow,paintRecipe)
    browse.hint = UI.label(left,12,312,342,22,"GameFontDisableSmall")
    browse.fold = UI.button(left,357,310,101,"Collapse all",foldCategories)
    browse.group = UI.button(left,465,310,100,"Categories",function()
        W.db.byCategory=not W.db.byCategory
        browse.rows.offset=0
        if current then browse.revealID=current.id end
        local data=recipeRows()
        if current then
            for i,entry in ipairs(data) do
                if entry.recipe==current then
                    browse.rows.offset=math.max(0,i-(W.db.byCategory and 2 or #browse.rows.rows))
                    break
                end
            end
        end
        showRecipeRows(data)
    end)
    createDetails()
end

local function column(key)
    if W.db.filter=="Buy missing" then
        if key=="totalProfit" then return "cash","Net gold" end
        if key=="totalSell" then return "spend","Buy cost" end
        if key=="name" then return "name","Item / recipe" end
    end
    if browse.ranked then
        if key=="totalProfit" then return "cash","Craft net" end
        if key=="materialCost" then return "advantage","Better by" end
    end
    return key,headers[key].name
end

-- Give the winner label room alongside the coins. Only move columns
-- when entering or leaving the two inventory filters.
local function layoutRecipeColumns(ranked,buying)
    browse.rows:setPageSize(buying and 9 or 12)
    local height=buying and 30 or recipeHeight
    local extra=ranked and 32 or 0
    browse.compareSpace=extra
    local function header(key,x,width)
        local label=headers[key].label
        UI.place(label:GetParent(),x,5,width,23)
        label:SetSize(width,23)
    end
    header("name",10,210-extra)
    UI.place(browse.skillHeader,222-extra,5,58,23)
    header("totalSell",279-extra,88)
    header("materialCost",369-extra,82+extra)
    for _,row in ipairs(browse.rows.rows) do
        local y=buying and 5 or 2
        UI.place(row.icon,12,y,19,19)
        UI.place(row.iconButton,12,y,19,19)
        UI.place(row.skill,224-extra,0,47,height)
        UI.place(row.sell,274-extra,0,84,height)
        UI.place(row.cost,360-extra,0,82+extra,height)
        UI.place(row.profit,444,0,87,height)
    end
end

local function drawBrowse()
    browse.skillHeader:SetShown(W.showSkillUps())
    local menuKey=table.concat(W.jobOptions,"/").."/"..W.db.job
    if browse.menuKey~=menuKey then browse.jobs:GenerateMenu() end
    browse.menuKey=menuKey
    local query=browse.search:GetText():lower()
    local ranked=W.inventoryFilter(W.db.filter)
    if browse.filter~=W.db.filter then layoutRecipeColumns(ranked,W.db.filter=="Buy missing") end
    if browse.filter~=W.db.filter and (ranked or browse.ranked) then
        sortKey,ascending="totalProfit",false
        browse.pickFirst=not browse.revealID
        browse.right.mats.offset=0
        clearMaterial()
    end
    browse.filter,browse.ranked=W.db.filter,ranked
    browse.results = W.list(query,column(sortKey),ascending)
    local data = recipeRows()
    local groups=W.db.byCategory and not ranked
    local recipe = not browse.pickFirst and W.byID[W.db.selected] or nil
    local found
    -- An exact recipe search should not select a craft in an earlier
    -- category just because it consumes the requested item.
    if not recipe and query~="" then
        for i,entry in ipairs(data) do
            local r=entry.recipe
            if r and (r.name:lower()==query or tostring(r.item)==query) then
                recipe,found=r,i
                browse.rows.offset=math.max(0,i-(groups and 2 or 1))
                break
            end
        end
    elseif recipe then
        for i, entry in ipairs(data) do
            if entry.recipe == recipe then found=i break end
        end
    end
    browse.pickFirst = false
    if not found then
        local first=browse.results[1]
        for _,entry in ipairs(data) do
            if entry.recipe then first=entry break end
        end
        local hidden=false
        if recipe and groups then
            for _,entry in ipairs(browse.results) do
                if entry.recipe==recipe then hidden=true break end
            end
        end
        if not hidden then
            recipe=first and first.recipe
            browse.rows.offset = 0
        end
    elseif not current or current.job~=recipe.job then
        browse.rows.offset = math.max(0,found-(groups and 2 or browse.rows.pageSize))
    end
    if recipe ~= current then
        W.pendingRecipe=nil
        current=recipe
        clearMaterial()
        browse.right.mats.offset=0
    end
    browse.offer=ranked and current and data[found or 1].offer or nil
    if current then
        W.db.selected=current.id
        if material and material==current.scroll and W.learned(current) then clearMaterial() end
        if not material and not ranked then
            for _, mat in ipairs(current.mats) do
                local first = W.spots[mat[1]] and W.spots[mat[1]][1]
                if first and first.method:match("^Herbalism") then material=mat[1] break end
            end
            material = material or current.mats[1][1]
        end
    end
    local arrow=" |TInterface\\Buttons\\UI-ScrollBar-Scroll"..(ascending and "Up" or "Down").."Button-Up:13:13:0:0:32:32:6:26:8:24|t"
    for key, field in pairs(headers) do
        local _,name=column(key)
        UI.priceText(field.label,name .. (key==sortKey and arrow or ""))
    end
    showRecipeRows(data)
    UI.portrait(browse,current and current.job or W.db.job)
    drawDetails()
end

local function planMaterialTip(entry)
    W.trackerTip(entry)
    local quote=W.planQuote(entry)
    local label=(entry.manual or entry.missing==0) and "Replacement each" or "Cost each"
    UI.pair(label.." · "..quote.origin,W.money(quote.price))
    if entry.missing and entry.missing>0 then describeSupply(quote,entry.missing) end
    UI.line("Click for ingredient sources.")
end

-- A queued goal, a part to craft and owned stock can all share an item ID.
-- Keep the intended row across bag changes and rebuild its quantities.
local function inspectShopping(item,recipe,final,follow)
    planMaterial=item
    plan.inspect=recipe and {recipe=recipe,final=final}
    plan.follow=follow
    sources.rows.offset=0
    W.refresh()
end

local function materialSource(entry,separator)
    if entry.craft then return "Make first" end
    if entry.manual then return "Gathering" end
    local source=entry.route and entry.route.origin
    if entry.withdraw>0 then
        local withdrawal="|cff80caffWithdraw "..entry.withdraw.."|r"
        return source and (source..separator..withdrawal) or withdrawal
    end
    return source or "|cff8ae68cIn bags|r"
end

-- Both modes share scroll position, selection and the detail panel. Use the
-- extra space in Shopping for progress and a separate source column.
local function createMaterials()
    local box=UI.box(plan,519,70,541,343)
    plan.materials=box
    UI.label(box,14,8,153,24,"GameFontNormal","Materials")
    local function heading(columns)
        local header=UI.place(CreateFrame("Frame",nil,box),9,8,494,24)
        for _,col in ipairs(columns) do
            UI.label(header,col[2],0,col[3],24,"GameFontNormalSmall",col[1],col[4] or "RIGHT")
        end
        return header
    end
    local shopping=heading({{"Have / goal",179,82},{"Need",264,42},{"Cost each",309,86},{"Source",399,94}})
    local tracker=heading({{"Bags",177,36},{"Bank",215,36},{"Goal",253,36},{"Need",291,36},
        {"Cost each",331,91},{"Tracker",431,63,"CENTER"}})
    box.list=UI.list(box,9,37,524,9,30,function(row)
        row.icon=UI.icon(row,3,2,25)
        row.name=UI.label(row,34,0,143,29,"GameFontHighlightSmall")
        row.caption=UI.label(row,34,15,141,15,"GameFontDisableSmall")
        local function field(x,width,font)
            return UI.label(row,x,0,width,29,font or "GameFontHighlightSmall","","RIGHT")
        end
        row.bags,row.bank,row.goal=field(177,36),field(215,36),field(253,36)
        row.progress,row.count,row.price=field(179,82),field(264,42),field(309,86)
        row.source=field(399,94,"GameFontNormalSmall")
        row.batch=field(177,112,"GameFontNormalSmall")
        row.toggle=UI.button(row,431,3,63,"Hide",function()
            local key=W.trackingKey(row.entry)
            W.setTracked(key,W.db.tracker.hidden[key])
        end,function()
            if row.entry then
                local key=W.trackingKey(row.entry)
                return key,W.db.tracker.hidden[key]==true,plan.mode
            end
        end)
        row:SetScript("OnClick",function(self) inspectShopping(self.entry.item,self.entry.craft,false) end)
        UI.iconTip(row,function(self)
            local entry=self.entry
            if entry.craft then
                UI.itemTip(entry.item)
                UI.pair("Crafts",tostring(entry.count))
                UI.pair("Output",tostring(entry.output))
                local batch=W.evaluateBatch(entry.craft,entry.count)
                UI.pair("Materials for this step",W.money(batch.materialCost))
                UI.pair("Cost per item",W.money(batch.cost))
                UI.line("Click to see the inputs for this step below.")
            else planMaterialTip(entry) end
        end)
    end,function(row,entry)
        UI.itemIcon(row.icon,entry.item)
        local manage=box.manage
        local hidden=manage and W.db.tracker.hidden[W.trackingKey(entry)]
        local name=W.itemName(entry.item)
        row.name:SetText(hidden and ("|cff999999"..name.."|r") or name)
        row.toggle:SetText(hidden and "Show" or "Hide")
        if plan.inspect then
            row.selection:SetShown(not plan.inspect.final and entry.craft==plan.inspect.recipe)
        else
            row.selection:SetShown(not entry.craft and entry.item==planMaterial)
        end
        local source=manage and row.caption or row.source
        source:SetText(materialSource(entry,manage and " · " or "\n"))
        row.batch:SetShown(manage and entry.craft~=nil)
        row.bags:SetShown(manage and not entry.craft)
        row.bank:SetShown(manage and not entry.craft)
        row.goal:SetShown(manage and not entry.craft)
        if entry.craft then
            row.progress:SetText("Crafts")
            row.count:SetText(tostring(manage and entry.missing or entry.count))
            local yield=W.yield(entry.craft)
            row.batch:SetText(entry.count..(entry.count==1 and " craft" or " crafts")..(yield>1 and ("  ×  "..yield) or ""))
            UI.priceText(row.price,W.money(W.evaluateBatch(entry.craft,entry.count).cost))
            return
        end
        row.count:SetText(tostring(entry.missing or "—"))
        UI.priceText(row.price,W.money(W.planQuote(entry).price))
        if manage then
            row.bags:SetText(tostring(entry.bags))
            row.bank:SetText(entry.bank and tostring(entry.bank) or "?")
            row.goal:SetText(entry.manual and "—" or W.goalColor(entry)..entry.goal.."|r")
        else
            row.progress:SetText(W.goalColor(entry)..entry.have.." / "..entry.goal.."|r")
        end
    end)
    box.hint=UI.label(box,13,310,410,23,"GameFontDisableSmall")
    box.restore=UI.button(box,432,309,94,"Show all",function()
        W.db.tracker.hidden={}
        W.refresh()
    end)
    function box:layout(manage)
        if self.manage==manage then return end
        self.manage=manage
        self.restore:SetShown(manage)
        shopping:SetShown(not manage)
        tracker:SetShown(manage)
        for _,row in ipairs(self.list.rows) do
            row.toggle:SetShown(manage)
            row.caption:SetShown(manage)
            row.progress:SetShown(not manage)
            row.source:SetShown(not manage)
            row.name:SetSize(manage and 141 or 143,manage and 16 or 29)
            UI.place(row.count,manage and 291 or 264,0,manage and 36 or 42,29)
            UI.place(row.price,manage and 331 or 309,0,manage and 91 or 86,29)
        end
    end
end

local function createPlan()
    plan = CreateFrame("Frame",nil,frame)
    plan:SetAllPoints()
    plan.mode,plan.buttons="shopping",{}
    local x=75
    for _,option in ipairs({{"shopping","Shopping list",111},{"order","Craft order",99},
                            {"tracker","Tracker items",109}}) do
        local mode,width=option[1],option[3]
        plan.buttons[mode]=UI.button(plan,x,34,width,option[2],function()
            W.setTab(2,mode)
        end)
        local bar=UI.place(plan:CreateTexture(nil,"ARTWORK"),x+4,60,width-8,2)
        bar:SetColorTexture(1,0.77,0.33,0.95)
        plan.buttons[mode].activeBar=bar
        x=x+width+6
    end
    plan.track=UI.button(plan,x+7,34,125,"Turn tracker on",W.toggleTracker)
    local left = UI.box(plan,10,70,500,343)
    plan.stock=UI.button(left,12,310,112,"Bags + bank",function()
        W.db.tracker.bagsOnly=not W.db.tracker.bagsOnly
        W.refresh()
    end)
    plan.trackerState=UI.label(left,136,311,154,22,"GameFontNormalSmall")
    UI.label(left,13,8,260,24,"GameFontNormal","Queued recipes  ·  Sale and profit totals")
    UI.label(left,277,8,112,24,"GameFontNormalSmall","Crafts","CENTER")
    plan.queue = UI.list(left,9,37,483,7,39,function(row)
        row.icon = UI.icon(row,3,6,28)
        row.name = UI.label(row,38,0,224,21,"GameFontHighlight")
        row.output = UI.label(row,187,0,75,21,"GameFontNormalSmall","","RIGHT")
        row.ask = UI.label(row,38,20,94,16,"GameFontHighlightSmall")
        row.state = UI.label(row,134,20,131,16,"GameFontHighlightSmall")
        row.amount = UI.label(row,300,6,51,26,"GameFontNormal","","CENTER")
        local function adjust(direction)
            W.changePlan(row.entry.id,direction*(IsShiftKeyDown() and 10 or 1))
        end
        local function queuedRecipe()
            if row.entry then return row.entry.id,W.db.plan[row.entry.id],IsShiftKeyDown() end
        end
        UI.button(row,268,7,30,"-",function() adjust(-1) end,queuedRecipe)
        row.more=UI.button(row,350,7,30,"+",function() adjust(1) end,queuedRecipe)
        UI.button(row,387,7,67,"Remove",function() W.changePlan(row.entry.id,-9999) end,queuedRecipe)
        UI.iconTip(row,function(self) detailsTip(self.entry,plan.estimates[self.entry.id]) end)
        row:SetScript("OnClick",function(self)
            if plan.mode=="shopping" or plan.mode=="tracker" then inspectShopping(self.entry.item,self.entry,true)
            else jump(self.entry) end
        end)
    end,function(row,r)
        UI.itemIcon(row.icon,r.item)
        local status = W.status(r)
        local estimate=plan.estimates[r.id]
        row.more:SetEnabled(W.db.plan[r.id]<9999)
        row.selection:SetShown(plan.inspect~=nil and plan.inspect.final and plan.inspect.recipe==r)
        row.name:SetText(r.name)
        row.output:SetShown(estimate.yield>1)
        row.name:SetSize(estimate.yield>1 and 146 or 224,21)
        if estimate.yield>1 then
            UI.priceText(row.output,"Makes "..estimate.units)
        end
        UI.priceText(row.ask,"Sale  "..W.money(estimate.totalSell))
        local state=status=="Learned" and "Profit" or ("|cffffbb66"..status.."|r")
        UI.priceText(row.state,state.."  "..UI.priceColor(estimate.totalProfit))
        row.amount:SetText(W.db.plan[r.id])
    end)
    UI.label(left,292,311,188,22,"GameFontDisableSmall","Shift-click + or - to adjust by 10.","RIGHT")
    createMaterials()
    plan.order=W.createCraftOrder(plan,jump)
    plan.details=W.createStepDetails(plan,jump,function(input)
        inspectShopping(input.item,input.producer and input.producer.recipe,false,true)
    end)
end

local function drawPlan(queue,shopping,estimates,targets,parts)
    local settings=W.db.tracker
    local mode=plan.mode
    for key,button in pairs(plan.buttons) do
        button:SetEnabled(key~=mode)
        button.activeBar:SetShown(key==mode)
    end
    plan.track:SetText(settings.enabled and "Turn tracker off" or "Turn tracker on")
    plan.trackerState:SetText(settings.enabled and "|cff8ae68cFloating tracker on|r" or "|cffaaaaaaFloating tracker off|r")
    plan.stock:SetText(W.inventoryLabel())
    local materials=plan.materials
    local inspecting=mode=="shopping" or mode=="tracker"
    materials:SetShown(inspecting)
    plan.order:SetShown(mode=="order")
    local step
    if planFocus then
        plan.inspect=planFocus.recipe and planFocus
        if planFocus.final then
            local list=plan.queue
            for i,recipe in ipairs(queue) do
                if recipe==planFocus.recipe then
                    list.offset=math.max(i-#list.rows,math.min(i-1,list.offset))
                    break
                end
            end
        end
    end
    if inspecting and plan.inspect then
        for _,part in ipairs(W.orderedSteps(queue,parts)) do
            if part.recipe==plan.inspect.recipe and part.final==plan.inspect.final then
                step=part
                break
            end
        end
    end
    if not step then plan.inspect=nil end
    plan.details:SetShown(step~=nil)
    sources:SetShown(inspecting and not step)
    plan.estimates = estimates
    plan.queue:set(queue,"Add a recipe from Opportunities.")
    if mode=="order" then plan.order:draw(queue,parts,shopping,estimates) return end
    UI.portrait(plan,queue[1] and queue[1].job)
    local manage=mode=="tracker"
    local list=materials.list
    materials:layout(manage)
    materials.restore:SetEnabled(next(settings.hidden)~=nil)
    local rows=W.materialRows(targets,parts,manage)
    local selected,index
    if not step or not step.final then
        for i,row in ipairs(rows) do
            if row.item==planMaterial and row.craft==(step and step.recipe) then
                selected,index=row,i
                break
            end
        end
        if not selected then
            -- A gathering-only row has no counterpart in Shopping.
            list.offset=0
            selected,index=rows[1],1
            planMaterial=selected and selected.item
        end
    end
    if selected then
        -- A pickup can move a watched item into plan stock. Follow the
        -- highlighted row only if the player hasn't scrolled away from it.
        local follow=planFocus or plan.follow
        for _,row in ipairs(list.rows) do
            if row.entry and row.selection:IsShown() and W.trackingKey(row.entry)==W.trackingKey(selected) then
                follow=true
                break
            end
        end
        if follow then list.offset=math.max(index-#list.rows,math.min(index-1,list.offset)) end
    end
    planFocus,plan.follow=nil,nil
    list:set(rows,manage and "Add a material from Gathering or queue a recipe."
        or "Add a recipe to see the materials it needs.")
    materials.hint:SetText(selected and selected.manual and "Remove this item in Gathering or hide it on the tracker."
        or manage and "Hide and Show only change the floating tracker."
        or #parts>0 and "Select a part to see its inputs. Open Craft order to make it."
        or "At zero need, Cost each shows the price to replace one.")
    if step then plan.details:draw(step,estimates)
    else showSources(nil,planMaterial,selected,shopping) end
end

function W.openTrackerItems(item,recipe)
    planMaterial=item
    -- The floating tracker may be the first window used after login.
    planFocus={recipe=recipe,final=false}
    W.show(nil,nil,2,"tracker")
end

function W.openPlannedRecipe(recipe)
    planFocus={recipe=recipe,final=true}
    W.show(nil,nil,2,"shopping")
end

function W.openCraftOrder()
    if plan then plan.order.selected=nil end
    W.show(nil,nil,2,"order")
end

function W.openGuide(method,query)
    W.show(nil,nil,3)
    guide:selectMethod(method,query)
end

local function updateStatus()
    local market=W.marketKey().." "..W.cut.."%"
    frame.cached:SetText(market.."  ·  "..W.priceStatus(tab==2))
end

function W.refresh()
    if not frame or not frame:IsShown() then
        W.refreshTracker()
        W.refreshProfessionControls()
        return
    end
    W.expireQuotes()
    if tab==1 then
        W.refreshTracker()
        drawBrowse()
    else
        -- One inventory allocation serves the visible tab and the tracker.
        local queue,shopping,_,estimates,targets,parts=W.plan(tab==2)
        W.refreshTracker(shopping,targets,parts)
        if tab==2 then drawPlan(queue,shopping,estimates,targets,parts)
        else guide:draw(targets) end
    end
    updateStatus()
    frame.drawnValues=W.values
    W.refreshProfessionControls()
end

function W.setTab(id,mode)
    if not tabLabels[id] then return end
    if id~=tab or (id==2 and plan.mode~=mode) then W.pendingRecipe=nil end
    tab=id
    local width=tab==2 and 383 or 475
    frame.cached:ClearAllPoints()
    UI.place(frame.cached,1057-width,34,width,26)
    GameTooltip:Hide()
    browse.search:ClearFocus()
    if guide then guide.search:ClearFocus() end
    if tab==2 then plan.mode=plan.buttons[mode] and mode or "shopping" end
    if tab==3 and not guide then guide=W.createFieldGuide(frame,jump) end
    browse:SetShown(tab==1)
    plan:SetShown(tab==2)
    if guide then guide:SetShown(tab==3) end
    sources:SetShown(tab==1)
    sources.rows.offset=0
    PanelTemplates_SetTab(frame,tab)
    -- OnShow draws the selected tab when opening the window.
    if frame:IsShown() then W.refresh() end
end

local function build()
    frame = CreateFrame("Frame","CraftingWorkshopFrame",UIParent,"PortraitFrameTemplate")
    W.frame = frame
    frame:Hide()
    frame:SetSize(1070,590)
    frame:SetPoint("CENTER",0,15)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        W.layoutWindows(true,true)
    end)
    if frame.SetTitle then frame:SetTitle("Crafting Workshop")
    elseif frame.TitleContainer and frame.TitleContainer.TitleText then
        frame.TitleContainer.TitleText:SetText("Crafting Workshop")
    end
    table.insert(UISpecialFrames,frame:GetName())
    createSources()
    createBrowse()
    createPlan()
    frame.cached = UI.label(frame,582,34,475,26,"GameFontHighlightSmall","","RIGHT")
    for id, name in ipairs(tabLabels) do
        local button = CreateFrame("Button","CraftingWorkshopFrameTab"..id,frame,"PanelTabButtonTemplate")
        button:SetID(id)
        button:SetText(name)
        if id==1 then button:SetPoint("TOPLEFT",frame,"BOTTOMLEFT",12,2) end
        button:SetScript("OnClick",function(self) W.setTab(self:GetID()) end)
    end
    PanelTemplates_SetNumTabs(frame,#tabLabels)
    W.setTab(1)
    frame:SetScript("OnHide",function()
        frame.drawnQuotes=nil
        W.pendingRecipe = nil
        browse.search:ClearFocus()
        if guide then guide.search:ClearFocus() end
        GameTooltip:Hide()
        W.refreshTracker()
    end)
    frame:SetScript("OnShow",function()
        W.layoutWindows(true)
        -- External price queries can touch the entire catalog. Coalesce
        -- quick reopens while still retrying a provider that loaded late.
        if W.fallbackReadAt and W.now()-W.fallbackReadAt>=60 then W.invalidate() end
        W.refresh()
    end)
    local elapsed = 0
    frame:SetScript("OnUpdate",function(_, dt)
        elapsed = elapsed+dt
        if elapsed<0.5 then return end
        elapsed=0
        -- A bag tooltip can be the first price read after the scan expires.
        if W.expireQuotes() or frame.drawnValues~=W.values then W.refresh() return end
        updateStatus()
    end)
end

function W.show(job,query,destination,mode)
    if not W.db then return end
    local opening=not frame or not frame:IsShown()
    W.refreshJobs(opening)
    if not frame then build() end
    if opening and not query and browse.search:GetText()~="" then browse.search:SetText("") end
    if job and W.byJob[job] then
        W.db.job = job
        browse.jobs:GenerateMenu()
        browse.search:SetText("")
        browse.rows.offset=0
    end
    if query and query~="" then
        W.db.job, W.db.filter = W.jobOptions[1], W.filters[1]
        browse.jobs:GenerateMenu()
        browse.filters:GenerateMenu()
        browse.search:SetText(query)
    end
    -- Choose the destination before OnShow refreshes the visible view.
    if destination then W.setTab(destination,mode)
    elseif job or query then W.setTab(1)
    elseif opening and W.hasGatheringPair() then
        W.setTab(3)
        guide:selectMethod("All","",false)
    elseif not opening then W.refresh() end
    frame:Show()
    frame:Raise()
end

function CraftingWorkshop_Toggle()
    if frame and frame:IsShown() then frame:Hide() else W.show() end
end

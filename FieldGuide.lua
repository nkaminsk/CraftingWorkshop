local _, W = ...
local UI = W.ui

-- Restrict the catalog to gathering records. W.spots also contains
-- creature spawns for reagents and recipe scrolls.
local function catalog()
    local items, zones, processed = {}, {}, {}
    for id,spots in pairs(W.spots) do
        local method=spots[1].method:match("^%a+")
        if method=="Herbalism" or method=="Fishing" or method=="Mining" or method=="Skinning" then
            local item={item=id,name=W.itemName(id),method=method,areas={},uses={}}
            items[id]=item
            for _,spot in ipairs(spots) do
                zones[spot.map]=zones[spot.map] or W.zoneName(spot.map)
                local title=zones[spot.map]
                local source=spot.creature and (spot.creature..(spot.levels and ("  ·  Lv. "..spot.levels) or ""))
                item.areas[#item.areas+1]={item=id,title=title,map=spot.map,points=spot.points,
                    bonus=spot.bonus,skill=tonumber(spot.method:match("^%a+ (%d+)")),
                    method=spot.method,search=(item.name.." "..spot.method.." "..title.." "..(source or spot.bonus or "")):lower(),
                    coords=source or "Open zone map"}
            end
        end
    end

    -- Include uses of the processed material, keeping its quantity distinct
    -- from the raw fish or hides needed to produce it.
    for _,r in ipairs(W.recipes) do
        local method
        if r.job=="Alchemy" and r.name:match(" Oil$") then method="Fishing"
        elseif r.job=="Leatherworking" and r.name:match("^Cured .* Hide$") then method="Skinning" end
        if method then
            for _,mat in ipairs(r.mats) do
                local item=items[mat[1]]
                if item and item.method==method then
                    processed[r.item]=item
                    item.intermediate=r.item
                    for _,area in ipairs(item.areas) do area.search=area.search.." "..r.name:lower() end
                end
            end
        end
    end
    for _,r in ipairs(W.recipes) do
        for _,mat in ipairs(r.mats) do
            local item=items[mat[1]] or processed[mat[1]]
            if item then
                item.uses[#item.uses+1]={recipe=r,ingredient=mat[1],quantity=mat[2]}
            end
        end
    end
    return items
end

local function recipesFor(item)
    local uses={}
    for _,use in ipairs(item.uses) do
        if W.guideJobs[use.recipe.job] or W.db.plan[use.recipe.id] then uses[#uses+1]=use end
    end
    table.sort(uses,function(a,b)
        local left,right=a.recipe,b.recipe
        local queuedLeft,queuedRight=W.db.plan[left.id] or 0,W.db.plan[right.id] or 0
        if queuedLeft~=queuedRight then return queuedLeft>queuedRight end
        local knownLeft,knownRight=W.db.known[left.id] or false,W.db.known[right.id] or false
        if knownLeft~=knownRight then return knownLeft end
        local directLeft,directRight=a.ingredient==item.item,b.ingredient==item.item
        if directLeft~=directRight then return directLeft end
        if left.name~=right.name then return left.name<right.name end
        return left.id<right.id
    end)
    return uses
end

-- A gatherer with no matching recipe can still use this trip for their
-- other skill. Match zones, without implying that two nodes are adjacent.
local function sharedZones(materials,entry)
    local maps,matches={},{}
    for _,area in ipairs(entry.areas) do maps[area.map]=true end
    for _,other in pairs(materials) do
        if other.method~=entry.method and W.gatheringSkills[other.method] then
            for _,area in ipairs(other.areas) do
                if maps[area.map] then
                    matches[#matches+1]={material=other,zone=area.title,map=area.map}
                    break
                end
            end
        end
    end
    table.sort(matches,function(a,b)
        if a.zone~=b.zone then return a.zone<b.zone end
        return a.material.name<b.material.name
    end)
    return matches
end

local function showPoint(row,area)
    local x,y,index=W.nextWaypoint(area)
    local available=W.canWaypoint(area)
    row.waypoint:SetShown(available)
    row.coords:SetSize(available and 173 or 288,25)
    if area.seller or area.method=="Skinning" then
        -- A pin marks a reported area. Keep the creature and level visible.
        UI.priceText(row.coords,area.seller or area.coords)
        return
    end
    if not index then UI.priceText(row.coords,area.coords) return end
    local point=("%.1f, %.1f"):format(x*100,y*100)
    if area.bonus then
        -- Longer source names include enchant requirements. Keep those
        -- intact instead of clipping the end to fit the coordinates.
        point=#area.bonus>19 and area.bonus or area.bonus.."  ·  "..point
    elseif #area.points>2 then
        point=("%s  ·  %d/%d"):format(point,index,#area.points/2)
    end
    UI.priceText(row.coords,point)
end

local function buildDetails(guide,jumpToRecipe)
    local box=UI.box(guide,526,70,534,289)
    guide.icon=UI.icon(box,14,11,37)
    guide.iconHover=UI.iconHover(box,function() UI.itemTip(guide.selected) end)
    guide.title=UI.label(box,60,9,315,23,"GameFontNormalLarge")
    guide.caption=UI.label(box,60,32,459,18,"GameFontHighlightSmall")
    guide.value=UI.label(box,375,9,142,23,"GameFontHighlight","","RIGHT")
    guide.zoneLabel=UI.label(box,14,55,138,20,"GameFontNormalSmall","Reported zones")
    UI.label(box,156,55,45,20,"GameFontNormalSmall","Level","CENTER")
    guide.sourceLabel=UI.label(box,209,55,285,20,"GameFontNormalSmall","Coordinates")
    guide.zones=UI.list(box,9,77,517,7,25,function(row)
        row.zone=UI.label(row,5,0,138,25,"GameFontHighlight")
        row.level=UI.label(row,147,0,45,25,"GameFontHighlightSmall","","CENTER")
        row.coords=UI.label(row,200,0,288,25,"GameFontHighlightSmall")
        row.waypoint=W.waypointButton(row,378,0,110,showPoint)
        row:SetScript("OnClick",function(self)
            W.pin(self.entry)
            showPoint(self,self.entry)
        end)
    end,function(row,area)
        local skill=area.method:match("^Mining (%d+)")
        local zone=skill and (area.title.."  ·  "..skill) or area.title
        if area.seller then
            local status=area.condition or (area.observed and "Seen" or "Reported")
            zone=zone.."  ·  "..status..(area.reportedPin and " ~" or "")
        end
        UI.priceText(row.zone,zone)
        row.level:SetText(W.zoneLevelRange(area.map) or "")
        showPoint(row,area)
    end)
    guide.zoneHint=UI.label(box,14,258,341,22,"GameFontDisableSmall")
    guide.track=UI.button(box,364,257,155,"Add to tracker",function()
        W.toggleGatheringItem(guide.selected)
    end,function() return guide.selected,guide.track:GetText() end)

    local recipes=UI.box(guide,526,367,534,211)
    guide.relatedTitle=UI.label(recipes,14,8,212,22,"GameFontNormal")
    guide.relatedHint=UI.label(recipes,228,8,288,22,"GameFontDisableSmall","","RIGHT")
    guide.recipes=UI.list(recipes,9,34,517,5,33,function(row)
        row.icon=UI.icon(row,4,4,25)
        row.title=UI.label(row,36,0,317,18,"GameFontHighlight")
        row.mat=UI.label(row,36,17,316,16,"GameFontHighlightSmall")
        row.ask=UI.label(row,355,0,132,18,"GameFontHighlightSmall","","RIGHT")
        row.status=UI.label(row,355,17,132,16,"GameFontNormalSmall","","RIGHT")
        row:SetScript("OnClick",function(self)
            local use=self.entry
            if use.material then guide:selectMethod(use.material.method,"",false,use.material.item)
            else jumpToRecipe(use.recipe) end
        end)
        UI.iconTip(row,function(self)
            local id=(self.entry.material or self.entry.recipe).item
            UI.itemTip(id)
            if self.entry.recipe then
                local ask,label,stamp=W.lastScanAsk(id)
                UI.pair(label.."  ·  AH each",W.money(ask))
                if stamp then UI.line(date("%b %d, %H:%M",stamp).."  ·  "..W.marketKey()) end
            end
        end)
    end,function(row,use)
        if use.material then
            local item=use.material
            UI.itemIcon(row.icon,item.item)
            row.title:SetText(item.name)
            row.mat:SetText(item.method.."  ·  "..W.zoneLabel(use.zone,use.map))
            row.ask:SetText(W.bags(item.item).." in bags")
            row.status:SetText("")
            return
        end
        local recipe=use.recipe
        UI.itemIcon(row.icon,recipe.item)
        row.title:SetText(recipe.name)
        row.mat:SetText(recipe.job.."  ·  "..use.quantity.." × "..W.itemName(use.ingredient))
        local ask=W.lastScanAsk(recipe.item)
        UI.priceText(row.ask,W.money(ask))
        row.status:SetText(W.db.plan[recipe.id] and "|cff8ae68cIn plan|r" or W.status(recipe))
    end)
end

local function showItem(guide,entry)
    local id=entry and entry.item
    UI.portrait(guide,guide.vendorMode and "Workshop" or entry and entry.method or guide.portraitMethod)
    if id~=guide.selected then guide.zones.offset,guide.recipes.offset=0,0 end
    guide.selected=id
    guide.icon:SetShown(id~=nil)
    guide.iconHover:SetShown(id~=nil)
    guide.title:SetText(entry and entry.name or "No matching materials")
    local caption,value="",""
    if entry then
        UI.itemIcon(guide.icon,id)
        local target=entry.target
        caption=entry.method.."  ·  "..W.bags(id).." in bags"
        if target then
            caption=caption..("  ·  Plan %d / %d  ·  Need %d"):format(target.have,target.goal,target.missing)
        end
        if guide.vendorMode then
            value=(entry.visited and "Vendor  " or "Base  ")..W.money(entry.ask)
        else
            local ask=W.price(id)
            value="AH  "..W.money(ask)
        end
    end
    guide.caption:SetText(caption)
    UI.priceText(guide.value,value)
    guide.track:SetShown(id~=nil)
    local tracker=W.db.tracker
    local label="Add to tracker"
    if tracker.gathering[id] then
        if not tracker.enabled or tracker.hidden[id] then label="Show on tracker"
        elseif entry.target then label="Unpin from tracker"
        else label="Remove from tracker" end
    elseif entry and entry.target and tracker.enabled and not tracker.hidden[id] then
        label="Keep on tracker"
    end
    guide.track:SetText(label)
    local skinning=entry and entry.method=="Skinning"
    local chance=entry and entry.bonus
    guide.sourceLabel:SetText(chance and "Chance from" or skinning and "Creatures to skin" or "Coordinates")
    local hint="Click a zone to open its map."
    for _,area in ipairs(entry and entry.areas or {}) do
        if area.points and #area.points>=2 then
            if skinning then
                hint="Pins mark reported areas. Creatures roam."
            else
                if not chance then guide.sourceLabel:SetText("Next point") end
                hint="Click a zone to open its map. Repeat to cycle points."
            end
            break
        end
    end
    guide.zoneLabel:SetText(guide.vendorMode and "Location  ·  Source"
        or entry and entry.method=="Mining" and "Zone  ·  Mining skill" or "Reported zones")
    if guide.vendorMode then
        guide.sourceLabel:SetText("Merchant")
        hint="Seen on this character or reported. ~ Approximate pin."
    end
    guide.zoneHint:SetText(entry and hint or "")
    guide.zones:set(entry and entry.areas or {},guide.vendorMode and "No known seller. Visit a merchant to record their stock." or "Search for a material or zone.")
    local uses=entry and recipesFor(entry) or {}
    local shared=entry and not guide.vendorMode and #uses==0 and W.hasGatheringPair() and W.gatheringSkills[entry.method]
    guide.relatedTitle:SetText(shared and "Also in these zones" or "Used in recipes")
    if shared then
        guide.recipes:set(sharedZones(guide.materials,entry),"No other learned gathering skill has a reported source in these zones.")
    else
        guide.recipes:set(uses,entry and "No recipes in your current professions use this material." or "")
    end
    local _,priceLabel=W.lastScanAsk(nil)
    guide.relatedHint:SetText(shared and "Click a material for its sources." or (#uses>0 and priceLabel.."  ·  AH each" or ""))
end

-- Categories describe the material. The skill is the lowest recorded
-- requirement among sources still in the search, including bonus drops.
local function materialType(entry)
    if entry.method=="Herbalism" then return not entry.bonus and "Herbs" or nil end
    if entry.method=="Mining" then
        if entry.name:match(" Ore$") then return "Ore" end
        if entry.name:match(" Stone$") then return "Stone" end
        return "Gems & minerals"
    end
    if entry.method=="Skinning" then
        if entry.name:lower():find("hide",1,true) then return "Hides" end
        if entry.name:find("Leather",1,true) then return "Leather" end
        return "Scales & shells"
    end
    if entry.method=="Fishing" then return entry.intermediate and "Oil fish" or "Other fish" end
end

local skillBands={"Skill 1-74","Skill 75-149","Skill 150-224","Skill 225-300"}
local function inCategory(choice,entry)
    if choice=="All materials" or choice=="All supplies" then return true end
    if choice=="Vials" then return W.vials[entry.item] end
    if choice=="Visited" or choice=="Current zone" then return #entry.areas>0 end
    if choice=="In plan" then return entry.target end
    if choice=="Tracked" then
        local t=W.db.tracker
        return (entry.target or t.gathering[entry.item]) and not t.hidden[entry.item]
    end
    if choice=="Chance drops" then return entry.bonus end
    if entry.method=="Vendor" then
        for _,use in ipairs(entry.uses) do if use.recipe.job==choice then return true end end
        return false
    end
    if entry.skill and choice==skillBands[math.min(4,1+math.floor(entry.skill/75))] then return true end
    return choice==materialType(entry)
end

-- Use the best unrestricted price among matching sellers for this
-- view. The crafting plan compares all known sellers independently.
local function matchingOffer(entry)
    local price
    for _,area in ipairs(entry.areas) do
        if area.observed then
            entry.visited=true
            if not area.condition and area.price and (not price or area.price<price) then price=area.price end
        end
    end
    if not entry.visited then price=W.vendors[entry.item] end
    entry.ask=price
end

local function sortMaterials(rows,order)
    if order=="Highest price" then
        for _,entry in ipairs(rows) do
            if entry.method~="Vendor" then entry.ask=W.price(entry.item) end
        end
    end
    table.sort(rows,function(a,b)
        if a.match~=b.match then return a.match>b.match end
        if order=="Plan needs first" and a.priority~=b.priority then return a.priority>b.priority end
        if order=="Highest price" and a.ask~=b.ask then return (a.ask or 0)>(b.ask or 0) end
        if order=="Lowest skill" and a.skill~=b.skill then return (a.skill or math.huge)<(b.skill or math.huge) end
        if order=="Highest skill" and a.skill~=b.skill then return (a.skill or 0)>(b.skill or 0) end
        if a.name~=b.name then return a.name<b.name end
        return a.item<b.item
    end)
end

local function buildList(guide)
    local box=UI.box(guide,10,70,507,508)
    guide.categories={"All materials"}
    guide.sorts={"Plan needs first","Highest price","Lowest skill","Highest skill","Name A-Z"}
    guide.filter="All materials"
    local order=guide.sorts[1]
    for _,name in ipairs(guide.sorts) do if W.db.gatherOrder==name then order=name end end
    W.db.gatherOrder=order
    UI.label(box,14,9,37,25,"GameFontNormalSmall","Filter")
    guide.category=UI.dropdown(box,54,9,185,"filter",guide.categories,function() guide:reset() end,guide)
    UI.label(box,253,9,45,25,"GameFontNormalSmall","Sort by")
    guide.order=order
    guide.sort=UI.dropdown(box,302,9,190,"order",guide.sorts,function()
        if not guide.vendorMode then W.db.gatherOrder=guide.order end
        guide:reset()
    end,guide)
    guide.heading=UI.label(box,14,39,235,22,"GameFontNormal","Gathering materials")
    UI.label(box,267,39,42,22,"GameFontNormalSmall","Bags","RIGHT")
    UI.label(box,313,39,44,22,"GameFontNormalSmall","Need","RIGHT")
    guide.priceLabel=UI.label(box,361,39,106,22,"GameFontNormalSmall","AH each","RIGHT")
    guide.items=UI.list(box,9,63,490,12,33,function(row)
        row.icon=UI.icon(row,4,3,27)
        row.title=UI.label(row,39,0,215,17,"GameFontHighlight")
        row.detail=UI.label(row,39,17,215,15,"GameFontHighlightSmall")
        row.bags=UI.label(row,258,0,42,33,"GameFontHighlightSmall","","RIGHT")
        row.need=UI.label(row,304,0,44,33,"GameFontHighlightSmall","","RIGHT")
        row.price=UI.label(row,352,0,106,33,"GameFontHighlightSmall","","RIGHT")
        row:SetScript("OnClick",function(self)
            showItem(guide,self.entry)
            guide.items:draw()
        end)
        UI.iconTip(row,function(self) UI.itemTip(self.entry.item) end)
    end,function(row,entry)
        local target=entry.target
        UI.itemIcon(row.icon,entry.item)
        row.title:SetText(entry.name)
        local method=entry.method..(entry.skill and " "..entry.skill or "")
        local areas=entry.areas
        if not guide.vendorMode then
            row.detail:SetText(entry.bonus and (method.."  ·  Chance drop")
                or method.."  ·  "..#areas..(#areas==1 and " area" or " areas"))
        end
        row.bags:SetText(W.bags(entry.item))
        row.need:SetText(target and W.goalColor(target)..target.missing.."|r" or "|cff999999—|r")
        local ask
        if guide.vendorMode then
            local label=entry.visited and "Visited" or "Base price"
            row.detail:SetText(#areas==0 and "No known location" or label.."  ·  "..#areas..(#areas==1 and " seller" or " sellers"))
            ask=entry.ask
        else ask=W.price(entry.item) end
        UI.priceText(row.price,W.money(ask))
        row.selection:SetShown(entry.item==guide.selected)
    end)
    guide.hint=UI.label(box,14,475,245,22,"GameFontDisableSmall")
    guide.vendors=UI.button(box,268,474,107,"Vendors",function()
        guide:selectMethod(guide.vendorMode and "All" or "Vendors","")
    end)
    guide.browse=UI.button(box,381,474,111,"Browse all",function()
        guide:selectMethod("All","",not guide.reference)
    end)
end

local function matches(area,query)
    for term in query:gmatch("%S+") do
        if not area.search:find(term,1,true) then return false end
    end
    return true
end

-- Prioritize direct needs, then sources for intermediate products. Only the
-- planner can determine whether the raw material itself is needed.
local function priority(item,targets)
    if targets[item.item] then return targets[item.item].missing end
    if item.intermediate and targets[item.intermediate] then return -1 end
    local useful=false
    for _,use in ipairs(item.uses) do
        if W.guideJobs[use.recipe.job] then
            if W.db.known[use.recipe.id] then return -2 end
            useful=true
        end
    end
    if useful then return -3 end
    return -4
end

local methods={"Herbalism","Fishing","Mining","Skinning"}
local widths={All=42,Herbalism=80,Fishing=64,Mining=63,Skinning=73}

local function updateFilters(guide,options)
    local key=guide.method=="All" and table.concat(options,"/") or guide.method
    if key==guide.filterKey then return end
    guide.filterKey=key
    local groups={Herbalism={"Herbs"},Mining={"Ore","Stone","Gems & minerals"},
        Skinning={"Leather","Hides","Scales & shells"},Fishing={"Oil fish","Other fish"}}
    local choices=guide.categories
    for i=#choices,2,-1 do choices[i]=nil end
    choices[1]="All materials"
    choices[2],choices[3]="In plan","Tracked"
    local chance,skill=false,false
    for _,method in ipairs(options) do
        if guide.method=="All" or guide.method==method then
            for _,name in ipairs(groups[method]) do choices[#choices+1]=name end
            if method~="Fishing" then chance=true end
            if method=="Herbalism" or method=="Mining" then skill=true end
        end
    end
    if chance then choices[#choices+1]="Chance drops" end
    if skill then for _,band in ipairs(skillBands) do choices[#choices+1]=band end end
    guide.filter="All materials"
    guide.category:GenerateMenu()
end

-- Keep the full location catalog available for explicit lookups, including
-- fish for an alchemist who hasn't trained Fishing. Only filter this view.
local function showMethods(guide)
    guide.priceLabel:SetText(guide.vendorMode and "Vendor each" or "AH each")
    guide.vendors:SetText(guide.vendorMode and "Gathering" or "Vendors")
    if guide.vendorMode then
        guide.heading:SetText("Vendor supplies")
        guide.browse:Hide()
        for _,button in pairs(guide.buttons) do button:Hide() end
        return true,1
    end
    local learned={}
    for _,method in ipairs(methods) do
        if W.gatheringSkills[method] then learned[#learned+1]=method end
    end
    local key=table.concat(learned,"/")
    if guide.skills and guide.skills~=key then
        guide.reference,guide.method,guide.selected=false,"All",nil
        guide.items.offset,guide.zones.offset,guide.recipes.offset=0,0,0
        guide.skills=key
        if guide.search:GetText()~="" then
            guide.search:SetText("")
            return
        end
    end
    guide.skills=key
    local reference=guide.reference or #learned==0
    local options=reference and methods or learned
    updateFilters(guide,options)
    guide.portraitMethod=guide.method~="All" and guide.method or (#options==1 and options[1] or "Workshop")
    guide.browse:SetShown(#learned>0 and #learned<#methods)
    guide.browse:SetText(reference and "My skills" or "Browse all")
    guide.heading:SetText(reference and "Gathering reference" or (#options==1 and options[1] or "My gathering skills"))
    for _,button in pairs(guide.buttons) do button:Hide() end
    if #options>1 then
        local x=232
        local function place(method)
            local button=guide.buttons[method]
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT",guide,"TOPLEFT",x,-34)
            button:SetEnabled(method~=guide.method)
            button:Show()
            x=x+widths[method]+6
        end
        place("All")
        for _,method in ipairs(options) do place(method) end
    end
    return reference,#learned
end

local function onPage(list,id)
    for _,row in ipairs(list.rows) do
        if row.entry and row.entry.item==id then return true end
    end
    return false
end

-- Build seller search strings once per visit or zone change. Typing a
-- query does not sort the same stock and location records all over again.
local function supplyList(guide)
    local here=C_Map.GetBestMapForUnit("player")
    local side=UnitFactionGroup("player")
    if not guide.supplies or guide.vendorRevision~=W.vendorRevision or guide.here~=here or guide.side~=side then
        guide.supplies=W.supplyItems()
        for id,item in pairs(guide.supplies) do
            item.areas=W.vendorSources(id,here)
            for _,row in ipairs(item.areas) do
                row.search=(item.name.." "..row.seller.." "..row.title):lower()
            end
        end
        guide.vendorRevision,guide.here,guide.side=W.vendorRevision,here,side
    end
    return guide.supplies
end

local function switchCatalog(guide,vendors)
    if guide.vendorMode==vendors then return end
    guide.vendorMode=vendors
    guide.filterKey=nil
    local sorts=guide.sorts
    if vendors then
        sorts[3],sorts[4],sorts[5]="Name A-Z",nil,nil
        guide.order="Plan needs first"
        local choices=guide.categories
        for i=#choices,1,-1 do choices[i]=nil end
        choices[1],choices[2],choices[3]="All supplies","Vials","In plan"
        choices[4],choices[5],choices[6]="Tracked","Visited","Current zone"
        for _,job in ipairs(W.jobs) do choices[#choices+1]=job end
    else
        sorts[3],sorts[4],sorts[5]="Lowest skill","Highest skill","Name A-Z"
        guide.order=W.db.gatherOrder
    end
    guide.sort:GenerateMenu()
end

function W.createFieldGuide(parent,jumpToRecipe)
    local guide=CreateFrame("Frame",nil,parent)
    guide:SetAllPoints()
    guide.method,guide.buttons,guide.vendorMode="All",{},false
    buildList(guide)
    buildDetails(guide,jumpToRecipe)
    function guide:draw(goals)
        if not self.materials or self.reagentsRevision~=W.reagentsRevision then
            self.materials=catalog()
            self.supplies=nil
            self.reagentsRevision=W.reagentsRevision
        end
        local reference,count=showMethods(self)
        if not count then return end -- Clearing a stale search already triggered a redraw.
        if not goals then goals=select(5,W.plan()) end
        local targets={}
        for _,goal in ipairs(goals) do targets[goal.item]=goal end
        local query=self.search:GetText():lower()
        local rows,current={}
        local items=self.vendorMode and supplyList(self) or self.materials
        for id,item in pairs(items) do
            if self.vendorMode or ((reference or W.gatheringSkills[item.method]) and (self.method=="All" or item.method==self.method)) then
                local areas,skill={},nil
                for _,area in ipairs(item.areas) do
                    if (self.filter~="Visited" or area.observed)
                        and (self.filter~="Current zone" or area.localMap) and matches(area,query) then
                        areas[#areas+1]=area
                        local rank=area.skill
                        if rank and (not skill or rank<skill) then skill=rank end
                    end
                end
                if #areas>0 or (self.vendorMode and #item.areas==0 and matches({search=item.name:lower()},query)) then
                    local entry={item=id,name=item.name,method=item.method,areas=areas,
                        target=targets[id],uses=item.uses,priority=priority(item,targets),
                        skill=skill,bonus=areas[1] and areas[1].bonus,intermediate=item.intermediate}
                    -- A search for Dreamfoil can also match bonus drops from it.
                    -- Keep the named material ahead of those indirect matches.
                    if query~="" then
                        local name=item.name:lower()
                        entry.match=name==query and 2 or (name:find(query,1,true) and 1 or 0)
                    end
                    if inCategory(self.filter,entry) then
                        if self.vendorMode then matchingOffer(entry) end
                        rows[#rows+1]=entry
                        if id==self.selected then current=entry end
                    end
                end
            end
        end
        sortMaterials(rows,self.order)
        showItem(self,current or rows[1])
        -- A pickup can change the order. Keep a visible selection on screen
        -- without snapping back when the player has scrolled past it.
        local list=self.items
        if current and (self.focusItem or onPage(list,current.item)) then
            for i,row in ipairs(rows) do
                if row==current then
                    list.offset=math.max(i-#list.rows,math.min(i-1,list.offset))
                    break
                end
            end
        end
        self.focusItem=nil
        list:set(rows,"No matches. Try a different name, zone or gathering method.")
        local hint="Material, zone or creature."
        if self.vendorMode then hint="Search by item, seller or zone."
        elseif self.order=="Lowest skill" or self.order=="Highest skill" then
            hint=rows[1] and not rows[1].skill and "No ranks. Showing A-Z." or "Lowest matching skill."
        elseif self.order=="Highest price" then hint="Unpriced items last."
        elseif count==0 then hint="Full guide." end
        self.hint:SetText(#rows.." found  ·  "..hint)
    end
    function guide:reset()
        self.selected=self.focusItem
        self.items.offset,self.recipes.offset,self.zones.offset=0,0,0
        self:draw()
    end
    function guide:selectMethod(method,searchText,reference,focusItem)
        switchCatalog(self,method=="Vendors")
        self.filter=self.vendorMode and "All supplies" or "All materials"
        self.category:GenerateMenu()
        self.focusItem=focusItem
        self.method=(self.vendorMode or self.buttons[method]) and method or "All"
        self.reference=reference or (self.method~="All" and not W.gatheringSkills[self.method])
        self.search:ClearFocus()
        if self.search:GetText()~=(searchText or "") then self.search:SetText(searchText or "")
        else self:reset() end
    end
    guide.search=UI.place(CreateFrame("EditBox",nil,guide,"SearchBoxTemplate"),75,35,150,23)
    guide.search:SetAutoFocus(false)
    guide.search:SetMaxLetters(72)
    guide.search:HookScript("OnTextChanged",function() guide:reset() end)
    guide.search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    for method,width in pairs(widths) do
        guide.buttons[method]=UI.button(guide,232,34,width,method,function()
            guide:selectMethod(method,guide.search:GetText(),guide.reference)
        end)
    end
    return guide
end

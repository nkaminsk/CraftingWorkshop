local _, W = ...
local UI = W.ui

local function recipesFor(guide,item)
    local uses={}
    local jobFilter=W.byJob[guide.filter] and guide.filter~=W.jobs[1]
    -- Mining includes gatherable items that have no smelting recipe.
    if item.jobs and not item.jobs[guide.filter] then jobFilter=false end
    for _,use in ipairs(item.uses) do
        local job=use.recipe.job
        if jobFilter then
            if job==guide.filter then uses[#uses+1]=use end
        elseif W.guideJobs[job] or W.db.plan[use.recipe.id] or guide.allUses then
            uses[#uses+1]=use
        end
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
    for _,area in ipairs(entry.areas) do if area.kind=="Zone" then maps[area.map]=true end end
    for _,other in pairs(materials) do
        if other.method~=entry.method and W.gatheringSkills[other.method] then
            for _,area in ipairs(other.areas) do
                if area.kind=="Zone" and maps[area.map] then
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
    row.view:SetShown(area.recipe~=nil)
    row.coords:SetSize((available or area.recipe) and 173 or 288,25)
    if area.recipe then
        UI.priceText(row.coords,area.recipe.name.."  ·  "..W.status(area.recipe))
        return
    end
    if area.seller or area.method=="Skinning" then
        -- A pin marks a reported area. Keep the creature and level visible.
        UI.priceText(row.coords,area.seller or area.coords)
        return
    end
    if area.chance then UI.priceText(row.coords,area.detail) return end
    if not index then UI.priceText(row.coords,area.bonus or area.coords) return end
    local point=("%.1f, %.1f"):format(x*100,y*100)
    if area.kind=="Mob" then
        point=area.title.."  ·  "..point
    elseif area.bonus then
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
    guide.levelLabel=UI.label(box,156,55,45,20,"GameFontNormalSmall","Level","CENTER")
    guide.sourceLabel=UI.label(box,209,55,285,20,"GameFontNormalSmall","Coordinates")
    guide.zones=UI.list(box,9,77,517,7,25,function(row)
        row.zone=UI.label(row,5,0,138,25,"GameFontHighlight")
        row.level=UI.label(row,147,0,45,25,"GameFontHighlightSmall","","CENTER")
        row.coords=UI.label(row,200,0,288,25,"GameFontHighlightSmall")
        row.waypoint=W.waypointButton(row,378,0,110,showPoint)
        row.view=UI.button(row,378,0,110,"View recipe",function()
            if row.entry.recipe then jumpToRecipe(row.entry.recipe) end
        end,function() return row.entry.recipe and row.entry.recipe.id end)
        row:SetScript("OnClick",function(self)
            if self.entry.recipe then jumpToRecipe(self.entry.recipe) return end
            if not self.entry.map then return end
            W.pin(self.entry)
            showPoint(self,self.entry)
        end)
    end,function(row,area)
        local skill=area.method and area.method:match("^Mining (%d+)")
        local zone=area.zone or (skill and (area.title.."  ·  "..skill) or area.title)
        if area.seller then
            local status=area.condition or (area.observed and "Seen" or "Reported")
            zone=zone.."  ·  "..status..(area.reportedPin and " ~" or "")
        end
        UI.priceText(row.zone,zone)
        row.level:SetText(not area.instance and W.zoneLevelRange(area.map) or "")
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
            elseif use.recipe.item then jumpToRecipe(use.recipe) end
        end)
        UI.iconTip(row,function(self)
            local id=(self.entry.material or self.entry.recipe).item
            if not id then return end
            UI.itemTip(id)
            if self.entry.recipe then
                local ask,label,stamp=W.lastScanAsk(id)
                UI.pair(label.."  ·  AH each",W.money(ask))
                if stamp then UI.line(date("%b %d, %H:%M",stamp).."  ·  "..W.marketKey()) end
            end
        end)
    end,function(row,use)
        local enchant=use.recipe and not use.recipe.item
        row.icon:SetShown(not enchant)
        row.iconButton:SetShown(not enchant)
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
        row.title:SetText(recipe.name)
        row.mat:SetText(recipe.job.."  ·  "..use.quantity.." × "..W.itemName(use.ingredient))
        if enchant then
            row.iconButton.searchID=nil
            row.ask:SetText("")
            row.status:SetText("Direct enchant")
            return
        end
        UI.itemIcon(row.icon,recipe.item)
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
    UI.priceText(guide.title,entry and entry.name or guide.indexShown and "Choose a profession"
        or guide.fold:IsShown() and "Expand a category" or "No matching materials")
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
    local areas=entry and entry.areas or {}
    local first=areas[1]
    local kind=first and first.kind
    local zone,source,hint="Zone or source","How to get it",""
    local level,mixed=false,false
    for _,area in ipairs(areas) do
        if not area.instance and W.zoneLevels[area.map] then level=true end
        if area.group~=first.group then mixed=true end
    end
    if mixed then
        hint="Click a location or a recipe to open it."
    elseif kind=="Mob" or (first and first.group=="Creature drops") then
        zone,source="Zone or dungeon","Creature  ·  Reported location"
        hint=first.points and "Pins mark reported areas. Creatures roam." or "Click a zone to open its map."
        if first.instance then hint="Click a dungeon to open its entrance zone." end
    elseif kind=="Zone" then
        local skinning=entry.method=="Skinning"
        zone=entry.method=="Mining" and "Zone  ·  Mining skill" or "Reported zones"
        source=entry.bonus and "Chance from" or skinning and "Creatures to skin" or "Coordinates"
        hint="Click a zone to open its map."
        for _,area in ipairs(areas) do
            if area.points and #area.points>=2 then
                if skinning then hint="Pins mark reported areas. Creatures roam."
                else
                    if not entry.bonus then source="Next point" end
                    hint="Click a zone to open its map. Repeat to cycle points."
                end
                break
            end
        end
        if entry.mixed then source="Next point or bonus source" end
        hint=W.harvestHints[id] or hint
    elseif guide.vendorMode or kind=="Vendor" then
        zone,source="Location  ·  Source","Merchant"
        hint="Seen on this character or reported. ~ Approximate pin."
    elseif kind=="Recipe" then
        zone,source="Profession","Crafting recipe"
        hint="Open a recipe to see its ingredients."
    elseif first and first.map then hint="Click a location to open its map." end
    guide.levelLabel:SetShown(level)
    guide.zoneLabel:SetText(entry and zone or "")
    guide.sourceLabel:SetText(entry and source or "")
    guide.zoneHint:SetText(entry and hint or "")
    guide.zones:set(areas,guide.indexShown and "Select a profession on the left to see its materials.\nSearch by name, creature or zone across all professions."
        or guide.vendorMode and "No known seller. Visit a merchant to record their stock."
        or guide.fold:IsShown() and "Choose a material to see where to get it." or "Search for a material or zone.")
    local uses=entry and recipesFor(guide,entry) or {}
    local shared=entry and not guide.vendorMode and #uses==0 and W.hasGatheringPair() and W.gatheringSkills[entry.method]
    guide.relatedTitle:SetText(shared and "Also in these zones" or entry and "Used in recipes" or "")
    if shared then
        guide.recipes:set(sharedZones(guide.materials,entry),"No other learned gathering skill has a reported source in these zones.")
    else
        guide.recipes:set(uses,entry and "No recipes in your current professions use this material." or "")
    end
    local _,priceLabel=W.lastScanAsk(nil)
    guide.relatedHint:SetText(shared and "Click a material for its sources." or (#uses>0 and priceLabel.."  ·  AH each" or ""))
end

local materialSorts={"Plan needs first","Profession","Highest price","Lowest skill","Highest skill","Name A-Z"}
local vendorSorts={"Plan needs first","Highest price","Name A-Z"}

local function selectProfession(guide,name)
    guide.filter=name
    guide.category:GenerateMenu()
    guide:reset()
end

local function buildList(guide)
    local box=UI.box(guide,10,70,507,508)
    guide.categories={"All materials"}
    guide.sorts={unpack(materialSorts)}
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
        if guide.order=="Profession" then
            guide.method="All"
        elseif guide.filterKey=="Profession" and guide.filter~=W.jobs[1] then
            -- Keep a focused job when comparing its prices or skill ranks.
            local job=guide.filter
            guide.reference=not (W.guideJobs[job] or W.gatheringSkills[job])
            if not W.byJob[job] then guide.method=job end
        end
        guide:reset()
    end,guide)
    guide.heading=UI.label(box,14,39,235,22,"GameFontNormal","Gathering materials")
    guide.bagLabel=UI.label(box,267,39,42,22,"GameFontNormalSmall","Bags","RIGHT")
    guide.needLabel=UI.label(box,313,39,44,22,"GameFontNormalSmall","Need","RIGHT")
    guide.priceLabel=UI.label(box,361,39,106,22,"GameFontNormalSmall","AH each","RIGHT")
    guide.items=UI.list(box,9,63,490,12,33,function(row)
        row.band=UI.background(row,0.45,0.32,0.13,0.4)
        row.category=UI.label(row,9,0,333,33,"GameFontNormal")
        row.count=UI.label(row,344,0,114,33,"GameFontNormalSmall","","RIGHT")
        row.icon=UI.icon(row,4,3,27)
        row.title=UI.label(row,39,0,215,17,"GameFontHighlight")
        row.detail=UI.label(row,39,17,215,15,"GameFontHighlightSmall")
        row.bags=UI.label(row,258,0,42,33,"GameFontHighlightSmall","","RIGHT")
        row.need=UI.label(row,304,0,44,33,"GameFontHighlightSmall","","RIGHT")
        row.price=UI.label(row,352,0,106,33,"GameFontHighlightSmall","","RIGHT")
        row:SetScript("OnClick",function(self)
            if self.entry.profession then
                selectProfession(guide,self.entry.name)
            elseif self.entry.category then
                guide.closed[self.entry.key]=not self.entry.collapsed
                guide:draw(nil,self.entry.collapsed and self.entry)
            else
                showItem(guide,self.entry)
                guide.items:draw()
            end
        end)
        UI.iconTip(row,function(self) if self.entry.item then UI.itemTip(self.entry.item) end end)
    end,function(row,entry)
        local header=entry.category==true
        if row.header~=header then
            row.header=header
            row.band:SetShown(header)
            row.category:SetShown(header)
            row.count:SetShown(header)
            row.icon:SetShown(not header)
            row.iconButton:SetShown(not header)
            row.title:SetShown(not header)
            row.detail:SetShown(not header)
            row.bags:SetShown(not header)
            row.need:SetShown(not header)
            row.price:SetShown(not header)
        end
        if header then
            row.selection:Hide()
            row.iconButton.searchID=nil
            if entry.profession then
                local learned=entry.learned and "   |cff8ae68cLearned|r" or ""
                row.category:SetText("|T"..UI.professionTexture(entry.name)..":20:20|t  "..entry.name..learned)
            else
                row.category:SetText((entry.collapsed and "[+]  " or "[-]  ")..entry.name)
            end
            row.count:SetText(entry.count..(entry.count==1 and " item" or " items"))
            return
        end
        local target=entry.target
        UI.itemIcon(row.icon,entry.item)
        UI.priceText(row.title,entry.name)
        local method=entry.method..(entry.skill and " "..entry.skill or "")
        local areas=entry.areas
        if not guide.vendorMode then
            local detail
            if areas[1].kind=="Market" then detail="No confirmed source"
            elseif areas[1].recipe then detail=areas[1].recipe.job.."  ·  Crafted"
            elseif areas[1].group=="Creature drops" then detail="Drop  ·  "..areas[1].title
            elseif entry.mixed then detail=method.."  ·  Nodes + chance drops"
            elseif entry.bonus then detail=method.."  ·  Chance drop"
            elseif areas[1].kind=="Zone" then detail=method.."  ·  "..#areas..(#areas==1 and " source" or " sources")
            else detail=areas[1].seller or areas[1].title end
            UI.priceText(row.detail,detail)
        end
        row.bags:SetText(W.bags(entry.item))
        row.need:SetText(target and W.goalColor(target)..target.missing.."|r" or "|cff999999—|r")
        local ask
        if guide.vendorMode then
            local label=entry.visited and "Visited" or "Base price"
            UI.priceText(row.detail,#areas==0 and "No known location" or label.."  ·  "..#areas..(#areas==1 and " seller" or " sellers"))
            ask=entry.ask
        else ask=W.price(entry.item) end
        UI.priceText(row.price,W.money(ask))
        row.selection:SetShown(entry.item==guide.selected)
    end)
    guide.hint=UI.label(box,14,475,245,22,"GameFontDisableSmall")
    guide.closed={}
    guide.fold=UI.button(box,159,474,103,"Collapse all",function()
        for _,row in ipairs(guide.items.data) do
            if row.category then guide.closed[row.key]=guide.collapseAll end
        end
        guide:reset()
    end,function() return guide.fold:GetText() end)
    guide.vendors=UI.button(box,268,474,107,"Vendors",function()
        guide:selectMethod(guide.vendorMode and "All" or "Vendors","")
    end)
    guide.browse=UI.button(box,381,474,111,"Browse all",function()
        if guide.order=="Profession" then selectProfession(guide,W.jobs[1]) return end
        guide:selectMethod("All",guide.search:GetText(),not guide.reference)
    end)
end

local methods={"Herbalism","Fishing","Mining","Skinning"}
local widths={All=42,Herbalism=80,Fishing=64,Mining=63,Skinning=73}

local function updateFilters(guide,options,jobs)
    local key=guide.method=="All" and ("All/"..table.concat(options,"/").."/"..table.concat(jobs,"/")) or guide.method
    if key==guide.filterKey then return end
    local keep=guide.filterKey=="Profession" and guide.filter~=W.jobs[1] and W.byJob[guide.filter]
    guide.filterKey=key
    local groups={Herbalism={"Herbs"},Mining={"Ore","Stone","Gems & minerals"},
        Skinning={"Leather","Hides","Scales & shells"},Fishing={"Oil fish","Other fish"}}
    local choices=guide.categories
    for i=#choices,2,-1 do choices[i]=nil end
    choices[1]="All materials"
    choices[2],choices[3]="In plan","Tracked"
    if guide.method=="All" then
        for _,name in ipairs(jobs) do choices[#choices+1]=name end
        for _,name in ipairs(W.sourceFilters) do
            choices[#choices+1]=name
        end
    end
    local chance,skill=false,false
    for _,method in ipairs(options) do
        if guide.method=="All" or guide.method==method then
            for _,name in ipairs(groups[method]) do choices[#choices+1]=name end
            if method~="Fishing" then chance=true end
            if method=="Herbalism" or method=="Mining" then skill=true end
        end
    end
    if chance then choices[#choices+1]="Chance drops" end
    if skill then for _,band in ipairs(W.gatherSkillBands) do choices[#choices+1]=band end end
    guide.filter=keep and guide.filter or "All materials"
    guide.category:GenerateMenu()
end

-- Keep the full location catalog available for explicit lookups, including
-- fish for an alchemist who hasn't trained Fishing. Only filter this view.
local function showProfessions(guide)
    if guide.filterKey~="Profession" or not guide.professions
        or guide.jobs~=W.guideJobs or guide.gatherers~=W.gatheringSkills then
        local choices=guide.categories
        for i=#choices,1,-1 do choices[i]=nil end
        choices[1]=W.jobs[1]
        guide.professions,guide.reagentCount=W.materialProfessions(guide.materials)
        for _,entry in ipairs(guide.professions) do choices[#choices+1]=entry.name end
        if guide.filterKey~="Profession" then guide.filter=W.jobs[1] end
        guide.jobs,guide.gatherers=W.guideJobs,W.gatheringSkills
        guide.filterKey="Profession"
        guide.category:GenerateMenu()
    end
    local all=guide.filter==W.jobs[1]
    guide.skills,guide.allUses=nil,true
    guide.portraitMethod=all and "Workshop" or guide.filter
    guide.heading:SetText(guide.filter)
    guide.browse:SetShown(not all)
    guide.browse:SetText("All professions")
    for _,button in pairs(guide.buttons) do button:Hide() end
end

local function showMethods(guide)
    guide.priceLabel:SetText(guide.vendorMode and "Vendor each" or "AH each")
    guide.vendors:SetText(guide.vendorMode and "Gathering" or "Vendors")
    guide.search:SetSize(guide.order=="Profession" and 320 or 150,23)
    if guide.order=="Profession" then
        showProfessions(guide)
        return true,1
    end
    if guide.vendorMode then
        guide.allUses=false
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
    local hasSkills=#learned>0 or next(W.guideJobs)~=nil
    local reference=guide.reference or not hasSkills
    local options=reference and methods or learned
    local jobs={}
    for i=2,#W.jobs do
        local job=W.jobs[i]
        if reference or W.guideJobs[job] then jobs[#jobs+1]=job end
    end
    guide.allUses=reference and guide.method=="All"
    updateFilters(guide,options,jobs)
    guide.portraitMethod=guide.method~="All" and guide.method or (#options==1 and options[1] or "Workshop")
    guide.browse:SetShown(hasSkills)
    guide.browse:SetText(reference and "My skills" or "Browse all")
    guide.heading:SetText(guide.method~="All" and guide.method or reference and "All reagents" or "My materials")
    for _,button in pairs(guide.buttons) do button:Hide() end
    if #options>0 then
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
    if not guide.supplies then
        guide.supplies=W.supplyItems()
        for id,item in pairs(guide.supplies) do
            item.areas=W.vendorSources(id,guide.here)
            for _,row in ipairs(item.areas) do
                row.search=(item.name.." "..row.seller.." "..row.title):lower()
            end
        end
    end
    return guide.supplies
end

local function switchCatalog(guide,vendors)
    if guide.vendorMode==vendors then return end
    guide.vendorMode=vendors
    guide.filterKey=nil
    local sorts=guide.sorts
    for i=#sorts,1,-1 do sorts[i]=nil end
    for i,name in ipairs(vendors and vendorSorts or materialSorts) do sorts[i]=name end
    if vendors then
        guide.order="Plan needs first"
        local choices=guide.categories
        for i=#choices,1,-1 do choices[i]=nil end
        choices[1],choices[2],choices[3]="All supplies","Vials","In plan"
        choices[4],choices[5],choices[6]="Tracked","Visited","Current zone"
        for i=2,#W.jobs do choices[#choices+1]=W.jobs[i] end
    else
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
    function guide:draw(goals,expanded)
        local here=C_Map.GetBestMapForUnit("player")
        local side=UnitFactionGroup("player")
        if self.reagentsRevision~=W.reagentsRevision or self.vendorRevision~=W.vendorRevision
            or self.here~=here or self.side~=side or self.products~=W.byProduct then
            self.materials,self.supplies,self.professions=nil,nil,nil
            self.reagentsRevision,self.vendorRevision=W.reagentsRevision,W.vendorRevision
            self.here,self.side,self.products=here,side,W.byProduct
        end
        if not self.vendorMode and not self.materials then self.materials=W.gatheringCatalog() end
        local reference,count=showMethods(self)
        if not count then return end -- Clearing a stale search already triggered a redraw.
        if not goals then goals=select(5,W.plan()) end
        local targets={}
        for _,goal in ipairs(goals) do targets[goal.item]=goal end
        local query=self.search:GetText():lower():match("^%s*(.-)%s*$")
        local items=self.vendorMode and supplyList(self) or self.materials
        local rows,total,grouped=W.gatheringRows(self,items,targets,reference,query)
        self.indexShown=rows==self.professions
        self.bagLabel:SetShown(not self.indexShown)
        self.needLabel:SetShown(not self.indexShown)
        if self.indexShown then self.priceLabel:SetText("Materials") end
        self.fold:SetShown(grouped)
        self.fold:SetText(self.collapseAll and "Collapse all" or "Expand all")
        local current,first
        for _,entry in ipairs(rows) do
            if entry.item then
                first=first or entry
                if entry.item==self.selected then current=entry break end
            end
        end
        showItem(self,current or first)
        -- A pickup can change the order. Keep a visible selection on screen
        -- without snapping back when the player has scrolled past it.
        local list=self.items
        if expanded then
            -- Opening the bottom header should expose its first few items.
            for i,row in ipairs(rows) do
                if row.key==expanded.key then
                    list.offset=math.max(list.offset,i+math.min(3,row.count)-#list.rows)
                    break
                end
            end
        elseif current and (self.focusItem or onPage(list,current.item)) then
            for i,row in ipairs(rows) do
                if row==current then
                    list.offset=math.max(i-#list.rows,math.min(i-1,list.offset))
                    break
                end
            end
        end
        self.focusItem=nil
        list:set(rows,not reference and "No matches in your professions. Try Browse all to search every reagent."
            or "No matches. Try a different name, zone or source.")
        local hint="Material, zone or creature."
        if self.vendorMode then hint="Search by item, seller or zone."
        elseif self.order=="Lowest skill" or self.order=="Highest skill" then
            hint=rows[1] and not rows[1].skill and "No ranks. Showing A-Z." or "Lowest matching skill."
        elseif self.order=="Highest price" then hint="Unpriced items last."
        elseif self.indexShown then hint=#rows.." professions"
        elseif self.order=="Profession" then hint=self.filter
        elseif reference then hint="Full guide." end
        self.hint:SetSize(grouped and 142 or 245,22)
        UI.priceText(self.hint,total.." found"..(grouped and "" or "  ·  "..hint))
    end
    function guide:reset()
        self.selected=self.focusItem
        self.items.offset,self.recipes.offset,self.zones.offset=0,0,0
        self:draw()
    end
    function guide:selectMethod(method,searchText,reference,focusItem)
        switchCatalog(self,method=="Vendors")
        self.focusItem=focusItem
        self.method=(self.vendorMode or self.buttons[method]) and method or "All"
        if not self.vendorMode then
            local order=W.db.gatherOrder
            if order=="Profession" and self.method~="All" then order="Plan needs first" end
            if self.order~=order then self.order=order self.sort:GenerateMenu() end
        end
        self.filter=self.vendorMode and "All supplies" or self.order=="Profession" and W.jobs[1] or "All materials"
        self.category:GenerateMenu()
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

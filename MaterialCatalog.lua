local _,W=...

-- Index by reagent, not by recipe or creature. A material can have many
-- acquisition methods but only one bag count, plan target and tracker row.
local methods={Herbalism=true,Mining=true,Skinning=true,Fishing=true}
local function sourceGroup(row)
    if row.kind=="Zone" then
        local method=row.method:match("^%a+")
        if methods[method] then return method end
        return "Creature drops"
    end
    if row.kind=="Mob" then return "Creature drops" end
    if row.recipe then return "Crafted reagents" end
    if row.kind=="Vendor" then return "Vendor supplies" end
    return row.group or "Other reagents"
end

-- Use the same sources and point arrays as the crafting plan. Normalize
-- only the guide's own rows, keeping the creature name for its map pin.
local function sources(item,zoneName)
    local seen={}
    local raw=W.findSources(nil,item.item,nil,zoneName)
    for _,row in ipairs(raw) do
        if row.kind=="Mob" then seen[row.title]=row.map end
    end
    for _,row in ipairs(raw) do
        local group=sourceGroup(row)
        local spawn=row.kind=="Zone" and group=="Creature drops"
        if not (spawn and seen[row.method]==row.map) then
            row.group=group
            if spawn then
                row.kind,row.title,row.detail="Mob",row.method,row.title
            end
            if row.kind=="Mob" then
                row.zone=row.instance or (row.map and zoneName(row.map)) or "Creature drop"
                row.coords=row.title
            elseif row.recipe then
                row.zone,row.coords=row.recipe.job,row.recipe.name
            elseif row.kind=="Zone" then
                row.skill=tonumber(row.method:match("^%a+ (%d+)"))
                row.coords=row.note or row.creature and (row.creature..(row.levels and ("  ·  Lv. "..row.levels) or "")) or "Open zone map"
            else
                row.coords=row.coords or row.detail
            end
            if row.instance and row.map then row.coords=row.coords.."  ·  "..zoneName(row.map) end
            row.search=table.concat({item.search,group,row.title,row.zone or "",row.method or "",
                row.coords,row.bonus or ""}," "):lower()
            if row.skill and (not item.skill or row.skill<item.skill) then item.skill=row.skill end
            item.bonus=item.bonus or row.bonus
            item.areas[#item.areas+1]=row
            if not item.method or methods[group] or row.recipe and not methods[item.method] then
                item.method=group
            end
        end
    end
end

function W.gatheringCatalog()
    local items,processed={},{}
    for id in pairs(W.byReagent) do
        local name=W.itemName(id)
        items[id]={item=id,name=name,search=name:lower(),areas={},uses={},jobs={}}
    end
    for _,r in ipairs(W.recipes) do
        local method
        if r.job=="Alchemy" and r.name:match(" Oil$") then method="Fishing"
        elseif r.job=="Leatherworking" and r.name:match("^Cured .* Hide$") then method="Skinning" end
        if method then
            for _,mat in ipairs(r.mats) do
                local item,spot=items[mat[1]],W.spots[mat[1]]
                if spot and spot[1].method==method then
                    processed[r.item]=item
                    item.intermediate=r.item
                    item.search=item.search.." "..r.name:lower()
                end
            end
        end
    end
    local function include(recipes)
        for _,r in ipairs(recipes) do
            for _,mat in ipairs(r.mats) do
                local use={recipe=r,ingredient=mat[1],quantity=mat[2]}
                local item,raw=items[mat[1]],processed[mat[1]]
                item.uses[#item.uses+1]=use
                item.jobs[r.job]=true
                -- Keep downstream recipes visible on the raw fish / hide
                -- as well as on the separate processed material.
                if raw and raw~=item then
                    raw.uses[#raw.uses+1]=use
                    raw.jobs[r.job]=true
                end
            end
        end
    end
    include(W.recipes)
    for _,pool in pairs(W.catalogExtras) do include(pool) end
    local names={}
    local function zoneName(map)
        if not names[map] then names[map]=W.zoneName(map) end
        return names[map]
    end
    for _,item in pairs(items) do sources(item,zoneName) end
    return items
end

-- A crafting profession consumes an input. A gathering profession collects
-- it. Mining has both roles, so count a smelting input only once.
local function belongs(item,job)
    return item.jobs[job] or item.method==job
end

function W.materialProfessions(items)
    local jobs,counts,total={},{},0
    for i=2,#W.jobs do counts[W.jobs[i]]=0 end
    for method in pairs(methods) do counts[method]=0 end
    for _,item in pairs(items) do
        total=total+1
        for job in pairs(item.jobs) do counts[job]=counts[job]+1 end
        local method=item.method
        if methods[method] and not item.jobs[method] then counts[method]=counts[method]+1 end
    end
    for name,count in pairs(counts) do
        jobs[#jobs+1]={category=true,key="profession:"..name,name=name,count=count,profession=true,
            learned=W.guideJobs[name] or W.gatheringSkills[name] or false}
    end
    table.sort(jobs,function(a,b)
        if a.learned~=b.learned then return a.learned end
        return a.name<b.name
    end)
    return jobs,total
end

W.sourceFilters={"Creature drops","Crafted reagents","Vendor supplies","Disenchanting","Other reagents"}
local sourceFilters={}
for _,key in ipairs(W.sourceFilters) do sourceFilters[key]=true end
-- Categories describe the material. Prefer the direct gathering rank
-- when both direct and bonus sources match.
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

W.gatherSkillBands={"Skill 1-74","Skill 75-149","Skill 150-224","Skill 225-300"}
local function skillBand(skill)
    return W.gatherSkillBands[math.min(4,1+math.floor(skill/75))]
end

local function inCategory(choice,entry)
    if choice=="All materials" or choice=="All supplies" or sourceFilters[choice] then return true end
    if entry.jobs and W.byJob[choice] then return belongs(entry,choice) end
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
    if entry.skill and choice==skillBand(entry.skill) then return true end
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

-- In the combined view, include both professions' inputs as well as
-- outdoor resources. A manual watch survives profession changes.
local function relevant(item,targets)
    if W.gatheringSkills[item.method] or targets[item.item] or W.db.tracker.gathering[item.item] then return true end
    for job in pairs(item.jobs) do if W.guideJobs[job] then return true end end
    for _,use in ipairs(item.uses) do if W.db.plan[use.recipe.id] then return true end end
    return false
end

local function areaMatches(guide,area,query)
    if guide.filter=="Chance drops" and not area.bonus then return false end
    if guide.filter=="Herbs" and area.bonus then return false end
    if guide.vendorMode then
        if guide.filter=="Visited" and not area.observed then return false end
        if guide.filter=="Current zone" and not area.localMap then return false end
    elseif guide.method~="All" then
        if area.group~=guide.method then return false end
    elseif sourceFilters[guide.filter] and area.group~=guide.filter then return false end
    return query=="" or matches(area,query)
end

local function matchingAreas(guide,item,query)
    if query=="" and guide.method=="All" and not sourceFilters[guide.filter]
        and guide.filter~="Chance drops" and guide.filter~="Herbs" then
        return item.areas,item.skill,item.bonus
    end
    local areas,skill,bonus,primary={}
    for _,area in ipairs(item.areas) do
        if areaMatches(guide,area,query) then
            areas[#areas+1]=area
            if area.group==item.method then primary=true end
            if area.skill and (not skill or area.skill<skill) then skill=area.skill end
            bonus=bonus or area.bonus
        end
    end
    local alternate=not primary and areas[1] and areas[1].group
    return areas,skill,bonus,alternate
end

local function matchingItem(guide,item,query,targets)
    local areas,skill,bonus,alternate=matchingAreas(guide,item,query)
    if #areas==0 and not (guide.vendorMode and #item.areas==0 and matches({search=item.name:lower()},query)) then return end
    -- Direct nodes come first. Keep their gathering rank and category
    -- unless the search or filter isolates a chance source.
    local mixed=bonus and not areas[1].bonus
    if mixed then skill,bonus=areas[1].skill,nil end
    local entry={item=item.item,name=item.name,method=alternate or item.method,areas=areas,
        target=targets[item.item],uses=item.uses,priority=priority(item,targets),
        skill=skill,bonus=bonus,mixed=mixed,intermediate=item.intermediate,jobs=item.jobs}
    if guide.order~="Profession" and not inCategory(guide.filter,entry) then return end
    if query~="" then
        local name=item.name:lower()
        -- A skill search such as Herbalism 290 should find Icecap before
        -- any of the plants occasionally harvested with it.
        local direct=not bonus and areas[1] and areas[1].method
        entry.match=name==query and 2 or (name:find(query,1,true) or direct and direct:lower()==query) and 1 or 0
    end
    if guide.vendorMode then matchingOffer(entry) end
    return entry
end

local herbOrder={}
for rank,band in ipairs(W.gatherSkillBands) do herbOrder["Herbs  ·  "..band]=rank end

local function professionGroup(entry,large)
    if entry.method=="Herbalism" then
        if entry.bonus then return "Chance drops" end
        if large.Herbalism and entry.skill then return "Herbs  ·  "..skillBand(entry.skill) end
    elseif entry.method=="Crafted reagents" and large[entry.method] then
        local recipes=W.byProduct[entry.item]
        local job=recipes[1].job
        for i=2,#recipes do
            if recipes[i].job~=job then return "Crafted  ·  Multiple professions" end
        end
        return "Crafted  ·  "..job
    end
    return materialType(entry) or entry.method
end

-- Group once after sorting. Search and explicit price, skill or name sorts
-- stay flat. Each profession remembers its own expanded categories.
local function grouped(guide,rows)
    local groups,order={},{}
    local byJob=guide.order=="Profession"
    local prefix=byJob and (guide.filter.."/") or ""
    -- Split groups longer than two pages without creating a header for
    -- every occasional herb or crafted component.
    local large={}
    if byJob then
        local counts={}
        for _,row in ipairs(rows) do
            local method=row.method
            counts[method]=(counts[method] or 0)+1
            if counts[method]>2*#guide.items.rows then large[method]=true end
        end
    end
    for _,entry in ipairs(rows) do
        local key=entry.target and "In plan" or byJob and professionGroup(entry,large) or entry.method
        if not groups[key] then
            groups[key]={}
            order[#order+1]=key
        end
        local group=groups[key]
        group[#group+1]=entry
        if guide.focusItem==entry.item then guide.closed[prefix..key]=false end
    end
    -- Never bury a learned gathering skill below unrelated materials just
    -- because the latter happen to come first alphabetically.
    local function rank(key)
        if key=="In plan" then return 1 end
        local method=groups[key][1].method
        if W.gatheringSkills[method] then return 2 end
        if key=="Creature drops" then return 3 end
        return 4
    end
    table.sort(order,function(a,b)
        local left,right=rank(a),rank(b)
        if left~=right then return left<right end
        if byJob then
            if herbOrder[a] and herbOrder[b] then return herbOrder[a]<herbOrder[b] end
            return a<b
        end
        local first,second=groups[a][1],groups[b][1]
        if first.priority~=second.priority then return first.priority>second.priority end
        return a<b
    end)
    local data,open={},false
    for i,name in ipairs(order) do
        local group,key=groups[name],prefix..name
        if byJob and guide.closed[key]==nil then
            guide.closed[key]=name~="In plan" and (i>1 or #group+#order>#guide.items.rows)
        end
        local closed=guide.closed[key]==true
        data[#data+1]={category=true,key=key,name=name,count=#group,collapsed=closed}
        if not closed then
            open=true
            for _,entry in ipairs(group) do data[#data+1]=entry end
        end
    end
    guide.collapseAll=open
    return data
end

function W.gatheringRows(guide,items,targets,reference,query)
    local byJob=guide.order=="Profession"
    local all=guide.filter==W.jobs[1]
    if byJob and all and query=="" then
        return guide.professions,guide.reagentCount,false
    end
    local rows={}
    for _,item in pairs(items) do
        local include
        if byJob then include=all or belongs(item,guide.filter)
        elseif guide.vendorMode then include=true
        elseif guide.method=="All" then include=reference or relevant(item,targets)
        else include=item.method==guide.method end
        if include then
            local entry=matchingItem(guide,item,query,targets)
            if entry then rows[#rows+1]=entry end
        end
    end
    sortMaterials(rows,guide.order)
    local group=guide.method=="All" and query=="" and #rows>0 and (byJob or
        (guide.order=="Plan needs first" and (guide.filter=="All materials" or W.byJob[guide.filter]~=nil)))
    local data=group and grouped(guide,rows) or rows
    return data,#rows,group
end

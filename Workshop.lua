local _, W = ...
local floor = math.floor
local MAX_CRAFTS=9999

W.jobs = {"All professions", "Alchemy", "Blacksmithing", "Cooking", "Enchanting",
          "Engineering", "First Aid", "Leatherworking", "Mining", "Tailoring"}
W.filters = {"All recipes", "Learned", "Unlearned", "Profitable", "Known & profitable", "In bags",
             "Bags + bank", "Buy missing"}

-- Faction Banners have separate outputs. Filter before indexing so every
-- view, including the planner, sees the same variant for this character.
local function indexRecipes()
    local faction=UnitFactionGroup("player")
    W.pendingFaction=faction~="Horde" and faction~="Alliance"
    W.byID, W.byProduct, W.byReagent, W.byJob = {}, {}, {}, {}
    -- An enchant-only input is still a reagent for Gathering, prices and
    -- the tracker. It has no item output to invalidate in the planner.
    for _,pool in pairs(W.catalogExtras) do
        for _,recipe in ipairs(pool) do
            for _,mat in ipairs(recipe.mats) do
                W.byReagent[mat[1]]=W.byReagent[mat[1]] or {}
            end
        end
    end
    for _, job in ipairs(W.jobs) do W.byJob[job] = {} end
    local catalog=W.recipes
    W.recipes={}
    for _,recipe in ipairs(catalog) do
        if recipe.faction and not W.pendingFaction and recipe.faction~=faction then
            W.names[recipe.item]=nil
        else
            W.recipes[#W.recipes+1]=recipe
            W.byID[recipe.id]=recipe
            table.insert(W.byJob[recipe.job],recipe)
            local products=W.byProduct[recipe.item] or {}
            products[#products+1]=recipe
            W.byProduct[recipe.item]=products
            for _,mat in ipairs(recipe.mats) do
                local uses=W.byReagent[mat[1]] or {}
                uses[#uses+1]=recipe.item
                W.byReagent[mat[1]]=uses
            end
        end
    end
end

function W.now()
    return GetServerTime()
end

function W.note(message)
    print("|cffffd100Crafting Workshop|r  " .. message)
end

function W.money(amount, signed)
    if amount == nil then return "|cff9d9d9d—|r" end
    local value = floor(math.abs(amount) + 0.5)
    local sign = ""
    if amount ~= 0 then
        if amount < 0 then sign = "-"
        elseif signed then sign = "+" end
        if math.abs(amount)<1 then
            return sign.."<"..C_CurrencyInfo.GetCoinTextureString(1, 12)
        end
    end
    -- Keep every denomination, including the last copper, in price columns.
    local compact=value>=1000000
    local coins=C_CurrencyInfo.GetCoinTextureString(value,compact and 8 or 12)
    if compact then coins=coins:gsub("|t +","|t") end
    return sign..coins
end

-- Unknown stock cannot supply a recipe or confirm delivery of a batch.
function W.readBagCount(id)
    local count=C_Item.GetItemCount(id,false,false,false,false)
    if issecretvalue and issecretvalue(count) then return end
    if type(count)=="number" and count>=0 and count<math.huge and count==floor(count) then return count end
end

function W.bags(id)
    return W.readBagCount(id) or 0
end

function W.itemName(id)
    return W.names[id] or ("Item " .. tostring(id))
end

-- Browsing the catalog never changes this character's profession set.
local skillLines = {[171]="Alchemy",[164]="Blacksmithing",[185]="Cooking",
    [333]="Enchanting",[202]="Engineering",[129]="First Aid",[165]="Leatherworking",
    [186]="Mining",[197]="Tailoring"}
local gatheringLines = {[182]="Herbalism",[186]="Mining",[356]="Fishing",[393]="Skinning"}
local visible = {}
W.jobOptions = {}
W.myJobs = "My professions"

function W.matchesProfession(base,job)
    if base.professionID and base.professionID>0 then return skillLines[base.professionID]==job end
    return base.professionName==job
end

function W.hasGatheringPair()
    local g=W.gatheringSkills
    return (g.Herbalism and (g.Mining or g.Skinning)) or (g.Mining and g.Skinning) or false
end

function W.visibleJob(job)
    return visible[job]==true
end

-- A catalog selection is independent of the skill check. A stale saved
-- recipe must not grant a craft before the spell book has been rechecked.
function W.browseOnly(recipe)
    return GetProfessions and GetProfessionInfo and not visible[recipe.job]
end

function W.learned(recipe)
    return W.db.known[recipe.id] and not W.browseOnly(recipe)
end

local function positiveInteger(n)
    return type(n)=="number" and n>0 and n<math.huge and n==floor(n)
end

-- Keep the original rows intact. A correction can change amounts only,
-- never the ingredient set, its display order or another character's data.
local originals={}
local function setCounts(recipe,counts,hasNoCost)
    local id=recipe.id
    local base=originals[id] or recipe.mats
    local changed,override=false,false
    if counts then
        local size=0
        for _ in pairs(counts) do size=size+1 end
        if size~=#base then return false end
        for i,mat in ipairs(base) do
            local n=counts[mat[1]]
            if not positiveInteger(n) then return false end
            if n~=recipe.mats[i][2] then changed=true end
            if n~=mat[2] then override=true end
        end
    else
        changed=originals[id]~=nil
    end
    if not changed then return false end
    if hasNoCost then
        local ok,free=pcall(hasNoCost,id)
        if not ok or type(free)~="boolean" then return false,"loading" end
        if free then return false end
    end
    if override then
        local mats={}
        for i,mat in ipairs(base) do mats[i]={mat[1],counts[mat[1]]} end
        originals[id],recipe.mats=base,mats
        W.db.reagentCounts[id]=counts
    else
        originals[id],recipe.mats=nil,base
        W.db.reagentCounts[id]=nil
    end
    W.reagentsRevision=(W.reagentsRevision or 0)+1
    return true
end

local function forgetQuantities(recipe)
    W.db.yields[recipe.id]=nil
    setCounts(recipe,nil)
end

-- Only slotted crafting professions below the final cap need a skill-up
-- column. Keep live difficulty readings only while the rank stays current.
local skills={}
local function progression(job,line,rank,cap)
    local lookup=C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
    if lookup then
        local ok,info=pcall(lookup,line)
        if ok and type(info)=="table" and type(info.skillLevel)=="number" and info.skillLevel>0 then
            rank,cap=info.skillLevel,info.maxSkillLevel or cap
        end
    end
    if type(rank)~="number" or not (rank>0 and rank<300) then return end
    local capped=type(cap)=="number" and cap>0 and rank>=cap
    local old=skills[job]
    if old and old.rank==rank and old.capped==capped then return old end
    return {rank=rank,capped=capped}
end

function W.showSkillUps(job)
    job=job or W.db.job
    if job==W.myJobs or job==W.jobs[1] then return next(skills)~=nil end
    return skills[job]~=nil
end

-- Enum.TradeskillRelativeDifficulty in Forever. The game supplies colors
-- but no exact probability. Interpolate from yellow to gray for a base
-- estimate, without assuming any particular talent bonus.
local optimal,medium,easy,trivial=0,1,2,3
local colors={[optimal]="|cffff8000",[medium]="|cffffff00",[easy]="|cff40d940",[trivial]="|cffaaaaaa"}
function W.recipeSkill(recipe,learned)
    local skill=skills[recipe.job]
    if not skill then return end
    local rank,id=skill.rank,recipe.id
    if learned==nil then learned=W.learned(recipe) end
    if not learned and not recipe.skill then return end
    if not learned and rank<recipe.skill then
        return "|cffff6666",tostring(recipe.skill)
    end
    local band=W.skillBands[id]
    if not band then return end
    local yellow=band.yellow
    local gray=learned and skill.gray and skill.gray[id] or band.gray
    -- At a training cap the client can mark every recipe trivial. Use
    -- the bands there to distinguish recipes worth training for.
    local level=learned and not skill.capped and skill.level and skill.level[id]
    if not colors[level] then
        if rank>=gray then level=trivial
        elseif rank<yellow then level=optimal
        elseif 2*rank>=yellow+gray then level=easy
        else level=medium end
    end
    local color=colors[level]
    if level==trivial then return color,"0%",0 end
    if skill.capped then return color,"Train" end
    if level==optimal then return color,"~100%",100 end
    -- A changed live threshold can invalidate a bundled range.
    if rank<yellow or rank>=gray then return color end
    local chance=floor(100*(gray-rank)/(gray-yellow)+0.5)
    return color,"~"..chance.."%",chance
end

local function characterJobs()
    local jobs, gathering, current = {}, {}, {}
    W.professionIcons={}
    local canReadSlots=GetProfessions and GetProfessionInfo
    if canReadSlots then
        local slots = {GetProfessions()}
        for i=1,7 do
            local index=slots[i]
            if index and index>0 then
                local _,icon,rank,cap,_,_,line=GetProfessionInfo(index)
                local job=skillLines[line]
                if job then
                    jobs[job]=true
                    current[job]=progression(job,line,rank,cap)
                end
                local method=gatheringLines[line]
                if method and (rank or 0)>0 then gathering[method]=true end
                if (job or method) and ((type(icon)=="number" and icon>0) or (type(icon)=="string" and icon~="")) then
                    W.professionIcons[job or method]=icon
                end
            end
        end
    end
    -- Some clients omit secondary skills from the profession slots.
    -- Saved recipe scans outlive a dropped skill, so use live ranks here.
    local lookup=C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
    if lookup then
        for line,method in pairs(gatheringLines) do
            if not gathering[method] and (not canReadSlots or method=="Fishing") then
                local ok,info=pcall(lookup,line)
                if ok and info and (info.skillLevel or 0)>0 then gathering[method]=true end
            end
        end
    end
    -- Empty live slots mean the character has no crafting professions.
    -- Only fall back to saved scans when the slot API is unavailable.
    local liveJobs=jobs
    if not canReadSlots then
        jobs={}
        for job in pairs(W.db.studied) do
            if W.byJob[job] then jobs[job]=true end
        end
        for id in pairs(W.db.known) do
            local r=W.byID[id]
            if r then jobs[r.job]=true end
        end
    end
    if canReadSlots and W.activeJob and not jobs[W.activeJob] then
        W.activeJob=nil
    elseif W.activeJob then
        jobs[W.activeJob]=true
        liveJobs[W.activeJob]=true
    end
    local guideJobs=(canReadSlots or next(gathering)) and liveJobs or jobs
    if not canReadSlots and not next(jobs) then jobs={Alchemy=true} end
    skills=current
    return jobs,gathering,guideJobs
end

function W.refreshJobs(reset)
    local previous=visible
    visible,W.gatheringSkills,W.guideJobs=characterJobs()
    W.skillRevision=(W.skillRevision or 0)+1
    local changed=false
    -- The dropdown holds this table by reference. Keep owned professions
    -- first, followed by the full catalog and the remaining professions.
    local choices=W.jobOptions
    for i=#choices,1,-1 do choices[i]=nil end
    for i=2,#W.jobs do
        local job=W.jobs[i]
        if previous[job]~=visible[job] then changed=true end
        if visible[job] then choices[#choices+1]=job end
    end
    if #choices>1 then table.insert(choices,1,W.myJobs) end
    choices[#choices+1]=W.jobs[1]
    for i=2,#W.jobs do
        local job=W.jobs[i]
        if not visible[job] then choices[#choices+1]=job end
    end
    W.defaultJob=choices[1]
    if reset or changed then W.db.job=W.defaultJob end
    if changed and not reset then
        for id in pairs(W.db.known) do
            local r=W.byID[id]
            if r and previous[r.job] and not visible[r.job] then forgetQuantities(r) end
        end
    end
    if changed and W.market then W.invalidate() end
    return changed
end

function W.marketKey()
    return W.db.neutral and "Blackwater" or (UnitFactionGroup("player") or "Faction")
end

function W.useMarket(confirmedHouse)
    local key = confirmedHouse or W.marketKey()
    local db = W.db
    db.markets[key] = db.markets[key] or {}
    W.market = db.markets[key]
    W.cut = db.neutral and 15 or 5
    W.prepareMarket()
    W.invalidate()
end

-- Strip the retired 0.1–0.3 features for this character. Visit inactive
-- markets too so switching houses cannot restore a legacy price override.
-- Keep the existing scan timestamps, books, profession data and plan.
local function upgrade(db)
    local legacy=type(db.schema)~="number" or db.schema<4
    for key,market in pairs(db.markets) do
        if type(market)~="table" then db.markets[key]=nil
        elseif legacy then market.overrides=nil end
    end
    if legacy then db.runs,db.schema=nil,4 end
end

function W.init()
    if not W.byID or W.pendingFaction then indexRecipes() end
    if type(CraftingWorkshopDB)~="table" then CraftingWorkshopDB={} end
    local db = CraftingWorkshopDB
    W.db = db
    W.initScanCooldown(db)
    for _, key in ipairs({"markets", "known", "studied", "plan", "shops", "sources", "yields"}) do
        if type(db[key])~="table" then db[key]={} end
    end
    upgrade(db)
    W.pruneHistory(W.now())
    W.prepareVendors()
    -- Removed recipes cannot be crafted or selected. Keep old quantities
    -- outside the queue so they cannot hold reserved materials forever.
    for id,count in pairs(db.plan) do
        if not positiveInteger(count) then db.plan[id]=nil
        elseif not W.byID[id] then
            if type(db.unavailablePlan)~="table" then db.unavailablePlan={} end
            db.unavailablePlan[id]=count
            db.plan[id]=nil
        elseif count>MAX_CRAFTS then db.plan[id]=MAX_CRAFTS
        end
    end
    if not next(db.plan) or type(db.reserved)~="table" then db.reserved={} end
    for id,count in pairs(db.reserved) do
        if not W.names[id] or not positiveInteger(count) then db.reserved[id]=nil end
    end
    if type(db.byCategory)~="boolean" then db.byCategory=true end
    if type(db.tracker)~="table" then db.tracker={} end
    if type(db.tracker.hidden)~="table" then db.tracker.hidden={} end
    if type(db.tracker.gathering)~="table" then db.tracker.gathering={} end
    local saved=db.reagentCounts
    db.reagentCounts={}
    for id in pairs(originals) do
        if W.byID[id] then setCounts(W.byID[id],nil) else originals[id]=nil end
    end
    W.refreshJobs(true)
    local build=GetBuildInfo and select(2,GetBuildInfo())
    if db.reagentBuild~=build or type(db.yields)~="table" then db.yields={} end
    for id,quantity in pairs(db.yields) do
        if not W.byID[id] or not db.known[id] or not positiveInteger(quantity) then db.yields[id]=nil end
    end
    -- Profession slots can load later than saved recipes. W.learned still
    -- requires a current slot before allowing the character to craft.
    if type(saved)=="table" and db.reagentBuild==build then
        for id,counts in pairs(saved) do
            local r=W.byID[id]
            if r and db.known[id] and type(counts)=="table" then setCounts(r,counts) end
        end
    end
    db.reagentBuild=build
    local valid = false
    for _,filter in ipairs(W.filters) do if filter==db.filter then valid=true break end end
    if not valid then db.filter = W.filters[1] end
    if not W.byID[db.selected] then db.selected = 17574 end
    W.useMarket()
end

function W.status(recipe)
    if W.browseOnly(recipe) then return "Unlearned" end
    if W.db.known[recipe.id] then return "Learned" end
    if W.db.studied[recipe.job] then return "Unlearned" end
    return "Unchecked"
end

-- The learn event can arrive before both the spellbook and the profession
-- list update. Give the live data the same window as our scan retries.
local learnedUntil={}
function W.recipeLearned(id)
    learnedUntil[id]=GetTime()+2
    if W.db.known[id] then return end
    W.db.known[id]=true
    W.invalidate()
    W.refresh()
end

local function waitingForRecipe(id)
    if not learnedUntil[id] then return false end
    if GetTime()<learnedUntil[id] then return true end
    learnedUntil[id]=nil
    return false
end

-- Dropped professions can no longer be opened for a recipe scan. Recheck
-- only previously learned spells and keep saved plans and incomplete reads.
function W.recheckKnown()
    local isKnown = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    if not isKnown then return end
    local changed = false
    for id in pairs(W.db.known) do
        if W.byID[id] and not waitingForRecipe(id) then
            local ok, learned = pcall(isKnown, id)
            if ok and learned == false then
                W.db.known[id] = nil
                forgetQuantities(W.byID[id])
                changed = true
            end
        end
    end
    if changed then W.invalidate() end
    return changed
end

function W.yield(recipe)
    return W.db.yields[recipe.id] or recipe.yield
end

-- Several recipes can produce the same item. A delayed schematic must
-- identify the recipe we asked for and describe a usable output range.
local itemRecipe=Enum and Enum.TradeskillRecipeType and Enum.TradeskillRecipeType.Item or 1
function W.validOutput(recipe,schema)
    if type(schema)~="table" or schema.recipeID~=recipe.id then return false end
    if schema.isRecraft or (schema.recipeType and schema.recipeType~=itemRecipe) then return false,"unsupported" end
    return schema.outputItemID==recipe.item
        and positiveInteger(schema.quantityMin) and positiveInteger(schema.quantityMax)
        and schema.quantityMax>=schema.quantityMin
end

-- Accept only fixed, required, single-item slots from a normal craft.
-- Missing data may resolve on a retry. Actual choices need the native UI.
local basic=Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
local material=Enum and Enum.TradeskillSlotDataType and Enum.TradeskillSlotDataType.Reagent or 1
local function fixedReagent(slot)
    if slot.hiddenInCraftingForm or (slot.reagentType and slot.reagentType~=basic)
        or (slot.dataSlotType and slot.dataSlotType~=material) then return end
    local options,variable=slot.reagents,slot.variableQuantities
    if variable and (type(variable)~="table" or next(variable)) then return end
    if type(options)~="table" or not next(options) then return nil,"loading" end
    if next(options)~=1 or next(options,1) then return end
    local reagent=options[1]
    if type(reagent)~="table" then return nil,"loading" end
    if reagent.currencyID and reagent.currencyID~=0 then return end
    if not positiveInteger(reagent.itemID) or not positiveInteger(slot.quantityRequired) then return nil,"loading" end
    return reagent.itemID
end

function W.fixedInputs(recipe,schema)
    local slots=schema.reagentSlotSchematics
    if type(slots)~="table" then return nil,"loading" end
    local counts,required={},0
    for index,slot in pairs(slots) do
        if not positiveInteger(index) then return end
        if type(slot)~="table" or type(slot.required)~="boolean" then return nil,"loading" end
        if slot.required then
            local id,state=fixedReagent(slot)
            if not id or counts[id] then return nil,state end
            counts[id]=slot.quantityRequired
            required=required+1
        end
    end
    if required<#recipe.mats then return nil,"loading" end
    if required>#recipe.mats then return end
    for _,mat in ipairs(recipe.mats) do
        if not counts[mat[1]] then return end
    end
    return counts
end

-- The event loop only waits for a yield when the read state is false.
-- Keep that output usable while retrying incomplete ingredients.
local function readQuantities(api,recipe,previous)
    local id=recipe.id
    local ok,schema=pcall(api.GetRecipeSchematic,id,false)
    local valid,reason=W.validOutput(recipe,ok and schema)
    if not valid then
        if reason=="unsupported" then return false,true end
        return false,previous or false
    end
    local quantity=schema.quantityMin==schema.quantityMax and schema.quantityMin or nil
    local changed=W.db.yields[id]~=quantity
    W.db.yields[id]=quantity
    local counts,state=W.fixedInputs(recipe,schema)
    if counts then
        local updated
        updated,state=setCounts(recipe,counts,api.HasNoReagentCost)
        changed=changed or updated
    end
    return changed,state=="loading" and "inputs" or true
end

function W.source(recipe)
    -- A cached trainer hint can outlive a change to how the recipe is learned.
    local method = (not recipe.preferCatalogSource and W.db.sources[recipe.id]) or recipe.source
    if recipe.scroll and W.db.shops[recipe.scroll] then
        local shop = W.db.shops[recipe.scroll]
        local status=shop.restriction and (" ("..shop.restriction..")") or ""
        return (shop.name or "Merchant")..status.." in "..(shop.zone or "Unknown area").." / "..method
    end
    return method
end

-- The bundled tree covers every profession before the first visit. Use
-- live labels, ordering and membership for this session when available.
local liveCategoryIDs, liveCategories = {}, {}
local other = {id=0,name="Other",order=math.huge}
function W.seasonalCategory(id)
    return type(id)=="number" and id>=2592 and id<=2598
end

function W.recipeCategory(recipe)
    local id=liveCategoryIDs[recipe.id] or W.recipeCategoryIDs[recipe.id] or recipe.categoryID
    return liveCategories[id] or W.categories[id] or W.catalogCategories[id] or other
end

local function readCategories(api,categoryIDs)
    if not api.GetCategoryInfo then return end
    local checked={}
    for spell,id in pairs(categoryIDs) do
        if not checked[id] then
            checked[id]=true
            local ok,info=pcall(api.GetCategoryInfo,id)
            if ok and type(info)=="table" and (not info.categoryID or info.categoryID==id)
                and type(info.name)=="string" and info.name~="" then
                local order=info.uiOrder
                if type(order)~="number" or order~=order or math.abs(order)==math.huge then
                    order=(W.categories[id] or other).order
                end
                liveCategories[id]={id=id,name=info.name,order=order}
            end
        end
        if liveCategories[id] or W.categories[id] then liveCategoryIDs[spell]=id end
    end
end

function W.localProfession()
    local api = C_TradeSkillUI
    if not api or not api.GetAllRecipeIDs or not api.GetRecipeInfo or not api.GetBaseProfessionInfo
        or (api.IsTradeSkillLinked and api.IsTradeSkillLinked())
        or (api.IsTradeSkillGuild and api.IsTradeSkillGuild())
        or (api.IsTradeSkillGuildMember and api.IsTradeSkillGuildMember())
        or (api.IsNPCCrafting and api.IsNPCCrafting()) then return end
    if (api.IsDataSourceChanging and api.IsDataSourceChanging())
        or (api.IsTradeSkillReady and not api.IsTradeSkillReady()) then return nil,"loading" end
    local base = api.GetBaseProfessionInfo()
    if not base then return nil,"loading" end
    return base
end

function W.scanProfession(schematicsRead)
    local base,status=W.localProfession()
    if not base then return status end
    local api=C_TradeSkillUI
    local ids = api.GetAllRecipeIDs()
    if not ids or #ids == 0 then return "loading" end
    local active, records, loading = nil, {}, false
    local categoryIDs,level,gray={},{},{}
    for _, id in ipairs(ids) do
        local recipe = W.byID[id]
        if recipe then
            local info = api.GetRecipeInfo(id)
            if info and info.learned ~= nil and (not info.recipeID or info.recipeID==id) then
                if active and active~=recipe.job then return "loading" end
                active = recipe.job
                if not info.learned and waitingForRecipe(id) then loading=true end
                records[id] = info.learned
                if info.learned then
                    -- Forever can report false for the entire learned list.
                    -- Keep the live gray rank and use our bands in that case.
                    if info.canSkillUp~=false then level[id]=info.relativeDifficulty end
                    local limit=info.maxTrivialLevel
                    if type(limit)=="number" and limit>0 and limit<math.huge then gray[id]=limit end
                end
                local category=info.categoryID
                -- The shared client includes seven seasonal profession
                -- groups outside the Forever ruleset.
                if type(category)=="number" and category>0 and category<math.huge and category==floor(category)
                    and not W.seasonalCategory(category) then
                    categoryIDs[id]=category
                end
            else
                loading = true
            end
        end
    end
    -- Don't classify an entire profession as unlearned on a partial read,
    -- or mix results while switching between profession windows.
    -- A new enchanter can have only direct enchants in the spellbook.
    -- Update the visible rank without marking an empty item scan complete.
    if not active then
        if not loading and W.matchesProfession(base,"Enchanting") then
            W.refreshJobs()
            return
        end
        return "loading"
    end
    if loading then return "loading" end
    if not W.matchesProfession(base,active) then return "loading" end
    W.activeJob = active
    local jobsChanged = W.refreshJobs()
    if not W.activeJob then return "loading" end
    local skill=skills[active]
    if skill then skill.level,skill.gray=level,gray end
    readCategories(api,categoryIDs)
    W.db.studied[active] = true
    local pricesChanged = false
    for id, learned in pairs(records) do
        local r = W.byID[id]
        local known = learned or nil
        if W.db.known[id]~=known then
            W.db.known[id] = known
            if not known then forgetQuantities(r) end
            pricesChanged = true
        end
        if not learned and schematicsRead then schematicsRead[id]=nil end
        if not learned and api.GetRecipeSourceText then
            local ok, source = pcall(api.GetRecipeSourceText, id)
            if ok and type(source) == "string" and source ~= "" then
                W.db.sources[id] = source:gsub("[\r\n]+", " ")
            end
        end
        -- Refresh yields and inputs on open, without reloading every schematic
        -- on routine list updates. Incomplete reads can be retried.
        local previous=schematicsRead and schematicsRead[id]
        if learned and api.GetRecipeSchematic and previous~=true then
            local changed,state=readQuantities(api,r,previous)
            if schematicsRead then schematicsRead[id]=state end
            if changed then pricesChanged=true end
            if state~=true then loading=true end
        end
    end
    -- A profession change already cleared costs. Other live data such as
    -- station availability can still require a redraw with identical prices.
    if pricesChanged and not jobsChanged then W.invalidate() end
    if loading then return "loading" end
end

local function professionHint(recipe)
    W.note("Open " .. recipe.job .. " and select " .. recipe.name .. ".")
end

-- OpenRecipe is asynchronous and returns no success flag. A response
-- for a different recipe must not dismiss the player's current window.
function W.recipeOpened(id)
    local request = W.pendingRecipe
    if not request or id~=request.id then return end
    W.pendingRecipe = nil
    if not W.frame or not W.frame:IsShown() then return end
    if request.keepWorkshop then
        W.frame:Raise()
        W.refresh()
    elseif request.order then
        local step=request.order.selected
        if request.order:IsVisible() and step and step.recipe.id==id then W.frame:Hide() end
    elseif W.frame.selectedTab==1 and W.db.selected==id then W.frame:Hide() end
end

function W.openRecipe(recipe,order,keepWorkshop)
    W.pendingRecipe = nil
    if InCombatLockdown() then W.note("Open your profession after combat.") return end
    if ProfessionsFrame_LoadUI then
        local ok,loaded = pcall(ProfessionsFrame_LoadUI)
        if not ok or loaded==false then professionHint(recipe) return end
    end
    if not C_TradeSkillUI or not C_TradeSkillUI.OpenRecipe then professionHint(recipe) return end
    local request = {id=recipe.id,order=order,keepWorkshop=keepWorkshop}
    W.pendingRecipe = request
    local ok,result = pcall(C_TradeSkillUI.OpenRecipe,recipe.id)
    if request~=W.pendingRecipe then return end
    if not ok or result==false then
        W.pendingRecipe = nil
        professionHint(recipe)
        return
    end
    C_Timer.After(4,function()
        if W.pendingRecipe==request then
            W.pendingRecipe = nil
            professionHint(recipe)
        end
    end)
end

function W.inventoryFilter(filter)
    return filter=="Bags + bank" or filter=="Buy missing"
end

function W.matches(recipe, filter, evaluate, inventory)
    if filter == "All recipes" then return true end
    if filter == "Profitable" or filter=="Known & profitable" then
        if filter=="Known & profitable" and not W.learned(recipe) then return false end
        local profit = (evaluate or W.evaluate)(recipe).profit
        return profit and profit > 0
    end
    if filter == "In bags" then
        if not W.learned(recipe) then return false end
        for _, mat in ipairs(recipe.mats) do
            if W.bagSupply(mat[1]) < mat[2] then return false end
        end
        return true
    end
    if W.inventoryFilter(filter) then
        if not W.learned(recipe) then return false end
        if not inventory then W.expireQuotes() end
        if not W.cachedPrice(recipe.item) then return false end
        local offer=W.inventoryOffer(recipe,inventory or {},filter=="Buy missing")
        return offer~=nil,offer
    end
    return W.status(recipe) == filter
end

function W.matchesSearch(r,search)
    if search=="" then return true end
    if not r.search then
        local terms={r.name,r.job}
        if r.item then
            terms[#terms+1]=W.itemName(r.item)
            terms[#terms+1]=tostring(r.item)
        end
        if r.source then terms[#terms+1]=r.source end
        for _,mat in ipairs(r.mats or {}) do terms[#terms+1]=W.itemName(mat[1]) end
        r.search=table.concat(terms," "):lower()
    end
    return r.search:find(search,1,true) or (W.source(r) or ""):lower():find(search,1,true)
end

-- A recommended sale may be several intermediate steps below the
-- finished item, outside the direct ingredients in the recipe index.
local function saleMatches(offer,search)
    if not offer or not offer.sale then return false end
    for _,entry in ipairs(offer.sale) do
        if W.itemName(entry.item):lower():find(search,1,true) or tostring(entry.item)==search then return true end
    end
    return false
end

function W.list(search, sortKey, ascending)
    -- Use a single consistent price snapshot for filtering and sorting.
    W.expireQuotes()
    local results = {}
    local inventory=W.inventoryFilter(W.db.filter) and {}
    local buying=W.db.filter=="Buy missing"
    local mine = W.db.job==W.myJobs
    local pool = (mine or W.db.job == W.jobs[1]) and W.recipes or W.byJob[W.db.job]
    for _, r in ipairs(pool) do
        if (not mine or W.visibleJob(r.job)) and (buying or W.matchesSearch(r,search)) then
            local match,offer=W.matches(r,W.db.filter,W.cachedEvaluation,inventory)
            if match and (not buying or W.matchesSearch(r,search) or saleMatches(offer,search)) then
                local value=W.cachedEvaluation(r)
                local sort=sortKey=="name" and r.name or offer and offer[sortKey] or value[sortKey]
                if offer and offer.sale then
                    if sortKey=="cash" then sort=offer.resale
                    elseif sortKey=="spend" then sort=0
                    elseif sortKey=="name" then sort=W.itemName(offer.sale[1].item) end
                end
                results[#results+1]={recipe=r,value=value,offer=offer,sort=sort}
            end
        end
    end
    table.sort(results, function(a,b)
        if a.sort ~= b.sort then
            if a.sort == nil then return false end
            if b.sort == nil then return true end
            if ascending then return a.sort < b.sort end
            return a.sort > b.sort
        end
        if a.recipe.name == b.recipe.name then return a.recipe.id < b.recipe.id end
        return a.recipe.name < b.recipe.name
    end)
    return results
end

-- Forever's item-output recipes have one category level below each
-- profession. Group filtered results without re-sorting recipes or
-- modifying the flat rows used for selection and price comparisons.
local function categoryOrder(a,b)
    if a.order~=b.order then return a.order<b.order end
    if a.name~=b.name then return a.name<b.name end
    return a.key<b.key
end

function W.categoryRows(results,collapsed,revealID,singleJob)
    collapsed=collapsed or {}
    local byJob,rows={},{}
    local multi=not singleJob and (W.db.job==W.myJobs or W.db.job==W.jobs[1])
    for _,entry in ipairs(results) do
        local recipe=entry.recipe
        local job=recipe.job
        local branch=byJob[job]
        if not branch then
            branch={groups={},byID={},count=0}
            byJob[job]=branch
        end
        branch.count=branch.count+1
        local info=W.recipeCategory(recipe)
        local group=branch.byID[info.id]
        if not group then
            group={key=job..":"..info.id,name=info.name,order=info.order}
            branch.byID[info.id]=group
            branch.groups[#branch.groups+1]=group
        end
        group[#group+1]=entry
        if revealID==true or revealID==recipe.id then
            if multi then collapsed[job]=nil end
            collapsed[group.key]=nil
        end
    end
    local function header(job,key,name,count,depth)
        local closed=collapsed[key]==true
        rows[#rows+1]={category=true,key=key,name=name,count=count,depth=depth,collapsed=closed,job=job}
        return not closed
    end
    local depth=multi and 1 or 0
    for _,job in ipairs(W.jobs) do
        local branch=byJob[job]
        if branch and (not multi or header(job,job,job,branch.count,0)) then
            table.sort(branch.groups,categoryOrder)
            for _,group in ipairs(branch.groups) do
                if header(job,group.key,group.name,#group,depth) then
                    for _,entry in ipairs(group) do
                        rows[#rows+1]={recipe=entry.recipe,value=entry.value,sort=entry.sort,depth=depth+1}
                    end
                end
            end
        end
    end
    return rows
end

function W.changePlan(id, delta)
    -- Planning only needs the catalog. Batch creation checks the live skill.
    if delta > 0 and not W.byID[id] then return end
    local plan = W.db.plan
    local times = math.min((plan[id] or 0) + delta, MAX_CRAFTS)
    W.batchGoalChanged(id,times)
    plan[id] = times > 0 and times or nil
    if not next(plan) then
        W.db.reserved={}
        local tracker=W.db.tracker
        for key in pairs(tracker.hidden) do
            if not tracker.gathering[key] then tracker.hidden[key]=nil end
        end
    end
    W.refresh()
end

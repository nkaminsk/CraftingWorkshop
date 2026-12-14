local _,W=...
local floor,min=math.floor,math.min
local pending

local function blocked(hint,needsProfession)
    return {kind="blocked",count=0,hint=hint,needsProfession=needsProfession}
end

local function needsJob(r)
    return blocked("Click Profession below to open "..r.job..".",true)
end

-- Supply other steps first when the same output is also a final goal.
-- Match by item so different recipes for the same part share the guard.
function W.batchRequirements(parts,shopping)
    local hints={}
    for index,part in ipairs(parts) do
        local id=part.recipe.item
        if not hints[id] then
            hints[id]=("Make %s in step %d first."):format(W.itemName(id),index)
        end
    end
    for _,need in ipairs(shopping) do
        if not hints[need.item] then
            hints[need.item]=("Get %d more %s for the other steps first."):format(need.count,W.itemName(need.item))
        end
    end
    return hints
end

-- Only ordinary item recipes in the player's own profession can be batched.
-- A live schematic takes precedence over the catalog when they disagree.
local function check(step,requirements)
    local r=step.recipe
    local api=C_TradeSkillUI
    if not W.learned(r) then
        if W.status(r)=="Unchecked" then return blocked("Open "..r.job.." to check this recipe.") end
        return blocked("Learn this recipe to create it.")
    end
    if InCombatLockdown() then return blocked("Crafting is unavailable during combat.") end
    if not api or not api.CraftRecipe then return blocked("Use Profession to craft in WoW.") end
    if step.final then
        -- The periodic UI check reuses its drawn plan. A click always
        -- checks current stock before allowing a craft.
        if not requirements then
            local _,shopping,_,_,_,parts=W.plan()
            requirements=W.batchRequirements(parts,shopping)
        end
        if requirements[r.item] then return blocked(requirements[r.item]) end
    end
    if not W.atProfession then return needsJob(r) end
    if api.IsTradeSkillLinked() or api.IsTradeSkillGuild() or api.IsNPCCrafting()
        or (api.IsTradeSkillGuildMember and api.IsTradeSkillGuildMember()) then
        return blocked("Open your own profession to craft.")
    end
    if api.IsDataSourceChanging() or (api.IsTradeSkillReady and not api.IsTradeSkillReady()) then
        return blocked("Waiting for profession data.")
    end
    local base=api.GetBaseProfessionInfo()
    if not base or not W.activeJob then return blocked("Waiting for your profession scan.") end
    if W.activeJob~=r.job or not W.matchesProfession(base,r.job) then return needsJob(r) end
    if (UnitCastingInfo and UnitCastingInfo("player")) or (UnitChannelInfo and UnitChannelInfo("player"))
        or (api.GetRemainingRecasts and api.GetRemainingRecasts()>0) then
        return blocked("Finish your current cast first.")
    end
    local info=api.GetRecipeInfo(r.id)
    if not info or info.recipeID~=r.id or not info.learned or info.disabled
        or info.isRecraft or info.isDummyRecipe or info.isGatheringRecipe then
        return blocked("Check this recipe in your profession.")
    end
    local schema=api.GetRecipeSchematic(r.id,false)
    local valid,reason=W.validOutput(r,schema)
    if not valid then
        if reason=="unsupported" then return blocked("Use Profession for this recipe type.") end
        return blocked("Check the recipe and output in Professions.")
    end
    if schema.quantityMin~=schema.quantityMax then
        return blocked("Use Profession for recipes with variable output.")
    end
    if schema.quantityMin~=W.yield(r) then
        return blocked("Output changed. Reopen your profession to refresh the plan.")
    end
    local counts,state=W.fixedInputs(r,schema)
    if not counts then
        if state=="loading" then return blocked("Waiting for recipe ingredients.") end
        return blocked("Review this recipe's ingredients in Professions.")
    end
    for _,mat in ipairs(r.mats) do
        if counts[mat[1]]~=mat[2] then return blocked("Ingredients differ. Review them in Professions.") end
    end
    local count=step.times
    if not info.canCreateMultiple or (api.HasNoReagentCost and api.HasNoReagentCost(r.id)) then count=1 end
    local cooldown,_,charges,maxCharges=api.GetRecipeCooldown(r.id)
    if (cooldown and cooldown>0) or (maxCharges and maxCharges>0) then
        if not charges or charges<1 then return blocked("This recipe is on cooldown.") end
        count=min(count,charges)
    end
    for _,requirement in ipairs(api.GetRecipeRequirements(r.id)) do
        if not requirement.met then
            local need=requirement.name or r.station or r.tools
            return blocked(need and ("Requires "..need..".") or "Check tools and station in Professions.")
        end
    end
    local missing
    for _,mat in ipairs(r.mats) do
        local id=mat[1]
        local have,carried,reserved=W.bagSupply(id)
        if carried>=mat[2] and have<mat[2] then
            return blocked(("Need more %s. %d set aside for finished crafts."):format(W.itemName(id),reserved))
        end
        if have<mat[2] then missing=id break end
        count=min(count,floor(have/mat[2]))
    end
    if missing then
        for _,input in ipairs(step.inputs or {}) do
            if input.item==missing and input.producer then
                if input.stepNumbers then
                    return blocked(("Check %s in steps %s."):format(W.itemName(missing),input.stepNumbers))
                end
                return blocked(("Make %s in step %d first."):format(W.itemName(missing),input.producer.index))
            end
        end
        return blocked("Need "..W.itemName(missing).." in your bags.")
    end
    count=min(count,floor(api.GetCraftableCount(r.id)))
    if not info.craftable or count<1 then return blocked("Check materials, tools and station in Professions.") end
    local before=W.readBagCount(r.item)
    if not before then return blocked("Check your bags before crafting.") end
    local hint=count==step.times and "Selected step only" or "Partial batch"
    return {kind="craft",count=count,id=r.id,final=step.final,times=step.times,
        before=before,minimum=schema.quantityMin,materials=r.mats,
        hint=hint.."  ·  "..(count*W.yield(r)).." × "..W.itemName(r.item)}
end

-- A cast can be confirmed before or after its output appears in bags.
-- An unrelated bag update is not evidence that this item was delivered.
function W.awaitingOutput(item)
    if not pending or pending.recipe.item~=item or pending.done==0 then return false end
    if pending.delivered==pending.done then return false end
    local ok,have=pcall(W.readBagCount,item)
    if not ok or not have or have<pending.before+pending.done*pending.minimum then return true end
    -- A sale after delivery must not put the batch back into a waiting state.
    pending.delivered=pending.done
    return false
end

-- Sold or used outputs must not reserve future pickups. Include bank
-- transfers and wait for deliveries that may arrive after the cast event.
function W.reconcileReserved(id)
    local count=W.db.reserved[id]
    if not count or W.awaitingOutput(id) then return end
    local stock=W.planStock(id)
    if stock.bank then
        local total=stock.bank+stock.bags
        if total<count then W.db.reserved[id]=total>0 and total or nil end
    end
end

function W.batchAction(step,requirements)
    if pending then
        if pending.ending then
            return {kind="busy",label="Checking bags…",hint="Checking your supply of "..W.itemName(pending.recipe.item).."."}
        end
        return {kind="busy",label="Crafting…",hint=pending.recipe.name.."  ·  "..pending.done.." / "..pending.total.." crafts"}
    end
    if not step then return {kind="blocked",count=0,label="",hint=""} end
    local ok,action=pcall(check,step,requirements)
    if not ok then action=blocked("Check the recipe in Professions.") end
    action.label=action.kind=="craft" and action.count==step.times and ("Create all ("..action.count..")")
        or ("Create "..action.count.." of "..step.times)
    return action
end

-- The +/- buttons change the remaining goal without changing the running
-- batch. Removing a row permanently detaches its old craft confirmations.
function W.batchGoalChanged(id,times)
    if not pending or not pending.goal or pending.recipe.id~=id then return end
    if times<=0 or pending.goal[id]~=pending.expected then pending.goal=nil
    else pending.expected=times end
end

local function current(step)
    if step.final then return W.db.plan[step.recipe.id]==step.times end
    local parts=select(6,W.plan())
    for index,part in ipairs(parts) do
        if (not step.index or step.index==index) and part.recipe==step.recipe then
            return part.times==step.times
        end
    end
    return false
end

local function finish(batch)
    if pending~=batch then return end
    pending=nil
    -- The last bag event may have arrived while delivery was unverified.
    if batch.done>0 then W.reconcileReserved(batch.recipe.item) end
    W.refresh()
end

local function settle(batch)
    if pending~=batch then return end
    if W.awaitingOutput(batch.recipe.item) then
        if GetTime()-batch.last<3 then
            C_Timer.After(0.25,function() settle(batch) end)
            return
        end
        W.note("Could not verify "..W.itemName(batch.recipe.item)..". Check your bags and plan before crafting again.")
    end
    finish(batch)
end

local function endBatch(batch)
    if batch.done==0 then finish(batch) return end
    batch.ending=true
    C_Timer.After(0.5,function() settle(batch) end)
end

local function watch(batch)
    if pending~=batch or batch.ending then return end
    local remaining=15-(GetTime()-batch.last)
    if remaining<=0 and UnitCastingInfo then
        local _,_,_,_,_,craft,_,_,id=UnitCastingInfo("player")
        if craft and not (issecretvalue and issecretvalue(id)) and id==batch.recipe.id then
            remaining=3
        end
    end
    if remaining>0 then
        C_Timer.After(remaining,function() watch(batch) end)
        return
    end
    finish(batch)
    W.note("No craft confirmation. Check your bags and remaining plan.")
end

-- The only submission site. The visible action and the fresh plan must
-- agree. Opening a profession never authorizes a later craft.
function W.startBatch(step,shown)
    if pending or not step or not shown then return end
    local action=W.batchAction(step)
    if action.kind~="craft" or shown.kind~="craft" or action.id~=shown.id
        or action.times~=shown.times or action.final~=shown.final or action.count~=shown.count
        or action.minimum~=shown.minimum or action.materials~=shown.materials
        or not current(step) then W.refresh() return end
    local batch={recipe=step.recipe,total=action.count,done=0,seen={},last=GetTime(),
        before=action.before,minimum=action.minimum,
        goal=step.final and W.db.plan or nil,expected=step.times}
    pending=batch
    local ok,result=pcall(C_TradeSkillUI.CraftRecipe,step.recipe.id,action.count)
    if not ok or result==false then
        finish(batch)
        W.note("WoW could not start this batch. Check the recipe in Professions.")
    elseif pending==batch then
        watch(batch)
        W.refresh()
    end
end

local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
for _,event in ipairs({"UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_FAILED_QUIET"}) do
    if events.RegisterUnitEvent then events:RegisterUnitEvent(event,"player") else events:RegisterEvent(event) end
end
events:SetScript("OnEvent",function(_,event,unit,guid,id)
    local batch=pending
    if not batch then return end
    if event=="PLAYER_LEAVING_WORLD" then pending=nil return end
    if batch.ending or unit~="player" then return end
    if issecretvalue and (issecretvalue(id) or issecretvalue(guid)) then return end
    if id~=batch.recipe.id or not guid or batch.seen[guid] then return end
    if event~="UNIT_SPELLCAST_SUCCEEDED" then endBatch(batch) return end
    batch.seen[guid]=true
    batch.last=GetTime()
    batch.done=batch.done+1
    -- One confirmed cast pays for one queued craft, even for multi-output
    -- recipes. The planner observes intermediate items only through bags.
    if batch.goal==W.db.plan and batch.goal[id]==batch.expected then
        local item=batch.recipe.item
        W.db.reserved[item]=(W.db.reserved[item] or 0)+batch.minimum
        W.changePlan(id,-1)
    end
    if batch.done==batch.total then endBatch(batch) end
end)

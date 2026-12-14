local _,W=...
local UI=W.ui

-- Intermediate quantities are the actual committed batches. Final crafts
-- are the player's explicit goals and remain separate from intermediates.
function W.orderedSteps(queue,parts)
    local rows,producers,stepNumbers={},{},{}
    local function append(recipe,times,extra,final)
        local step={index=#rows+1,recipe=recipe,times=times,output=times*W.yield(recipe),
                    extra=extra,final=final,inputs={}}
        for _,mat in ipairs(recipe.mats) do
            local id=mat[1]
            step.inputs[#step.inputs+1]={item=id,quantity=mat[2]*times,
                producer=producers[id],stepNumbers=stepNumbers[id]}
        end
        rows[#rows+1]=step
        if not final then
            local id=recipe.item
            if producers[id] then
                -- Keep navigation on the first producer and list every
                -- preceding step that makes the same material.
                stepNumbers[id]=(stepNumbers[id] or producers[id].index)..", "..step.index
            else
                producers[id]=step
            end
        end
    end
    for _,part in ipairs(parts) do append(part.recipe,part.times,part.extra,false) end
    -- Finish the last intermediate's profession before switching tools.
    -- Keep the queue and its pricing order intact on the left.
    local preferred=parts[#parts] and parts[#parts].recipe.job or W.activeJob
    local groups,jobs={},{}
    for _,recipe in ipairs(queue) do
        local job=recipe.job
        if not groups[job] then
            groups[job]={}
            table.insert(jobs,job==preferred and 1 or #jobs+1,job)
        end
        table.insert(groups[job],recipe)
    end
    for _,job in ipairs(jobs) do
        for _,recipe in ipairs(groups[job]) do append(recipe,W.db.plan[recipe.id],0,true) end
    end
    return rows
end

local function sourceOf(input)
    if input.stepNumbers then return "Steps "..input.stepNumbers end
    local step=input.producer
    if step then return ("Step %d  ·  %s"):format(step.index,step.recipe.name) end
    local stock=W.planStock(input.item)
    if stock.availableBags>=input.quantity then return "|cff8ae68cIn bags|r" end
    if stock.available>=input.quantity then return "Withdraw "..(input.quantity-stock.availableBags).." from bank" end
    local spot=W.spots[input.item] and W.spots[input.item][1]
    if spot then return spot.method.."  ·  "..W.zoneName(spot.map) end
    local seller=W.db.shops[input.item]
    if seller then
        return (seller.name or "Merchant").."  ·  "..(seller.restriction or seller.zone or "Unknown area")
    end
    if W.vendorPrice(input.item) then return "Trade supplies" end
    local drop=W.drops[input.item] and W.drops[input.item][1]
    if drop then return "Drop  ·  "..drop[1] end
    return "Shopping list"
end

-- Shopping list and Craft order share the same breakdown. The caller
-- decides where an input leads, so browsing materials can stay in place.
function W.createStepDetails(parent,jump,selectInput)
    local focus=UI.box(parent,10,419,1050,159)
    local function selectedStep()
        local step=focus.selected
        if step then return step.recipe,step.final,step.index,step.times end
    end
    local heading=UI.label(focus,14,8,261,22,"GameFontNormal")
    local title=UI.label(focus,14,32,266,36,"GameFontHighlight")
    title:SetWordWrap(true)
    local result=UI.label(focus,14,70,266,19,"GameFontNormalSmall")
    local materials=UI.label(focus,119,70,161,19,"GameFontHighlightSmall","","RIGHT")
    local station=UI.label(focus,14,90,266,20,"GameFontHighlightSmall")
    local open=UI.button(focus,14,119,119,"View recipe",function() jump(focus.selected.recipe) end,selectedStep)
    local profession=UI.button(focus,141,119,119,"Profession",function()
        W.openRecipe(focus.selected.recipe,focus,focus.keepWorkshop)
    end,function()
        return focus.keepWorkshop and "switch" or "manual",selectedStep()
    end)
    UI.label(focus,294,8,196,20,"GameFontNormalSmall","Inputs for this step")
    UI.label(focus,505,8,62,20,"GameFontNormalSmall","Required","RIGHT")
    UI.label(focus,571,8,62,20,"GameFontNormalSmall","In bags","RIGHT")
    UI.label(focus,650,8,342,20,"GameFontNormalSmall","Where to get it")
    focus.inputs=UI.list(focus,286,31,756,4,28,function(row)
        row.icon=UI.icon(row,6,3,22)
        row.name=UI.label(row,34,0,182,28,"GameFontHighlightSmall")
        row.need=UI.label(row,219,0,62,28,"GameFontHighlightSmall","","RIGHT")
        row.bags=UI.label(row,285,0,62,28,"GameFontHighlightSmall","","RIGHT")
        row.source=UI.label(row,364,0,361,28,"GameFontNormalSmall")
        UI.iconTip(row,function(self) UI.itemTip(self.entry.item) end)
        row:SetScript("OnClick",function(self)
            selectInput(self.entry)
        end)
    end,function(row,input)
        UI.itemIcon(row.icon,input.item)
        row.name:SetText(W.itemName(input.item))
        row.need:SetText(input.quantity)
        row.bags:SetText(W.bags(input.item))
        row.source:SetText(sourceOf(input))
    end)

    function focus:draw(step,estimates)
        if not step or not self.selected or self.selected.recipe~=step.recipe or self.selected.final~=step.final then
            self.inputs.offset=0
        end
        self.selected=step
        local r=step and step.recipe
        UI.portrait(self,r and r.job)
        heading:SetText(step and ("Step "..step.index.."  ·  "..(step.final and "Queued recipe" or "Intermediate")) or "Craft order")
        title:SetText(r and r.name or "Add a recipe to see its steps.")
        local estimate=step and step.final and estimates and estimates[r.id]
        materials:SetShown(not not estimate)
        if estimate then UI.priceText(materials,"Materials  "..W.money(estimate.materialCost)) end
        result:SetSize(estimate and 101 or 266,19)
        result:SetText(step and ("Makes "..step.output..(step.extra>0 and "  ·  "..step.extra.." extra" or "")) or "")
        station:SetText(r and (W.learned(r) and (r.station or r.tools or r.job) or W.status(r)) or "")
        open:SetShown(r~=nil)
        profession:SetShown(r~=nil)
        profession:SetEnabled(r~=nil and W.learned(r)==true and not InCombatLockdown())
        self.inputs:set(step and step.inputs or {},"Select a step to inspect its inputs.")
    end
    return focus
end

function W.createCraftOrder(parent,jump)
    local view=CreateFrame("Frame",nil,parent)
    view:SetAllPoints()
    local box=UI.box(view,519,70,541,343)
    local summary=UI.label(box,14,7,194,24,"GameFontNormal","Craft order")
    UI.label(box,210,7,55,24,"GameFontNormalSmall","Parts","RIGHT")
    local function choose(make)
        W.db.makeIntermediates=make
        view.selected=nil
        view.list.offset=0
        W.refresh()
    end
    local compare=UI.button(box,276,7,117,"Compare costs",function() choose(false) end)
    local make=UI.button(box,400,7,126,"Make my own",function() choose(true) end)
    UI.label(box,13,33,40,20,"GameFontNormalSmall","Step")
    UI.label(box,51,33,214,20,"GameFontNormalSmall","Recipe")
    UI.label(box,271,33,114,20,"GameFontNormalSmall","Profession")
    UI.label(box,387,33,52,20,"GameFontNormalSmall","Crafts","RIGHT")
    UI.label(box,443,33,59,20,"GameFontNormalSmall","Output","RIGHT")
    local hint=UI.label(box,14,300,343,37,"GameFontHighlightSmall")
    hint:SetWordWrap(true)
    local function selectedStep()
        local step=view.selected
        if step then return step.recipe,step.final,step.index,step.times end
    end
    local create=UI.button(box,363,306,163,"",function()
        W.startBatch(view.selected,view.action)
    end,function()
        -- A profession update can replace the inputs without changing
        -- the number of crafts. Compare against the original press.
        return view.action.kind,view.action.count or 0,view.action.minimum or 0,
            view.action.materials or false,selectedStep()
    end)

    local function selectStep(step)
        view.selected=step
        view.inputs.offset=0
        view:details()
        view.list:draw()
    end
    local focus=W.createStepDetails(view,jump,function(input)
        local prior=input.producer
        if prior then
            view.list.offset=math.max(0,prior.index-#view.list.rows)
            selectStep(prior)
        else W.openTrackerItems(input.item) end
    end)
    view.inputs=focus.inputs

    view.list=UI.list(box,9,55,524,11,22,function(row)
        row.divider=UI.place(row:CreateTexture(nil,"ARTWORK"),0,0,497,1)
        row.divider:SetColorTexture(0.66,0.56,0.34,0.65)
        row.number=UI.label(row,3,0,28,22,"GameFontNormalSmall","","CENTER")
        row.icon=UI.icon(row,38,2,18)
        row.name=UI.label(row,62,0,196,22,"GameFontHighlightSmall")
        row.job=UI.label(row,262,0,113,22,"GameFontNormalSmall")
        row.times=UI.label(row,378,0,52,22,"GameFontHighlight","","RIGHT")
        row.output=UI.label(row,434,0,59,22,"GameFontHighlight","","RIGHT")
        UI.iconTip(row,function(self) UI.itemTip(self.entry.recipe.item) end)
        row:SetScript("OnClick",function(self) selectStep(self.entry) end)
    end,function(row,step)
        row.divider:SetShown(step.final and step.index==view.partCount+1 and view.partCount>0)
        row.number:SetText(step.index)
        UI.itemIcon(row.icon,step.recipe.item)
        row.name:SetText(step.recipe.name)
        row.job:SetText(step.recipe.job)
        row.times:SetText(step.times)
        row.output:SetText(step.output)
        row.selection:SetShown(step==view.selected)
    end)

    local function updateAction()
        local action=W.batchAction(view.selected,view.requirements)
        view.action=action
        -- Keep the selected step in view when opening its profession for a batch.
        focus.keepWorkshop=action.needsProfession
        create:SetShown(view.selected~=nil or action.kind=="busy")
        create:SetEnabled(action.kind=="craft")
        create:SetText(action.label)
        hint:SetText(action.hint)
    end
    -- Moving into reach of a station need not change any bag contents.
    local elapsed=0
    view:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<0.5 then return end
        elapsed=0
        if view.selected and W.atProfession then updateAction() end
    end)

    function view:details()
        focus:draw(self.selected,self.estimates)
        updateAction()
    end

    function view:draw(queue,parts,shopping,estimates)
        self.estimates=estimates
        local all=W.orderedSteps(queue,parts)
        self.requirements=W.batchRequirements(parts,shopping or {})
        self.partCount=#parts
        local count=#all
        summary:SetText(count>0 and ("Craft order  ·  "..count..(count==1 and " step" or " steps")) or "Craft order")
        local old=self.selected
        self.selected=all[1]
        if old then
            for _,step in ipairs(all) do
                if old.recipe==step.recipe and old.final==step.final then self.selected=step break end
            end
        end
        if not old or not self.selected or old.recipe~=self.selected.recipe then
            self.inputs.offset,self.list.offset=0,0
        end
        self.list:set(all,"Add a recipe from Opportunities.")
        local own=W.db.makeIntermediates==true
        compare:SetEnabled(own)
        make:SetEnabled(not own)
        self:details()
    end
    return view
end

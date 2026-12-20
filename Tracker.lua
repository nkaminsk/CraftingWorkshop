local _, W = ...
local UI = W.ui
local WIDTH, ROW, LIMIT = 326, 20, 10
local TITLE, HEADINGS = 30, 19
local overlay

function W.inventoryLabel()
    return W.db.tracker.bagsOnly and "Bags only" or "Bags + bank"
end

-- A reagent can be watched even when no source has been recorded yet.
-- Keep skill-only materials and previously observed vendor stock eligible.
local function trackable(id)
    return W.byReagent[id] or W.spots[id] or W.supplyIndex[id]
        or (W.names[id] and W.db.vendorOffers[id])
end

-- A material supplied from stock or purchases and a batch making more
-- of it are separate tasks. Never quote the batch as a second purchase.
function W.materialRows(targets,steps,includeGathering)
    local rows={}
    for _,target in ipairs(targets) do rows[#rows+1]=target end
    for _,step in ipairs(steps) do
        rows[#rows+1]={item=step.recipe.item,craft=step.recipe,count=step.times,
            output=step.output,missing=step.output-step.extra,trackKey="make:"..step.recipe.id}
    end
    -- A queued goal takes precedence over a manual watch for the same item.
    -- Append the rest so the shared rows keep their order between views.
    local gathering=W.db.tracker.gathering
    if includeGathering and next(gathering) then
        local planned,extra={},{}
        for _,entry in ipairs(targets) do planned[entry.item]=true end
        for id,watched in pairs(gathering) do
            if watched==true and not planned[id] and trackable(id) then
                local entry=W.planStock(id)
                entry.manual=true
                extra[#extra+1]=entry
            end
        end
        table.sort(extra,function(a,b) return W.itemName(a.item)<W.itemName(b.item) end)
        for _,entry in ipairs(extra) do rows[#rows+1]=entry end
    end
    return rows
end

function W.trackingKey(entry)
    return entry.trackKey or entry.item
end

function W.goalColor(entry)
    if entry.missing==0 and entry.withdraw==0 then return "|cff8ae68c" end
    if entry.missing==0 then return "|cff80caff" end
    return "|cfffae7bf"
end

function W.trackerTip(entry)
    UI.itemTip(entry.item)
    if entry.goal then UI.pair("Plan goal",tostring(entry.goal)) end
    UI.pair("In bags",tostring(entry.bags))
    UI.pair("Personal bank",entry.bank and tostring(entry.bank) or "Unknown")
    if entry.manual then
        UI.line("Tracked from Gathering. No quantity required.")
        return
    end
    if entry.reserved>0 then UI.pair("Set aside for finished crafts",tostring(entry.reserved)) end
    if W.db.tracker.bagsOnly then
        UI.line("Only items carried in your bags count toward the goal.")
    elseif not entry.bank then
        UI.line("Bank count unavailable. Counting only bags.")
    elseif entry.withdraw>0 then
        UI.pair("Withdraw from bank",tostring(entry.withdraw))
    end
    UI.pair("Still needed",tostring(entry.missing))
    if entry.extra>0 then UI.pair("Extra",tostring(entry.extra)) end
    if entry.missing==0 then
        UI.line(entry.withdraw>0 and "Goal met with bank stock. Collect it before crafting." or "Goal met in bags.")
    end
end

-- Match the next waypoint without moving the player's pin.
local function location(source,zone)
    if source.kind~="Mob" then zone=W.zoneLabel(zone,source.map) end
    local x,y=W.nextWaypoint(source)
    return x and ("%s  ·  %.1f, %.1f"):format(zone,x*100,y*100) or zone
end

-- Quantities are always visible in the tracker. Keep its hover small
-- and prefer zones that also cover other unfilled goals in the plan.
local function sourceTip(row)
    local item=row.entry.item
    GameTooltip:SetText(W.itemName(item))
    local craft=row.entry.craft
    if craft then
        UI.line(craft.job.."  ·  "..craft.name)
        if craft.station or craft.tools then UI.line(craft.station or craft.tools) end
        UI.line("|cffb6ac98Click for inputs.|r")
        return
    end
    local sources=W.findSources(nil,item,overlay.shopping)
    local hint=W.harvestHints[item]
    local shown,zones=0,{}
    for _,source in ipairs(sources) do
        if source.kind=="Zone" and not zones[source.map] then
            if shown==0 then UI.line(source.bonus and "Chance drop" or source.creature and "Skinning" or source.detail) end
            local from=source.bonus or source.creature
            UI.line(location(source,source.title)..(from and ("  ·  "..from) or ""))
            zones[source.map]=true
            shown=shown+1
            if shown==(hint and 2 or 3) then break end
        end
    end
    if shown==0 then
        -- A pair of alternate crafts can precede the only reported drop.
        -- Give a known location one of the two slots on this hover.
        local locationSource
        for _,source in ipairs(sources) do
            if source.points and #source.points>=2 then locationSource=source break end
            if source.map and not locationSource then locationSource=source end
        end
        local first,second=sources[1],sources[2]
        if locationSource and locationSource~=first then first,second=locationSource,first end
        -- Several creatures can share the same farming spot. Prefer an
        -- alternative zone when both hover slots are for creature drops.
        if first and first.kind=="Mob" and second and second.kind=="Mob" and first.map==second.map then
            for _,source in ipairs(sources) do
                if source.kind=="Mob" and source.map and source.map~=first.map then second=source break end
            end
        end
        for _,source in ipairs({first,second}) do
            if source.kind=="Mob" then
                UI.line(location(source,source.detail))
                UI.line(source.title)
            elseif source.kind=="Recipe" then UI.line(source.detail.."  ·  "..source.title)
            elseif source.kind=="Vendor" then
                UI.line(location(source,source.title))
                UI.line(source.detail..(source.reported and "  ·  Reported" or source.reportedPin and "  ·  Approximate" or ""))
            elseif source.kind=="Market" then UI.line(source.title)
            elseif source.kind=="Hint" then UI.line(source.title.."  ·  "..source.detail)
            else UI.line(source.detail) end
        end
    end
    if hint then UI.line(hint) end
    UI.line("|cffb6ac98Click for all sources.|r")
end

function W.setTracked(id,show)
    if show then W.db.tracker.hidden[id]=nil
    else W.db.tracker.hidden[id]=true end
    GameTooltip:Hide()
    W.refresh()
end

function W.toggleTracker()
    local settings=W.db.tracker
    settings.enabled=not settings.enabled
    W.refresh()
end

-- The profession button should still offer to restore a recipe if the
-- player dismissed every one of its rows but left tracking enabled.
function W.recipeTracked(recipe)
    if not W.db.tracker.enabled or not overlay or not overlay:IsShown() then return false end
    if not next(W.db.tracker.hidden) then return true end
    for _,mat in ipairs(recipe.mats) do
        for _,entry in ipairs(overlay.items) do
            if entry.item==mat[1] then return true end
        end
    end
    return false
end

-- Use the next normal plan refresh so only committed intermediate steps
-- are revealed. The plan already orders their ingredients before them.
local reveal
function W.trackRecipe(recipe)
    local settings=W.db.tracker
    settings.enabled=true
    if next(settings.hidden) then reveal=recipe end
    if W.db.plan[recipe.id] then W.refresh() else W.changePlan(recipe.id,1) end
end

local function restoreInputs(recipe,steps,hidden)
    local needed={}
    local function include(r)
        for _,mat in ipairs(r.mats) do
            needed[mat[1]]=true
            hidden[mat[1]]=nil
        end
    end
    include(recipe)
    for i=#steps,1,-1 do
        local part=steps[i].recipe
        if needed[part.item] then
            hidden["make:"..part.id]=nil
            include(part)
        end
    end
end

function W.toggleGatheringItem(id)
    if not id or not trackable(id) then return end
    local settings=W.db.tracker
    if settings.gathering[id] and settings.enabled and not settings.hidden[id] then
        settings.gathering[id]=nil
    else
        settings.gathering[id]=true
        settings.hidden[id]=nil
        settings.enabled=true
    end
    W.refresh()
end

local function position()
    local settings=W.db.tracker
    local x=type(settings.x)=="number" and settings.x or 30
    local y=type(settings.y)=="number" and settings.y or -math.floor(UIParent:GetHeight()*0.28)
    overlay:ClearAllPoints()
    overlay:SetPoint("TOPLEFT",UIParent,"TOPLEFT",x,y)
end

-- Make room for the tracker only while both windows are visible. Use UI
-- coordinates for the fit, then convert offsets to each frame's scale.
-- An automatic move must not change the player's floating tracker position.
local original,paired
function W.layoutWindows(reset,moved)
    local frame=W.frame
    local together=frame and frame:IsShown() and overlay and overlay:IsShown() or false
    if not reset and paired==together then return end
    paired=together
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    if overlay then overlay:SetScale(1) position() end
    if not frame then return end
    if moved then original=nil end
    if original then
        frame:ClearAllPoints()
        frame:SetPoint(unpack(original,1,5))
        original=nil
    end
    local w,h=frame:GetWidth(),frame:GetHeight()
    local scale=math.max(.3,math.min(1,(width-18)/w,(height-45)/h))
    frame:SetScale(scale)
    if not together then return end
    local settings=W.db.tracker
    local x=type(settings.x)=="number" and settings.x or 30
    local left=(frame:GetLeft() or (width/scale-w)/2)*scale
    local gap=14
    if x>=0 and x+WIDTH<=width and (x+WIDTH+gap<=left or x>=left+w*scale+gap) then return end
    original={frame:GetPoint(1)}
    scale=math.max(.3,math.min(scale,(width-18)/(w+WIDTH+gap)))
    local margin=(width/scale-w-WIDTH-gap)/2
    local onLeft=x+WIDTH/2<=width/2
    local trackerX=onLeft and margin or margin+w+gap
    local workshopX=onLeft and margin+WIDTH+gap or margin
    overlay:SetScale(scale)
    overlay:ClearAllPoints()
    local trackerY=type(settings.y)=="number" and settings.y/scale or -(height/scale-h)/2+15
    overlay:SetPoint("TOPLEFT",UIParent,"TOPLEFT",trackerX,trackerY)
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT",UIParent,"TOPLEFT",workshopX,-(height/scale-h)/2+15)
end

function W.resetTracker()
    local settings=W.db.tracker
    settings.x,settings.y,settings.folded=nil,nil,nil
    original=nil
    W.layoutWindows(true)
end

local function draw()
    local list=overlay.items
    local folded=W.db.tracker.folded
    local pages=#list>LIMIT
    local count=folded and 0 or math.min(#list,LIMIT)
    local start=math.min(overlay.offset,math.max(0,#list-LIMIT))
    overlay.offset=math.max(0,start)
    local body=TITLE+(folded and 0 or HEADINGS)+count*ROW+(pages and not folded and 26 or 0)
    local step=not folded and overlay.firstStep
    overlay:SetSize(WIDTH,body+6+(step and 24 or 0))
    overlay.nextCraft:SetShown(not not step)
    if step then
        overlay.nextCraft:ClearAllPoints()
        overlay.nextCraft:SetPoint("TOPLEFT",overlay,"TOPLEFT",5,-body)
        overlay.nextLabel:SetText("First  ·  "..step.recipe.job.."  ·  "..step.recipe.name.." × "..step.times)
    end
    overlay.headings:SetShown(not folded)
    overlay.mode:SetText(W.inventoryLabel())
    overlay.fold:SetText(folded and "+" or "-")
    for i,row in ipairs(overlay.rows) do
        local entry=list[overlay.offset+i]
        row.entry=entry
        row:SetShown(i<=count)
        if i<=count then
            UI.itemIcon(row.icon,entry.item)
            row.name:SetText(W.itemName(entry.item))
            if entry.craft then
                row.progress:SetText("|cffffd369Make × "..entry.count.."|r")
            elseif entry.manual then
                row.progress:SetText(tostring(entry.have))
            else
                row.progress:SetText(W.goalColor(entry)..entry.have.." / "..entry.goal.."|r")
            end
            row.need:SetText(tostring(entry.missing or "—"))
        end
    end
    overlay.pager:SetShown(pages and not folded)
    if pages then
        overlay.range:SetText(("%d–%d of %d"):format(overlay.offset+1,overlay.offset+LIMIT,#list))
        overlay.up:SetEnabled(overlay.offset>0)
        overlay.down:SetEnabled(overlay.offset+LIMIT<#list)
    end
end

local function scroll(delta,page)
    if W.db.tracker.folded then return end
    if UI.moveList(overlay,delta,#overlay.items-LIMIT,page) then draw() end
end

local function build()
    overlay=CreateFrame("Frame","CraftingWorkshopTracker",UIParent,"InsetFrameTemplate")
    W.trackerFrame=overlay
    overlay:Hide()
    overlay:SetSize(WIDTH,36)
    overlay:SetFrameStrata("MEDIUM")
    overlay:SetClampedToScreen(true)
    overlay:SetMovable(true)
    overlay:EnableMouseWheel(true)
    overlay:SetScript("OnMouseWheel",function(_,delta) scroll(-delta) end)
    overlay.rows,overlay.offset={},0
    position()

    local title=UI.hit(overlay,5,4,WIDTH-38,24,function() W.openTrackerItems() end)
    overlay.title=title
    UI.label(title,6,0,130,24,"GameFontNormal","Crafting Plan")
    overlay.mode=UI.label(title,WIDTH-143,0,99,24,"GameFontHighlightSmall","","RIGHT")
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart",function() overlay:StartMoving() end)
    title:SetScript("OnDragStop",function()
        overlay:StopMovingOrSizing()
        local left,top=overlay:GetLeft(),overlay:GetTop()
        if left and top then
            local settings=W.db.tracker
            local scale=overlay:GetScale()
            settings.x,settings.y=left*scale,top*scale-UIParent:GetHeight()
            W.layoutWindows(true)
        end
    end)
    overlay.fold=UI.button(overlay,WIDTH-30,4,24,"-",function()
        W.db.tracker.folded=not W.db.tracker.folded
        draw()
    end)

    overlay.headings=UI.place(CreateFrame("Frame",nil,overlay),5,TITLE,WIDTH-10,HEADINGS)
    UI.label(overlay.headings,6,0,155,HEADINGS,"GameFontNormalSmall","Material")
    UI.label(overlay.headings,163,0,82,HEADINGS,"GameFontNormalSmall","Have / goal","RIGHT")
    UI.label(overlay.headings,248,0,40,HEADINGS,"GameFontNormalSmall","Need","RIGHT")
    for i=1,LIMIT do
        local row=UI.hit(overlay,5,TITLE+HEADINGS+(i-1)*ROW,WIDTH-10,ROW,function(self)
            W.openTrackerItems(self.entry.item,self.entry.craft)
        end)
        overlay.rows[i]=row
        if i%2==0 then UI.background(row,0.8,0.8,0.8,0.045) end
        row.icon=UI.icon(row,5,1,18)
        row.name=UI.label(row,29,0,132,ROW,"GameFontHighlightSmall")
        row.progress=UI.label(row,163,0,82,ROW,"GameFontHighlightSmall","","RIGHT")
        row.need=UI.label(row,248,0,40,ROW,"GameFontHighlightSmall","","RIGHT")
        UI.iconTip(row,sourceTip).tipAnchor=overlay
        UI.guardRow(row)
        row.dismiss=UI.hit(row,WIDTH-33,0,23,ROW,function() W.setTracked(W.trackingKey(row.entry),false) end)
        UI.guardClick(row.dismiss,function() return row.entry and W.trackingKey(row.entry) end)
        UI.label(row.dismiss,0,0,23,ROW,"GameFontDisable","×","CENTER")
    end
    overlay.pager=UI.place(CreateFrame("Frame",nil,overlay),8,TITLE+HEADINGS+ROW*LIMIT,WIDTH-16,24)
    overlay.up=UI.pageButton(overlay.pager,0,0,"Up",function() scroll(-LIMIT,true) end)
    overlay.range=UI.label(overlay.pager,27,0,WIDTH-70,24,"GameFontDisableSmall","","CENTER")
    overlay.down=UI.pageButton(overlay.pager,WIDTH-40,0,"Down",function() scroll(LIMIT,true) end)
    overlay.nextCraft=UI.hit(overlay,5,0,WIDTH-10,24,function() W.openCraftOrder() end)
    UI.background(overlay.nextCraft,0.22,0.35,0.5,0.35)
    overlay.nextLabel=UI.label(overlay.nextCraft,6,0,WIDTH-22,24,"GameFontNormalSmall")
end

-- Keep the tracker independent of the main window and its shopping filter.
-- Bag and bank events refresh the plan, never poll inventory every frame.
function W.refreshTracker(shopping,targets,steps)
    local settings=W.db and W.db.tracker
    if not settings or not settings.enabled
        or not (next(W.db.plan) or next(settings.gathering)) then
        if overlay then overlay:Hide() end
        W.layoutWindows()
        return
    end
    if not targets and next(W.db.plan) then
        local _
        _,shopping,_,_,targets,steps=W.plan()
    end
    if next(W.db.plan) then W.watchScanExpiry() end
    shopping,targets,steps=shopping or {},targets or {},steps or {}
    if reveal then
        restoreInputs(reveal,steps,settings.hidden)
        reveal=nil
    end
    local items={}
    local rows=W.materialRows(targets,steps,true)
    for _,entry in ipairs(rows) do
        if not settings.hidden[W.trackingKey(entry)] then items[#items+1]=entry end
    end
    if #items==0 then
        if overlay then overlay:Hide() end
        W.layoutWindows()
        return
    end
    if not overlay then build() end
    overlay.wheelRemainder=0
    local first=steps[1]
    if first and settings.hidden[W.trackingKey(rows[#targets+1])] then first=nil end
    overlay.items,overlay.shopping,overlay.firstStep=items,shopping,first
    draw()
    overlay:Show()
    W.layoutWindows()
end

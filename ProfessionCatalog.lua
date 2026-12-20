local _,W=...
local UI=W.ui

-- Forever resets the unlearned filter as it rebuilds its list. Browse in a
-- child of the crafting page without writing filters or inventing schematics.
local browser
-- Direct enchants have no item in the planner. Use their spell and category
-- when the client is switching professions or an enchanter knows no rods.
local referenceJob,categoryJob={},{}
for _,recipe in ipairs(W.recipes) do
    categoryJob[W.recipeCategoryIDs[recipe.id]]=recipe.job
end
for job,pool in pairs(W.catalogExtras) do
    for _,recipe in ipairs(pool) do
        referenceJob[recipe.id]=job
        categoryJob[recipe.categoryID]=job
    end
end

local function currentJob()
    if not W.atProfession or InCombatLockdown() or not browser.localPage()
        or not browser.page.RecipeList.ScrollBox:IsVisible() then return end
    local base=W.localProfession()
    if not base then return end
    for i=2,#W.jobs do
        local job=W.jobs[i]
        if W.matchesProfession(base,job) and (not W.activeJob or W.activeJob==job) then return job end
    end
end

-- Merge by spell. The client also lists unobtainable spells as unlearned.
-- Only extend the catalog with learned spells from a confirmed profession.
local function records(job)
    local api=C_TradeSkillUI
    local results,seen={},{}
    local function add(recipe,learned)
        seen[recipe.id]=true
        results[#results+1]={recipe=recipe,value=learned==true}
    end
    local live={}
    for _,id in ipairs(api.GetAllRecipeIDs() or {}) do
        -- A completed local scan has already checked every plannable ID.
        if not live[id] and (not W.byID[id] or W.activeJob~=job) then
            local info=api.GetRecipeInfo(id)
            if info and (not info.recipeID or info.recipeID==id) and info.learned~=nil
                and not info.isDummyRecipe and not info.isGatheringRecipe and not info.isRecraft
                and not W.seasonalCategory(info.categoryID) then
                live[id]=info
            end
        end
    end
    local function include(pool)
        for _,r in ipairs(pool) do
            local info=live[r.id]
            if not info and r.skillLineAbilityID and api.GetRecipeInfoForSkillLineAbility then
                local ok,found=pcall(api.GetRecipeInfoForSkillLineAbility,r.skillLineAbilityID)
                if ok and found and found.recipeID==r.id and found.learned~=nil then info=found end
            end
            if info then add(r,info.learned) else add(r,W.learned(r)) end
        end
    end
    include(W.byJob[job])
    if W.catalogExtras[job] then include(W.catalogExtras[job]) end
    for id,info in pairs(live) do
        local owner=referenceJob[id] or categoryJob[info.categoryID] or W.activeJob
        if owner==job and info.learned and not seen[id] and not W.byID[id]
            and info.name and info.name~="" then
            add({id=id,name=info.name,job=job,categoryID=info.categoryID},true)
        end
    end
    table.sort(results,function(a,b)
        local first,second=a.recipe.skill or -1,b.recipe.skill or -1
        if first~=second then return first>second end
        if a.recipe.name==b.recipe.name then return a.recipe.id<b.recipe.id end
        return a.recipe.name<b.recipe.name
    end)
    return results
end

local function source(recipe)
    local text=W.source(recipe)
    if not text and C_TradeSkillUI.GetRecipeSourceText then
        local ok,value=pcall(C_TradeSkillUI.GetRecipeSourceText,recipe.id)
        if ok and value and value~="" then text=value end
    end
    return text or "No source reported."
end

local function formID()
    local form=browser.page.SchematicForm
    local info=form and form:GetRecipeInfo()
    if not info or not info.learned or not form:IsVisible() then return end
    local transaction=form.GetTransaction and form:GetTransaction()
    if transaction and transaction:GetRecipeID()~=info.recipeID then return end
    return info.recipeID
end

local function paintMaterials(detail,mats)
    detail.reagents:SetText(mats and ((PROFESSIONS_COLUMN_HEADER_REAGENTS or "Reagents")..":") or "")
    for i,row in ipairs(detail.ingredients) do
        local mat=mats and mats[i]
        row.entry=mat
        row:SetShown(mat~=nil)
        if mat then
            local have=W.bags(mat[1])
            local color=have>=mat[2] and "|cffffffff" or "|cff9e9e9e"
            row.count:SetText(color..have.."/"..mat[2].." "..W.itemName(mat[1]).."|r")
            UI.itemIcon(row.icon,mat[1])
        end
    end
end

-- Show the selected recipe immediately. Only the matching Blizzard
-- schematic can expose real crafting controls, even after a late event.
local function details(pane)
    local entry,detail=pane.selected,pane.detail
    local ready=entry and entry.learned and formID()==entry.id
    pane.cover:SetShown(not ready)
    detail:SetShown(not ready and entry~=nil)
    pane.notice:SetShown(not entry)
    if ready then return end
    if not entry then
        pane.notice:SetText(pane.chosen and "The selected recipe is hidden. Clear the search or filters to see it."
            or pane.empty:IsShown() and "No matching recipes." or "Select a recipe to see its details.")
        return
    end
    local r,output=entry.recipe,detail.output
    local background=browser.page.SchematicForm.Background
    local atlas=background and background.GetAtlas and background:GetAtlas()
    detail.background:SetShown(atlas~=nil)
    if atlas then detail.background:SetAtlas(atlas,false) end
    detail.title:SetText(r.name)
    local status=entry.learned and "Learned" or "|cffff7777Unlearned|r"
    if r.skill then status=status.."   ·   "..r.job.." "..r.skill end
    detail.status:SetText(status)
    detail.tools:SetText(r.tools and "Requires "..r.tools or "")
    detail.source:SetText(entry.learned and "Select this recipe in Blizzard’s list to craft it." or source(r))
    detail.native:SetShown(entry.learned)
    output.Icon:SetShown(r.item~=nil)
    detail.iconButton:SetShown(r.item~=nil)
    detail.spellIcon:SetShown(not r.item)
    if r.item then
        UI.itemIcon(output.Icon,r.item)
    else
        local texture=C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(r.id)
        detail.spellIcon:SetTexture(texture or (W.professionIcons and W.professionIcons[r.job]) or 134400)
    end
    if output.SetItemButtonQuality then
        local quality=r.item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(r.item)
        output:SetItemButtonQuality(quality or 1)
    end
    local amount=r.item and W.yield(r) or 1
    output.Count:SetText(amount>1 and amount or "")
    output.Count:SetShown(amount>1)
    output.CountShadow:SetShown(amount>1)
    local price,source
    if r.item then price,source=W.price(r.item) end
    local age=price and W.quoteAge(r.item,source)
    UI.priceText(detail.ask,price and ("AH each   "..W.money(price)..(age and "  "..age or "")) or "")
    paintMaterials(detail,r.mats)
end

-- Direct enchants target equipment without producing an equippable item.
-- Use localized filter names, preferring a dedicated Shield option when
-- the item tooltip calls both shields and held items "Off Hand".
local enchantSlots={
    [2495]={"CHESTSLOT","INVTYPE_CHEST"}, [2496]={"WRISTSLOT","INVTYPE_WRIST"},
    [2497]={"HANDSSLOT","INVTYPE_HAND"}, [2500]={"FEETSLOT","INVTYPE_FEET"},
    [2501]={"ENCHSLOT_2HWEAPON","INVTYPE_2HWEAPON","MAINHANDSLOT"},
    [2502]={"ENCHSLOT_WEAPON","INVTYPE_WEAPON","MAINHANDSLOT"},
    [2503]={"SHIELDSLOT","INVTYPE_SHIELD"}, [2504]={"SECONDARYHANDSLOT","INVTYPE_HOLDABLE"},
    [2505]={"NECKSLOT","INVTYPE_NECK"}, [2506]={"BACKSLOT","INVTYPE_CLOAK"},
}

local function slotMatches(recipe,allowed)
    if not recipe.item then
        local names=enchantSlots[recipe.categoryID]
        if names then
            for _,key in ipairs(names) do
                local selected=allowed[_G[key]]
                if selected~=nil then return selected end
            end
        end
        return
    end
    local _,_,_,slot=C_Item.GetItemInfoInstant(recipe.item)
    if slot=="INVTYPE_SHIELD" and allowed[SHIELDSLOT]~=nil then return allowed[SHIELDSLOT] end
    return allowed[slot=="" and NONEQUIPSLOT or _G[slot]]
end

-- Read Blizzard's filters without changing them. Unlearned spells omitted
-- by the client can still match the shared recipe and reagent search.
local function criteria(search)
    local api=C_TradeSkillUI
    local craftable=api.GetOnlyShowMakeableRecipes and api.GetOnlyShowMakeableRecipes()
    local skillUp=api.GetOnlyShowSkillUpRecipes and api.GetOnlyShowSkillUpRecipes()
    local slots=api.AreAnyInventorySlotsFiltered and api.AreAnyInventorySlotsFiltered()
    local level=search:match("^~%d+") or search:match("^%d+%s*%-?%s*%d*$")
    local filtered={}
    if level or slots or (craftable and not skillUp) then
        for _,id in ipairs(api.GetFilteredRecipeIDs() or {}) do filtered[id]=true end
    end
    local allowed={}
    if slots then
        for index=1,api.GetAllFilterableInventorySlotsCount() do
            local name=api.GetFilterableInventorySlotName(index)
            if name then allowed[name]=not api.IsInventorySlotFiltered(index) end
        end
    end
    return function(entry)
        local recipe,learned=entry.recipe,entry.value
        if browser.mode=="Learned" and not learned or browser.mode=="Unlearned" and learned then return false end
        if level then return filtered[recipe.id] end
        if not W.matchesSearch(recipe,search) then return false end
        if skillUp then
            local _,_,chance=W.recipeSkill(recipe,learned)
            if not chance or chance<=0 then return false end
        end
        if craftable then
            if not learned then return false end
            if not skillUp then return filtered[recipe.id] end
            if (api.GetCraftableCount(recipe.id) or 0)<1 then return false end
        end
        if slots then
            if learned and not skillUp then return filtered[recipe.id] end
            local selected=slotMatches(recipe,allowed)
            if selected==nil then return filtered[recipe.id] end
            return selected
        end
        return true
    end
end

-- Use the native recipe and category templates in a separate scroll box.
-- This keeps catalog-only spells out of Blizzard's crafting transactions.
local function nodeData(self) return self.data end

-- A list rebuild may run before the game initializes its form. Only a
-- deliberate click should take precedence over a later native selection.
local function selectedEntry(pane)
    -- A hidden selection must never fall through to another craft.
    if pane.chosen then return pane.entries[pane.chosen] end
    return pane.entries[formID()] or pane.firstMissing
end

local function filter(pane,reset,requestedID)
    local matches={}
    local accept=criteria(pane.search:GetText():lower():match("^%s*(.-)%s*$"))
    for _,entry in ipairs(pane.pool) do
        if accept(entry) then matches[#matches+1]=entry end
    end
    local rows=W.categoryRows(matches,pane.closed,nil,true)
    if reset then pane.chosen=requestedID end
    pane.entries,pane.firstMissing={},nil
    local hasLearned=false
    for _,entry in ipairs(rows) do
        local r=entry.recipe
        if r then
            entry.id,entry.name,entry.learned=r.id,r.name,entry.value
            entry.GetData=nodeData
            pane.entries[entry.id]=entry
            if entry.learned then hasLearned=true
            elseif not pane.firstMissing then pane.firstMissing=entry end
        end
    end
    if hasLearned then pane.firstMissing=nil end
    pane.selected=selectedEntry(pane)
    pane.empty:SetShown(#rows==0)
    local position=ScrollBoxConstants.RetainScrollPosition
    if reset then position=ScrollBoxConstants.DiscardScrollPosition end
    pane.list:SetDataProvider(CreateDataProvider(rows),position)
    if reset and pane.selected then
        pane.list:ScrollToElementData(pane.selected,ScrollBoxConstants.AlignNearest,0,true)
    end
    details(pane)
    browser.updateTrack()
end

local function highlight(row,entry)
    if entry.recipe then row:SetSelected(W.professionCatalog.selected==entry) end
end

local function modifiedClick(entry)
    local api=C_TradeSkillUI
    local ok,link=pcall(api.GetRecipeLink,entry.id)
    if not ok or not link then
        link=C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(entry.id)
    end
    if link and HandleModifiedItemClick(link) then return end
    if entry.live and IsModifiedClick("RECIPEWATCHTOGGLE") and Professions.CanTrackRecipe(entry.data.recipeInfo) then
        api.SetRecipeTracked(entry.id,not api.IsRecipeTracked(entry.id,false),false)
    end
end

local function favoriteMenu(row,entry)
    local api=C_TradeSkillUI
    if not entry.live or not MenuUtil or not api.IsRecipeFavorite or not api.SetRecipeFavorite then return end
    local favorite=api.IsRecipeFavorite(entry.id)
    MenuUtil.CreateContextMenu(row,function(_,root)
        root:CreateButton(favorite and BATTLE_PET_UNFAVORITE or BATTLE_PET_FAVORITE,function()
            if row.entry==entry and currentJob()==entry.recipe.job then
                api.SetRecipeFavorite(entry.id,not favorite)
            end
        end)
    end)
end

local function clickRow(row,button)
    local pane,entry=W.professionCatalog,row.entry
    if not entry or not browser.job or currentJob()~=browser.job then return end
    if button=="RightButton" then favoriteMenu(row,entry) return end
    if button~="LeftButton" then return end
    if entry.category then
        pane.closed[entry.key]=not entry.collapsed
        filter(pane)
        return
    end
    if IsModifiedClick and IsModifiedClick() then modifiedClick(entry) return end
    -- A new local click supersedes an earlier Open from Workshop.
    W.pendingRecipe=nil
    pane.selected,pane.chosen=entry,entry.id
    pane.list:ForEachFrame(highlight)
    details(pane)
    if entry.learned and formID()~=entry.id then
        -- A native filter can omit even a learned spell. Try once, keeping
        -- the preview usable if WoW cannot open it in this list.
        local info=C_TradeSkillUI.GetRecipeInfo(entry.id)
        if info and info.learned and info.recipeID==entry.id then
            pcall(C_TradeSkillUI.OpenRecipe,entry.id)
        else
            browser:refresh(true)
        end
    end
    browser.updateTrack()
end

-- Blizzard recycles its own rows separately. Resolve the learned spell
-- against the live tree at click time, never by visible row number.
local function nativeRow(id,reveal)
    local box=browser.page.RecipeList.ScrollBox
    local function matches(node)
        local data=node and node:GetData()
        local info=data and data.recipeInfo
        return info and info.learned and info.recipeID==id
    end
    local function match(button,node)
        if matches(node) and button:IsVisible() then return button end
    end
    local target=box:ForEachFrame(match)
    if reveal and not target and box.ScrollToElementDataByPredicate then
        box:ScrollToElementDataByPredicate(matches,ScrollBoxConstants.AlignNearest,0,true)
    end
    return target
end

-- Let WoW dispatch the real hardware click outside combat. Calling
-- SelectRecipe or form:Init from addon code can taint crafting controls.
local function recipeAction(row)
    local action=CreateFrame("Button",nil,row,"InsecureActionButtonTemplate")
    action:SetAllPoints(row)
    action:RegisterForClicks("LeftButtonUp","RightButtonUp")
    action:SetAttribute("useOnKeyDown",false)
    action:SetAttribute("type1","click")
    if action.SetPropagateMouseMotion then action:SetPropagateMouseMotion(true) end
    local pressed
    local function plain(button)
        return button=="LeftButton" and not (IsModifiedClick and IsModifiedClick())
    end
    action:SetScript("OnMouseDown",function(_,button)
        pressed=row.entry.id
        -- Let a scrolled row finish layout before release. The frame may
        -- be recycled during the press, so resolve it again in PreClick.
        if plain(button) and browser.job and currentJob()==browser.job then
            pcall(nativeRow,pressed,true)
        end
    end)
    action:SetScript("PreClick",function(self,button)
        self:SetAttribute("clickbutton1",nil)
        local entry=row.entry
        if not pressed or entry.id~=pressed or not entry.live or not self:IsVisible()
            or not browser.job or currentJob()~=browser.job then
            pressed=nil
            return
        end
        if plain(button) then
            local ok,target=pcall(nativeRow,pressed,false)
            if ok and target then self:SetAttribute("clickbutton1",target) end
        end
    end)
    action:SetScript("PostClick",function(self,button)
        self:SetAttribute("clickbutton1",nil)
        local id=pressed
        pressed=nil
        if id and row.entry.id==id and self:IsVisible() then clickRow(row,button) end
    end)
    return action
end

local function bindRow(row,entry)
    if not row.entry then
        row:SetScript("OnClick",clickRow)
        local press=UI.guardRow(row)
        -- Native icon clicks forward to row:Click after every Init. The
        -- child receives the press, even if a search then recycles the row.
        if row.LockedIcon then row.LockedIcon:HookScript("OnMouseDown",press) end
    end
    row.entry=entry
end

local function initHeader(row,entry)
    bindRow(row,entry)
    row:SetHeaderText(entry.name)
    row:UpdateCollapsedState(entry.collapsed)
    row.RankBar:Hide()
end

-- These are our own recycled Blizzard template rows. Leave Blizzard's
-- scroll box untouched. Reclaim the skill column at 300 and measure the
-- visible count, price and lock again whenever a row is reused.
local function layoutRecipe(row,entry)
    if not row.chance then
        row.chance=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        row.chance:SetSize(36,16)
        row.chance:SetPoint("LEFT",row,"LEFT",0,0)
        row.chance:SetJustifyH("CENTER")
        row.sale=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        row.sale:SetWordWrap(false)
        row.sale:SetJustifyH("RIGHT")
    end
    local r=entry.recipe
    local show=W.showSkillUps(r.job)
    local left=show and 39 or 5
    row.SkillUps:Hide()
    row.chance:SetShown(show)
    if show then
        local color,text,percent=W.recipeSkill(r,entry.learned)
        local value=percent and (percent.."%") or text or "–"
        row.chance:SetText((color or "|cff999999")..value.."|r")
    end
    local right=5+(row.LockedIcon:IsShown() and row.LockedIcon:GetWidth() or 0)
    local count=row.Count:IsShown() and row.Count:GetStringWidth() or 0
    local available=row:GetWidth()-left-right-count
    local price,source
    if r.item then price,source=W.price(r.item) end
    row.sale:SetShown(price~=nil)
    if price then
        row.sale:ClearAllPoints()
        row.sale:SetPoint("RIGHT",row,"RIGHT",-right,0)
        row.sale:SetWidth(math.max(1,available-46))
        local prefix=W.quoteAge(r.item,source) and "|cffffbf66~|r" or ""
        UI.priceText(row.sale,prefix..W.money(price))
        local width=math.min(row.sale:GetWidth(),math.ceil(row.sale:GetStringWidth())+1)
        row.sale:SetWidth(width)
        available=available-width-6
    end
    row.Label:ClearAllPoints()
    row.Label:SetPoint("LEFT",row,"LEFT",left,0)
    row.Label:SetWidth(row:GetWidth())
    row.Label:SetWidth(math.max(1,math.min(available,row.Label:GetStringWidth())))
end

local function initRecipe(row,entry)
    bindRow(row,entry)
    local info=entry.learned and C_TradeSkillUI.GetRecipeInfo(entry.id)
    if info and info.learned and info.recipeID==entry.id and info.name then
        entry.live=true
        entry.data={recipeInfo=info}
        row:Init(entry,false)
    else
        -- No live schematic is required to paint a name. Do not ask the
        -- client for craftable counts for unknown or unlearned spells.
        entry.live=nil
        entry.data={recipeInfo={recipeID=entry.id,name=entry.name,learned=entry.learned}}
        row.learned=entry.learned
        row.SkillUps:Hide()
        row.Count:Hide()
        local lock=row.LockedIcon
        lock:ClearAllPoints()
        lock:SetPoint("RIGHT")
        lock:SetScript("OnEnter",nil)
        lock:SetScript("OnClick",function(_,button) row:Click(button) end)
        lock:SetShown(not entry.learned)
        row.Label:SetText(entry.name)
        row:SetLabelFontColors(row:GetLabelColor())
    end
    if entry.live and not row.action then row.action=recipeAction(row) end
    if row.action then row.action:SetShown(entry.live==true) end
    highlight(row,entry)
    layoutRecipe(row,entry)
end

local function buildList(pane,native)
    local left=CreateFrame("Frame",nil,pane)
    left:SetPoint("TOPLEFT",native,"TOPLEFT",0,-35)
    left:SetPoint("BOTTOMRIGHT",native,"BOTTOMRIGHT")
    left:EnableMouse(true)
    UI.background(left,.058,.049,.039,1)
    local background=left:CreateTexture(nil,"BORDER")
    background:SetAllPoints()
    background:SetAtlas("Professions-background-summarylist")
    pane.empty=UI.label(left,30,20,244,40,"GameFontNormal","No matching recipes.","CENTER")
    local scroll=CreateFrame("Frame",nil,left,"WowScrollBoxList")
    scroll:SetAllPoints(native.ScrollBox)
    local bar=CreateFrame("EventFrame",nil,left,"MinimalScrollBar")
    bar:SetPoint("TOPLEFT",scroll,"TOPRIGHT")
    bar:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT")
    local view=CreateScrollBoxListLinearView(5,5,0,5,1)
    view:SetElementFactory(function(factory,entry)
        if entry.category then factory("ProfessionsRecipeListCategoryTemplate",initHeader)
        else factory("ProfessionsRecipeListRecipeTemplate",initRecipe) end
    end)
    view:SetElementExtentCalculator(function(_,entry) return entry.category and 25 or 20 end)
    ScrollUtil.InitScrollBoxListWithScrollBar(scroll,bar,view)
    return scroll
end

local function materialSlot(parent,index)
    local x=28+((index-1)%2)*165
    local y=128+math.floor((index-1)/2)*45
    local row=UI.place(CreateFrame("Frame",nil,parent),x,y,154,39)
    row.icon=UI.icon(row,0,0,39)
    local border=row:CreateTexture(nil,"OVERLAY")
    border:SetAllPoints(row.icon)
    border:SetAtlas("Professions-Slot-Frame",false)
    row.count=UI.label(row,46,0,108,39,"GameFontHighlight_NoShadow")
    row.count:SetWordWrap(true)
    UI.iconTip(row,function(self) UI.itemTip(self.entry[1]) end)
    UI.guardRow(row)
    return row
end

-- Use the game's portrait, typography and profession art without building
-- a transaction for a recipe the character may not know.
local function buildDetails(pane,page,width,height)
    local d=CreateFrame("Frame",nil,pane.cover)
    d:SetSize(width,height-32)
    d:SetAllPoints(page.SchematicForm)
    d.background=d:CreateTexture(nil,"BACKGROUND")
    d.background:SetAllPoints()
    local border=d:CreateTexture(nil,"BORDER")
    border:SetAllPoints()
    border:SetAtlas("common-insideframe",false)
    local output=CreateFrame("Button",nil,d,"ProfessionsOutputButtonTemplate")
    output:SetPoint("TOPLEFT",d,"TOPLEFT",28,-22)
    output.Icon:SetSize(53,53)
    output.iconX,output.iconY,output.iconSize=0,0,47
    d.output=output
    d.iconButton=UI.iconHover(output,function() UI.itemTip(pane.selected.recipe.item) end)
    d.spellIcon=output:CreateTexture(nil,"BORDER")
    d.spellIcon:SetAllPoints(output.Icon)
    if output.CircleMask then d.spellIcon:AddMaskTexture(output.CircleMask) end
    d.title=UI.label(d,89,13,width-105,36,"GameFontHighlightMed2")
    d.title:SetWordWrap(true)
    d.status=UI.label(d,89,49,width-105,18,"GameFontHighlightSmall")
    d.tools=UI.label(d,27,78,width-54,22,"GameFontHighlightSmall")
    d.reagents=UI.label(d,27,102,width-54,20,"GameFontNormalSmall")
    d.ingredients={}
    for i=1,8 do d.ingredients[i]=materialSlot(d,i) end
    d.source=UI.label(d,27,330,width-54,92,"GameFontHighlightSmall")
    d.source:SetJustifyV("TOP")
    d.source:SetWordWrap(true)
    d.ask=UI.label(d,27,433,width-54,22,"GameFontHighlightSmall","","RIGHT")
    d.native=UI.button(d,0,0,132,"Blizzard list",function()
        if not browser.job or browser.job~=currentJob() then return end
        browser.nativeOnly=true
        W.refreshProfessionControls()
    end)
    d.native:ClearAllPoints()
    d.native:SetPoint("BOTTOMRIGHT",pane.cover,"BOTTOMRIGHT",-5,2)
    return d
end

local function build(page)
    -- The book and the crafting page have different widths. Keep the
    -- input shield anchored over the entire form as they change size.
    local height=math.floor(page.RecipeList:GetHeight())
    local width=math.floor(page:GetWidth())-316
    local pane=CreateFrame("Frame",nil,page)
    pane:SetPoint("TOPLEFT",page.RecipeList,"TOPLEFT")
    pane:SetPoint("BOTTOMRIGHT",page,"BOTTOMRIGHT",-5,5)
    pane:SetFrameLevel(page:GetFrameLevel()+40)
    pane.search=page.RecipeList.SearchBox
    pane.list=buildList(pane,page.RecipeList)
    pane.cover=CreateFrame("Frame",nil,pane)
    pane.cover:SetPoint("TOPLEFT",pane,"TOPLEFT",306,0)
    pane.cover:SetPoint("BOTTOMRIGHT",pane,"BOTTOMRIGHT")
    pane.cover:EnableMouse(true)
    pane.cover:EnableMouseWheel(true)
    UI.background(pane.cover,.058,.049,.039,1)
    pane.notice=UI.label(pane.cover,16,0,width-32,height,"GameFontHighlight","","CENTER")
    pane.notice:SetWordWrap(true)
    pane.detail=buildDetails(pane,page,math.min(360,width),height)
    return pane
end

local methods={}
function methods:selection()
    local pane=W.professionCatalog
    if pane and pane:IsVisible() and pane.selected
        and self.job and self.job==currentJob()
        and (not pane.selected.learned or formID()==pane.selected.id) then return pane.selected.id end
end

function methods:hide()
    self.job,self.mode=nil,nil
    local pane=W.professionCatalog
    if pane and pane:IsShown() then
        pane:Hide()
        pane.pool,pane.selected,pane.entries,pane.firstMissing=nil,nil,nil,nil
        pane.chosen=nil
        pane.list:SetDataProvider(CreateDataProvider({}))
    end
end

function methods:refresh(force)
    if not W.atProfession then self.nativeOnly=nil end
    local job=currentJob()
    if job~=self.job then self:hide() end
    if not job then return end
    local pane=W.professionCatalog
    if not self.job then
        self.job,self.mode=job,"All"
        pane=pane or build(self.page)
        W.professionCatalog=pane
        pane.reset,pane.closed=true,{}
        pane:Show()
        if W.fallbackReadAt and W.now()-W.fallbackReadAt>=60 then W.invalidate() end
    end
    W.expireQuotes()
    if force or not pane.pool or pane.revision~=W.skillRevision then
        pane.pool,pane.revision=records(job),W.skillRevision
        filter(pane,pane.reset)
        pane.reset=nil
    elseif C_TradeSkillUI.GetOnlyShowMakeableRecipes and C_TradeSkillUI.GetOnlyShowMakeableRecipes() then
        -- Inventory changes can add or remove rows without a new profession scan.
        filter(pane,false)
    else
        pane.list:ForEachFrame(function(row,entry)
            if entry.live then row:SetCraftableCount(false) end
            if entry.recipe and (entry.live or pane.drawnValues~=W.values) then layoutRecipe(row,entry) end
        end)
        details(pane)
    end
    pane.drawnValues=W.values
    W.watchScanExpiry()
end

function methods:choose(mode)
    if not self.job or self.job~=currentJob() then return end
    W.pendingRecipe=nil
    if self.page.CreateMultipleInputBox then self.page.CreateMultipleInputBox:ClearFocus() end
    self.mode=mode
    local pane=W.professionCatalog
    pane.closed={}
    filter(pane,true)
end

-- An open request from Workshop can finish before or after the form's
-- Init hook. Keep the list mounted in either order.
function W.followProfessionRecipe(id)
    if not browser or not browser.job or browser.job~=currentJob() then return end
    local pane=W.professionCatalog
    if browser.mode=="Unlearned" then browser.mode="All" end
    pane.closed={}
    filter(pane,true,id)
end

function W.attachProfessionCatalog(page,localPage,updateTrack)
    local list=page.RecipeList
    local dropdown=list.FilterDropdown
    if not dropdown or not list.SearchBox or not Menu or not Menu.ModifyMenu then return end
    if not ScrollUtil or not ScrollUtil.InitScrollBoxListWithScrollBar or not CreateScrollBoxListLinearView then return end
    browser=setmetatable({page=page,localPage=localPage,updateTrack=updateTrack},{__index=methods})
    -- Only extend this profession's filter. Blizzard owns search, reset,
    -- skill-up, available materials and equipment-slot filters.
    Menu.ModifyMenu("MENU_PROFESSIONS_FILTER",function(owner,root)
        if owner~=dropdown then return end
        local job=currentJob()
        if not job then return end
        if browser.job~=job then browser:refresh() end
        local function checked(mode) return browser.mode==mode end
        local function choose(mode)
            if job==browser.job then browser:choose(mode) end
        end
        root:CreateDivider()
        root:CreateTitle("Recipes")
        for _,mode in ipairs({"All","Learned","Unlearned"}) do
            root:CreateRadio(mode,checked,choose,mode)
        end
    end)
    if dropdown.ResetButton then
        dropdown.ResetButton:HookScript("OnClick",function() browser:choose("All") end)
    end
    list.SearchBox:HookScript("OnTextChanged",function(_,userInput)
        local pane=W.professionCatalog
        if pane and pane.pool and currentJob()==browser.job then
            if userInput then W.pendingRecipe=nil end
            pane.closed={}
            filter(pane,true)
        end
    end)
    local function updateForm()
        local pane=W.professionCatalog
        if not pane or not pane:IsVisible() or not pane.entries then return end
        local entry=selectedEntry(pane)
        if entry~=pane.selected then
            pane.selected=entry
            pane.list:ForEachFrame(highlight)
        end
        details(pane)
        browser.updateTrack()
    end
    hooksecurefunc(page.SchematicForm,"Init",updateForm)
    page.SchematicForm:HookScript("OnShow",updateForm)
    page.SchematicForm:HookScript("OnHide",updateForm)
    return browser
end

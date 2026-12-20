local _,W=...

-- Read the selection from the active list only. The Blizzard schematic
-- can still point at a learned recipe behind an unlearned preview.
local page,form,box,track,browser
local companion,preview,queued

local function recipeID(info)
    if not info or info.isRecraft or info.isDummyRecipe or info.isGatheringRecipe then return end
    return info.recipeID
end

-- ForeverRecipes can show an unlearned recipe over a different
-- native schematic. Its remembered list selection can also be stale after
-- reagent navigation. Read the visible details, never the selection history.
local function companionRecipe()
    local fr=companion
    if not fr or fr~=ForeverRecipes or fr.page~=page or fr.pendingRecipeDetails
        or (fr.navigation and fr.navigation.pending)
        or (fr.GatheringPanel and fr.GatheringPanel.Selected()) then return end
    local base=W.localProfession()
    if not base then return end
    -- The preview is a direct child created lazily by ForeverRecipes. Its
    -- parent survives changing professions and the same panel is reused.
    if not preview then
        for _,child in ipairs({page:GetChildren()}) do
            if child.frRecipeInfo and child:IsVisible() then
                preview=child
                break
            end
        end
    end
    local id
    if preview and preview:IsVisible() then
        id=recipeID(preview.frRecipeInfo)
    else
        id=recipeID(form:GetRecipeInfo())
        if not id or not fr.NativeRecipeSelected(page,id) then return end
    end
    local r=W.byID[id]
    if r and W.matchesProfession(base,r.job) then return id end
end

local function localPage()
    -- Replacement windows can leave the Blizzard frame shown at zero alpha.
    return not (ProfessionsFrame.GetEffectiveAlpha and ProfessionsFrame:GetEffectiveAlpha()==0)
        and not (ProfessionsFrame.BookPage and ProfessionsFrame.BookPage:IsVisible())
        and not (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled())
        and not (Professions and Professions.InLocalCraftingMode and not Professions.InLocalCraftingMode())
end

local function standalone()
    return W.db.professionRows~=false and not (browser and browser.nativeOnly)
        and not ForeverRecipes and not AuctionMaster
        and (not box.GetAlpha or box:GetAlpha()>0) and localPage()
end

local function selection()
    if InCombatLockdown() or not box:IsVisible() or not localPage() or (AuctionMaster and not ForeverRecipes)
        or C_TradeSkillUI.IsDataSourceChanging() then return end
    local id
    if ForeverRecipes then
        -- A changed or unsupported companion must never expose a hidden craft.
        local ok,visible=pcall(companionRecipe)
        if not ok then return end
        id=visible
    elseif browser and standalone() then
        -- During a profession switch a stale native form can still be
        -- visible. Wait until the local list has confirmed the new job.
        id=browser:selection()
    else
        if not form:IsVisible() or (box.GetAlpha and box:GetAlpha()==0) then return end
        id=recipeID(form:GetRecipeInfo())
        local recipe=W.byID[id]
        local base=recipe and W.localProfession()
        if not base or not W.matchesProfession(base,recipe.job) then return end
        local transaction=form.GetTransaction and form:GetTransaction()
        if transaction and transaction:GetRecipeID()~=id then return end
    end
    local recipe=W.byID[id]
    if recipe then
        return id,W.db.plan[id] or 0,W.db.plan[id] and W.recipeTracked(recipe) or false
    end
end

local function updateTrack()
    if not track then return end
    local id,count,tracking=selection()
    if (id~=track.recipe or count~=track.count or tracking~=track.tracking)
        and GameTooltip:IsOwned(track) then GameTooltip:Hide() end
    track:SetShown(id~=nil)
    track.recipe,track.count,track.tracking=id,count,tracking
    if not id then return end
    track:SetEnabled(W.batchAction(nil).kind~="busy")
    track:SetText(count==0 and "Track in plan" or not tracking and "Show on tracker"
        or count==1 and "Remove from plan" or ("In plan (%d) · Open"):format(count))
end

-- Refresh the tracking action on a source change even in native-only mode.
function W.closeProfessionCatalog()
    if browser then
        browser.nativeOnly=nil
        browser:hide()
    end
    updateTrack()
end

function W.refreshProfessionControls(force)
    if browser then browser:refresh(force) end
    updateTrack()
end

local function togglePlan()
    local id,count,tracking=selection()
    if not id or id~=track.recipe or count~=track.count or tracking~=track.tracking
        or W.batchAction(nil).kind=="busy" then updateTrack() return end
    GameTooltip:Hide()
    if count==0 or not tracking then
        W.trackRecipe(W.byID[id])
    elseif count==1 then
        W.changePlan(id,-1)
    else
        W.openPlannedRecipe(W.byID[id])
    end
end

local function makeButton(shortcut)
    track=CreateFrame("Button",nil,page,"UIPanelButtonTemplate")
    track:Hide()
    track:SetSize(160,24)
    track:SetPoint("RIGHT",shortcut,"LEFT",-8,0)
    track:SetScript("OnClick",togglePlan)
    W.ui.guardClick(track,selection)
    W.ui.tip(track,function()
        if not track.recipe then return end
        GameTooltip:SetText(W.byID[track.recipe].name)
        W.ui.line(track.count==0 and "Plan one craft and track its materials."
            or not track.tracking and "Show the tracker without changing your plan."
            or track.count==1 and "Remove this craft and its material goals from your plan."
            or "Open Crafting Plan to adjust or remove this quantity.")
    end)
end

-- An addon can change its list, details and navigation during the same
-- click. Re-read the finished selection once, without polling every frame.
local function afterSelection()
    if queued then return end
    queued=true
    C_Timer.After(0,function()
        queued=nil
        updateTrack()
    end)
end

local function attachCompanion()
    local fr=ForeverRecipes
    if companion or type(fr)~="table" or not W.hasForeverRecipesBridge() then return end
    -- If a patch changes the selection API, keep the Workshop shortcut
    -- but never show Track for an unverified or obscured recipe.
    local panel=fr.GatheringPanel
    if type(fr.NativeRecipeSelected)~="function" or type(fr.RefreshDiagnosticDetails)~="function"
        or type(fr.Favorites)~="table" or type(fr.Favorites.UpdateDetails)~="function"
        or type(panel)~="table" or type(panel.Selected)~="function"
        or type(panel.Show)~="function" or type(panel.Hide)~="function" then return end
    companion=fr
    hooksecurefunc(fr,"RefreshDiagnosticDetails",afterSelection)
    hooksecurefunc(fr.Favorites,"UpdateDetails",afterSelection)
    hooksecurefunc(panel,"Show",afterSelection)
    hooksecurefunc(panel,"Hide",afterSelection)
end

function W.attachProfessionButtons(shortcut)
    if track then attachCompanion() return end
    page=ProfessionsFrame.CraftingPage
    form=page and page.SchematicForm
    box=page and page.RecipeList and page.RecipeList.ScrollBox
    if not box or not form or not form.GetRecipeInfo or not form.Init or not hooksecurefunc then return end
    makeButton(shortcut)
    if not ForeverRecipes and not AuctionMaster then
        browser=W.attachProfessionCatalog(page,standalone,updateTrack)
    end
    hooksecurefunc(form,"Init",updateTrack)
    box:HookScript("OnShow",function()
        W.observeProfession()
        W.refreshProfessionControls()
    end)
    box:HookScript("OnHide",W.refreshProfessionControls)
    W.observeProfession()
    attachCompanion()
    W.refreshProfessionControls()
end

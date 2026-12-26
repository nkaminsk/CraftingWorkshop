-- Exercise only the public frame surface and selection notifications needed
-- by Workshop. The separately installed recipe browser owns the rest.
local function exercise(version,late,unsupported,changeHooks)
    CraftingWorkshopDB,CraftingWorkshopScanDB=nil,nil
    local fr={Favorites={},GatheringPanel={},navigation={},ScrollList={}}
    ForeverRecipes=not late and fr or nil
    C_AddOns={}
    function C_AddOns.IsAddOnLoaded(name)
        local loaded=name=="ForeverRecipes" and ForeverRecipes==fr
        return loaded,loaded
    end
    function C_AddOns.GetAddOnMetadata(name,key)
        if name=="ForeverRecipes" and key=="Version" then return version end
    end
    function GetProfessions() return 1 end
    function GetProfessionInfo() return "Alchemy",0,300,300,0,0,171 end
    local gamepad,linked,gathering=false,false,nil
    InputUtil={IsGamepadUIEnabled=function() return gamepad end}
    Professions={InLocalCraftingMode=function() return not linked end}
    function fr.GatheringPanel.Selected() return gathering end
    function fr.GatheringPanel.Show(_,entry) gathering=entry end
    function fr.GatheringPanel.Hide() gathering=nil end
    function fr.Favorites.Editable() return not linked end
    function fr.Favorites.UpdateDetails() end
    function fr.RefreshDiagnosticDetails() end
    function fr.ScrollList.IsOverlayActive() return true end
    local unexpected={}
    local function forbid(name)
        return function() unexpected[#unexpected+1]=name end
    end
    Menu={ModifyMenu=forbid("menu")}
    ScrollUtil={AddInitializedFrameCallback=forbid("native rows")}
    function hooksecurefunc(object,key,after)
        local before=assert(object[key],key)
        object[key]=function(...)
            local result=before(...)
            after(...)
            return result
        end
    end
    local W=dofile("tests/client.lua")
    local api=C_TradeSkillUI
    local oil,fire,frost,elixir=7837,17574,17575,7845
    local function info(id,learned)
        return {recipeID=id,name=W.byID[id] and W.byID[id].name or "Unknown",learned=learned}
    end
    function api.GetAllRecipeIDs() return {oil,fire,frost,elixir} end
    function api.GetRecipeInfo(id) return info(id,id==fire or id==oil or id==elixir) end
    function api.GetBaseProfessionInfo() return {professionName="Alchemy",professionID=171} end
    function api.IsTradeSkillLinked() return linked end
    api.OpenRecipe,api.CraftRecipe=forbid("open"),forbid("craft")
    api.SetShowLearned,api.SetShowUnlearned=forbid("learned filter"),forbid("unlearned filter")
    local page=CreateFrame("Frame",nil,ProfessionsFrame)
    ProfessionsFrame.CraftingPage=page
    page:SetSize(673,594)
    function page:GetChildren() return unpack(self.children) end
    local list=CreateFrame("Frame",nil,page)
    page.RecipeList=list
    list.SearchBox=CreateFrame("EditBox",nil,list)
    list.FilterDropdown=CreateFrame("DropdownButton",nil,list)
    list.SelectRecipe=forbid("select")
    local box=CreateFrame("Frame",nil,list)
    list.ScrollBox=box
    function box:GetAlpha() return 0 end
    box.ForEachFrame=forbid("row traversal")
    box.SetDataProvider=forbid("provider")
    box.RegisterCallback=forbid("list callback")
    local form=CreateFrame("Frame",nil,page)
    page.SchematicForm=form
    function form:Init(recipe) self.current=recipe end
    function form:GetRecipeInfo() return self.current end
    function form:GetTransaction()
        return {GetRecipeID=function() return form.current.recipeID end}
    end
    form:Init(api.GetRecipeInfo(oil))
    local preview
    fr.page,fr.lastInfo=page,api.GetBaseProfessionInfo()
    local nativeReady=true
    function fr.NativeRecipeSelected(owner,id)
        return nativeReady and owner==page and not (preview and preview:IsVisible()) and form.current.recipeID==id
    end
    -- A previously clicked row can disagree with a preview opened via a reagent.
    function fr.ScrollList.GetUserSelected() return {recipeID=oil,line=171,info=api.GetRecipeInfo(oil)} end
    local function showPreview(id,learned)
        preview=preview or CreateFrame("Frame",nil,page)
        preview.frRecipeInfo,preview.frLearned=info(id,learned),learned
        preview:Show()
        fr.Favorites.UpdateDetails(page,preview.frRecipeInfo,preview)
    end
    local function notify()
        fr.RefreshDiagnosticDetails(page,preview and preview.frRecipeInfo or form.current)
        advance(.1)
    end
    if changeHooks then changeHooks(fr) end
    send("ADDON_LOADED","Blizzard_Professions")
    if late then
        ForeverRecipes=fr
        send("ADDON_LOADED","ForeverRecipes")
    end
    send("TRADE_SKILL_SHOW")
    advance(.4)
    assert(W.status(W.byID[frost])=="Unlearned" and W.learned(W.byID[oil]))
    local workshop=find("Workshop","Button")
    if unsupported then
        showPreview(frost,false)
        notify()
        assert(not pcall(find,"Track in plan","Button"),"unsupported companion exposed a hidden recipe")
        assert(workshop:IsVisible() and not next(W.db.plan) and #unexpected==0)
        return
    end
    local track=find("Track in plan","Button")
    assert(workshop:GetParent()==ProfessionsFrame and track:GetParent()==page)
    assert(workshop.anchorArgs[3]=="BOTTOM" and track.anchorArgs[2]==workshop,"use the same centered pair with the companion")
    local down=assert(track:GetScript("OnMouseDown"))
    -- A learned reagent can open outside the filtered list. The old
    -- schematic is still in the form while the new one is loading.
    list.SearchBox:SetText(W.byID[elixir].name)
    form:Init(api.GetRecipeInfo(elixir))
    notify()
    fr.navigation.pendingAsyncOpen={id=oil,line=171}
    nativeReady=false
    track:click()
    assert(not next(W.db.plan) and not track:IsVisible(),"cannot track the previous recipe during navigation")
    fr.navigation.pendingAsyncOpen=nil
    nativeReady=true
    form:Init(api.GetRecipeInfo(oil))
    notify()
    track:click()
    assert(W.db.plan[oil]==1 and not W.db.plan[elixir],"track Fire Oil hidden by search")
    form:Init(api.GetRecipeInfo(elixir)) -- Back
    notify()
    track:click()
    assert(W.db.plan[elixir]==1 and W.db.plan[oil]==1,"Back restores the original track action")
    assert(list.SearchBox:GetText()==W.byID[elixir].name,"leave the companion's search alone")
    W.changePlan(oil,-1)
    track:click()
    assert(not next(W.db.plan))
    form:Init(api.GetRecipeInfo(oil))
    notify()
    down(track,"LeftButton")
    showPreview(frost,false)
    advance(.1)
    track:click()
    assert(not next(W.db.plan),"a changed selection must cancel the press")
    track:click()
    assert(W.db.plan[frost]==1 and not W.db.plan[oil] and W.db.tracker.enabled)
    assert(not W.learned(W.byID[frost]),"planning must not teach the recipe")
    form:Init(api.GetRecipeInfo(fire))
    advance(.1)
    assert(track:GetText()=="Remove from plan","hidden native form replaced the visible preview")
    track:click()
    assert(not next(W.db.plan))
    showPreview(oil,true)
    advance(.1)
    track:click()
    assert(W.db.plan[oil]==1 and not W.db.plan[fire],"learned fallback preview")
    track:click()
    for _,id in ipairs({9900001,2963}) do
        showPreview(id,false)
        advance(.1)
        assert(not track:IsVisible(),"unsupported or foreign preview fell through to the native form")
    end
    preview:Hide()
    preview.frRecipeInfo,preview.frLearned=nil,nil
    nativeReady=false
    notify()
    assert(not track:IsVisible(),"native selection and transaction disagree")
    nativeReady=true
    notify()
    track:click()
    assert(W.db.plan[fire]==1 and not W.db.plan[oil],"use the actual native selection")
    track:click()
    down(track,"LeftButton")
    showPreview(frost,false)
    track:click() -- Release before the deferred redraw.
    advance(.1)
    assert(not next(W.db.plan),"recheck the live selection even before the timer fires")
    fr.navigation.pending={id=oil}
    notify()
    assert(not track:IsVisible(),"navigation in progress")
    fr.navigation.pending=nil
    fr.pendingRecipeDetails=page
    notify()
    assert(not track:IsVisible(),"deferred recipe details")
    fr.pendingRecipeDetails=nil
    notify()
    assert(track:IsVisible())
    fr.GatheringPanel.Show(page,{itemID=13463})
    advance(.1)
    assert(not track:IsVisible(),"gathering detail")
    fr.GatheringPanel.Hide(page)
    advance(.1)
    assert(track:IsVisible())
    linked=true
    notify()
    assert(not track:IsVisible(),"other player's profession")
    linked=false
    notify()
    assert(track:IsVisible())
    gamepad=true
    send("INPUT_DEVICE_INTERFACE_TRANSITION")
    advance(.1)
    assert(not track:IsVisible(),"gamepad mode")
    gamepad=false
    send("INPUT_DEVICE_INTERFACE_TRANSITION")
    advance(.1)
    assert(track:IsVisible() and workshop:IsVisible())
    for _,child in ipairs(page.children) do
        assert(child==track or (child.kind~="Button" and child.kind~="label"),"extra profession control")
    end
    assert(not list.SearchBox:GetScript("OnTextChanged") and not W.professionCatalog)
    assert(#unexpected==0,"unexpected integrations: "..table.concat(unexpected,", "))
    assert(not next(W.db.plan) and not W.frame)
end

for _,version in ipairs({"2.12.5","2.13.0","2.14.0","2.15.0","2.15.1","2.15.2","2.15.3",
        "2.15.4","2.15.5","2.15.6","2.15.12"}) do
    exercise(version,false)
    exercise(version,true)
end
exercise("2.14.1",false,true)
exercise("2.16.0",true,true)
exercise("2.15.12",false,true,function(fr) fr.NativeRecipeSelected=nil end)
exercise("2.15.12",true,true,function(fr) fr.GatheringPanel=true end)
print("Passed profession companion load order, visible selection, click and integration checks.")

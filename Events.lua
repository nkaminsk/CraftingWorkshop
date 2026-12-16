local addon, W = ...
local events = CreateFrame("Frame")
local pending = {}
local function later(key, delay, callback)
    if pending[key] then return end
    pending[key] = true
    C_Timer.After(delay, function()
        pending[key] = nil
        callback()
    end)
end

-- Forever's overview lives on ProfessionsFrame and can open without a
-- TRADE_SKILL_SHOW. Attach when either addon finishes loading last.
local professionShortcut
local function attachProfession()
    if not ProfessionsFrame or InCombatLockdown() then return end
    if professionShortcut then W.attachProfessionButtons(professionShortcut) return end
    professionShortcut=CreateFrame("Button",nil,ProfessionsFrame,"UIPanelButtonTemplate")
    professionShortcut:SetSize(105,24)
    -- Center the pair as one group. Keep this anchor stable when Track
    -- hides and leave the bottom-right corner free for ProfPlanner.
    professionShortcut:SetPoint("TOP",ProfessionsFrame,"BOTTOM",84,-4)
    professionShortcut:SetText("Workshop")
    professionShortcut:SetScript("OnClick",function()
        if W.frame and W.frame:IsShown() then W.frame:Hide() else W.show(W.activeJob) end
    end)
    W.attachProfessionButtons(professionShortcut)
end

local function auctioneerType()
    return Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Auctioneer
end

local schematicsRead
local pendingPage

local function scanOpenJob(refreshAll)
    if not W.atProfession or InCombatLockdown() then return end
    attachProfession()
    local revision=W.skillRevision
    local result=W.scanProfession(schematicsRead)
    -- A complete scan and the end of combat both need one full redraw.
    -- External or pending lists otherwise only need selection updates.
    if refreshAll or revision~=W.skillRevision then W.refresh()
    else W.refreshProfessionControls(true) end
    if result=="loading" and W.jobRetries>0 then
        W.jobRetries = W.jobRetries-1
        later("profession",0.5,scanOpenJob)
    end
end

-- Forever can show an already selected crafting page without casting the
-- profession spell again. Confirm a visible local page after layout settles.
function W.observeProfession()
    if W.atProfession or pendingPage or not ProfessionsFrame or InCombatLockdown() then return end
    local page=ProfessionsFrame.CraftingPage
    local list=page and page.RecipeList
    if not list or not list.ScrollBox or not list.ScrollBox:IsVisible() then return end
    local retries=4
    local function check()
        if pendingPage~=check then return end
        pendingPage=nil
        if W.atProfession or InCombatLockdown() or not list.ScrollBox:IsVisible()
            or ProfessionsFrame.CraftingPage~=page
            or (ProfessionsFrame.BookPage and ProfessionsFrame.BookPage:IsVisible()) then return end
        local base,state=W.localProfession()
        if state=="loading" and retries>0 then
            retries=retries-1
            pendingPage=check
            C_Timer.After(.5,check)
            return
        end
        if not base then return end
        for i=2,#W.jobs do
            if W.matchesProfession(base,W.jobs[i]) then
                schematicsRead={}
                W.atProfession,W.jobRetries=true,4
                scanOpenJob()
                return
            end
        end
    end
    pendingPage=check
    C_Timer.After(.2,check)
end

-- The tracker and profession list can outlive a scan even with the main
-- window closed. Share one deadline and refresh both from the same quotes.
local scheduledExpiry
function W.watchScanExpiry()
    local deadline=W.scanExpiry
    if not deadline or scheduledExpiry==deadline then return end
    scheduledExpiry=deadline
    C_Timer.After(math.max(1,deadline-W.now()),function()
        if scheduledExpiry~=deadline then return end
        scheduledExpiry=nil
        if (W.db.tracker.enabled and next(W.db.plan))
            or (W.professionCatalog and W.professionCatalog:IsVisible()) then
            W.expireQuotes()
            W.refresh()
        end
    end)
end

local function bagUpdate()
    for id in pairs(W.db.reserved) do W.reconcileReserved(id) end
    if (W.frame and W.frame:IsShown()) or W.db.tracker.enabled then W.refresh()
    elseif W.professionCatalog and W.professionCatalog:IsVisible() then W.refreshProfessionControls() end
end

local registeredAPI
local function auctionatorUpdates()
    local api = W.auctionatorAPI()
    if api and api ~= registeredAPI and type(api.RegisterForDBUpdate)=="function" then
        local ok, result = pcall(api.RegisterForDBUpdate,addon,function()
            if W.canUseAuctionator() then
                later("prices",0.5,function() W.invalidate() W.refresh() end)
            end
        end)
        if ok and result ~= false then registeredAPI = api end
    end
end

local function dispatch(_, event, arg)
    if event=="ADDON_LOADED" then
        if arg==addon then
            W.init()
            W.installScanObserver()
            attachProfession()
        elseif W.db and arg=="Blizzard_Professions" then
            attachProfession()
        elseif W.db and (arg=="ForeverRecipes" or arg=="AuctionMaster") then
            if arg=="ForeverRecipes" then W.preferRecipeSales() end
            attachProfession()
            W.refreshProfessionControls()
        elseif W.db and arg=="Blizzard_AuctionHouseUI" then
            W.installScanObserver()
            W.attachScan()
        elseif W.db and arg=="Auctionator" then
            auctionatorUpdates()
            W.attachScan()
            W.invalidate()
            W.refresh()
        end
        return
    end
    if not W.db then return end
    if W.pendingFaction and (event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD") then
        local side=UnitFactionGroup("player")
        if side=="Alliance" or side=="Horde" then W.init() end
    end
    if event=="PLAYER_LOGIN" then
        W.preferRecipeSales()
        W.refreshJobs()
        W.useMarket()
        attachProfession()
        W.observeProfession()
        W.installScanObserver()
        auctionatorUpdates()
        W.refreshTracker()
        later("known",0.5,function()
            if W.recheckKnown() then W.refresh() end
        end)
    elseif event=="INPUT_DEVICE_INTERFACE_TRANSITION" then
        W.refreshProfessionControls()
    elseif event=="UI_SCALE_CHANGED" or event=="DISPLAY_SIZE_CHANGED" then
        later("layout",0.1,function() W.layoutWindows(true) end)
    elseif event=="SKILL_LINES_CHANGED" then
        later("skills",0.5,function()
            W.recheckKnown()
            W.refreshJobs()
            W.refresh()
        end)
    elseif event=="PLAYER_ENTERING_WORLD" then
        attachProfession()
        W.observeProfession()
        later("bags",0.25,bagUpdate)
    elseif event=="ZONE_CHANGED_NEW_AREA" then
        if W.frame and W.frame:IsShown() and W.frame.selectedTab==3 then
            later("area",0.25,W.refresh)
        end
    elseif (event=="PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event=="PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
        and arg and Enum and Enum.PlayerInteractionType and arg==Enum.PlayerInteractionType.Banker then
        later("bags",0.25,bagUpdate)
    elseif event=="TRADE_SKILL_SHOW" then
        pendingPage=nil
        W.closeProfessionCatalog()
        schematicsRead={}
        W.atProfession, W.jobRetries = true, 4
        later("profession",0.2,scanOpenJob)
    elseif event=="TRADE_SKILL_CLOSE" then
        pendingPage=nil
        schematicsRead=nil
        W.atProfession, W.activeJob = nil, nil
        W.refresh()
    elseif event=="OPEN_RECIPE_RESPONSE" then
        if W.pendingRecipe and W.pendingRecipe.id==arg then W.followProfessionRecipe(arg) end
        W.recipeOpened(arg)
    elseif event=="TRADE_SKILL_LIST_UPDATE" or event=="TRADE_SKILL_DATA_SOURCE_CHANGED" then
        if event=="TRADE_SKILL_DATA_SOURCE_CHANGED" then
            W.closeProfessionCatalog()
            schematicsRead={}
            W.activeJob,W.jobRetries=nil,4
        end
        if W.atProfession then later("profession",0.3,scanOpenJob)
        else W.observeProfession() end
    elseif event=="NEW_RECIPE_LEARNED" then
        if W.byID[arg] then
            if schematicsRead then schematicsRead[arg]=nil end
            if W.atProfession then W.jobRetries=4 end
            W.recipeLearned(arg)
        end
        later("profession",0.2,scanOpenJob)
    elseif event=="AUCTION_HOUSE_SHOW"
        or (event=="PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and arg and arg==auctioneerType()) then
        W.auctionShown()
    elseif event=="AUCTION_HOUSE_CLOSED" or event=="AUCTION_HOUSE_DISABLED"
        or event=="PLAYER_LEAVING_WORLD"
        or (event=="PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and arg and arg==auctioneerType()) then
        W.auctionClosed()
    elseif event=="REPLICATE_ITEM_LIST_UPDATE" then W.receiveScan()
    elseif event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
        or event=="AUCTION_HOUSE_BROWSE_FAILURE" then W.receiveBrowse(event,arg)
    elseif event=="MERCHANT_SHOW" or event=="MERCHANT_UPDATE" then
        later("vendor",0.15,function()
            if MerchantFrame and MerchantFrame:IsShown() then W.scanVendor() end
        end)
    elseif event=="BAG_UPDATE_DELAYED" or event=="PLAYERBANKSLOTS_CHANGED" or event=="PLAYERBANKBAGSLOTS_CHANGED"
        or event=="BANKFRAME_OPENED" or event=="BANKFRAME_CLOSED" or event=="BAG_CONTAINER_UPDATE" then
        later("bags",0.25,bagUpdate)
    elseif event=="PLAYER_REGEN_DISABLED" then
        W.refresh()
    elseif event=="PLAYER_REGEN_ENABLED" then
        W.attachScan()
        if W.atProfession then scanOpenJob(true)
        else
            attachProfession()
            W.observeProfession()
            W.refresh()
        end
    end
end

events:SetScript("OnEvent",dispatch)
for _, name in ipairs({
    "ADDON_LOADED","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED",
    "ZONE_CHANGED_NEW_AREA",
    "TRADE_SKILL_SHOW","TRADE_SKILL_CLOSE","TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED","NEW_RECIPE_LEARNED","OPEN_RECIPE_RESPONSE","SKILL_LINES_CHANGED",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW","PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","AUCTION_HOUSE_DISABLED","REPLICATE_ITEM_LIST_UPDATE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED","AUCTION_HOUSE_BROWSE_RESULTS_ADDED","AUCTION_HOUSE_BROWSE_FAILURE",
    "MERCHANT_SHOW","MERCHANT_UPDATE","BAG_UPDATE_DELAYED",
    "UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED","INPUT_DEVICE_INTERFACE_TRANSITION",
}) do
    events:RegisterEvent(name)
end

-- The bank event set varies by branch. Keep ordinary bag events active
-- even on clients that do not implement a particular bank notification.
for _,name in ipairs({"PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED",
                     "BANKFRAME_OPENED","BANKFRAME_CLOSED","BAG_CONTAINER_UPDATE"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(name) then
        pcall(events.RegisterEvent,events,name)
    end
end

SLASH_CRAFTINGWORKSHOP1 = "/cwork"
SLASH_CRAFTINGWORKSHOP2 = "/craftingworkshop"
SlashCmdList.CRAFTINGWORKSHOP = function(input)
    input = input:match("^%s*(.-)%s*$")
    local command = input:lower()
    if command=="" then CraftingWorkshop_Toggle()
    elseif command=="plan" then W.show(nil,nil,2)
    elseif command=="steps" then W.openCraftOrder()
    elseif command=="gather" or command:match("^gather%s") then W.openGuide("All",input:match("^%S+%s*(.*)"))
    elseif command=="vendor" or command:match("^vendor%s") then W.openGuide("Vendors",input:match("^%S+%s*(.*)"))
    elseif command=="fishing" or command:match("^fishing%s") then W.openGuide("Fishing",input:match("^%S+%s*(.*)"))
    elseif command=="herbs" or command:match("^herbs%s") then W.openGuide("Herbalism",input:match("^%S+%s*(.*)"))
    elseif command=="skinning" or command:match("^skinning%s") then W.openGuide("Skinning",input:match("^%S+%s*(.*)"))
    elseif command=="track" then
        W.toggleTracker()
        W.note(W.db.tracker.enabled and "Plan tracker on. Manage items with /cwork items." or "Plan tracker hidden.")
    elseif command=="items" then W.openTrackerItems()
    elseif command=="scan" then
        W.attachScan()
        W.note(W.scanStatus())
    elseif command=="rows on" or command=="rows off" then
        W.db.professionRows=command=="rows on"
        if W.db.professionRows then W.closeProfessionCatalog() end
        W.refreshProfessionControls(true)
        W.note((ForeverRecipes or AuctionMaster) and "Your profession addon controls the list."
            or (W.db.professionRows and "Workshop profession list enabled." or "Blizzard profession list restored."))
    elseif command=="bagprices on" or command=="bagprices off" then
        W.db.bagPrices=command=="bagprices on"
        W.note("Bag reagent prices "..(W.db.bagPrices and "enabled." or "disabled."))
    elseif command=="foreverrecipes on" or command=="foreverrecipes off" then
        W.db.shareRecipes=command=="foreverrecipes on"
        W.note("Sharing faction scans with ForeverRecipes "..(W.db.shareRecipes and "enabled." or "disabled."))
    elseif command=="auctionator on" or command=="auctionator off" then
        W.db.useAuctionator = command=="auctionator on"
        W.attachScan()
        W.invalidate()
        W.refresh()
        W.note("Auctionator fallback "..(W.db.useAuctionator and "enabled for faction prices when available." or "disabled.").." "..W.scanStatus())
    elseif command=="reset" then
        W.show()
        W.frame:ClearAllPoints()
        W.frame:SetPoint("CENTER",0,15)
        W.resetTracker()
    elseif command=="help" then
        W.note("/cwork gather  ·  /cwork fishing [query]  ·  /cwork herbs [query]  ·  /cwork skinning [query]  ·  /cwork steps")
        W.note("/cwork [recipe or material]  ·  /cwork plan  ·  /cwork track  ·  /cwork items  ·  /cwork reset")
        W.note("/cwork vendor [query]  ·  /cwork scan  ·  /cwork bagprices on|off  ·  /cwork rows on|off")
        W.note("/cwork auctionator on|off  ·  /cwork foreverrecipes on|off")
    else W.show(nil,input) end
end

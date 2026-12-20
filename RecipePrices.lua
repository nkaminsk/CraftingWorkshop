local _,W=...

-- ForeverRecipes reads its fallback prices from an account-wide
-- snapshot and invalidates its own crafting metrics when the AH closes.
-- Keep the compatibility code here until a public provider API is available.
local function supportedVersion()
    local present,loaded=C_AddOns.IsAddOnLoaded("ForeverRecipes")
    -- Forever distinguishes loading from loaded. Some clients return
    -- only one flag, so only an explicit second false means pending.
    if present~=true or loaded==false then return false end
    -- Accept stable patches within 2.15. Recheck the selection hooks and
    -- saved price format before enabling a different release line.
    local version=C_AddOns.GetAddOnMetadata("ForeverRecipes","Version")
    if type(version)~="string" then return false end
    return version=="2.12.5" or version=="2.13.0" or version=="2.14.0"
        or version=="2.15.0" or version:match("^2%.15%.[1-9]%d*$")~=nil
end

function W.hasForeverRecipesBridge()
    if not C_AddOns then return false end
    local ok,supported=pcall(supportedVersion)
    return ok and supported==true
end

-- The companion inherits the account-wide Categories column only when a
-- profession has no choice of its own. Seed that default once and leave
-- explicit settings (including legacy ones) and row rendering to it.
function W.preferRecipeSales()
    if type(ForeverRecipes)~="table" or not W.hasForeverRecipesBridge() then return end
    if ForeverRecipesDB==nil then ForeverRecipesDB={} end
    local db=ForeverRecipesDB
    if type(db)~="table" or db.listValueMode~=nil or db.showListCraftCost~=nil
        or (db.professionSort~=nil and type(db.professionSort)~="table") then return end
    if db.listDisplay==nil then db.listDisplay={} end
    local display=db.listDisplay
    if type(display)~="table" then return end
    if display.categories==nil then display.categories={} end
    local categories=display.categories
    if type(categories)=="table" and categories.right==nil then categories.right="ahPrice" end
end

local function positive(n)
    return type(n)=="number" and n>0 and n<math.huge
end

local function validQuote(id,amount)
    return positive(id) and id==math.floor(id) and positive(amount)
end

local function ruleset()
    local rules=Enum and Enum.GameRule
    local active=C_GameRules and C_GameRules.IsGameRuleActive
    if rules and active then
        local pvp=rules.PvPRuleset and active(rules.PvPRuleset)
        local rp=rules.RPRuleset and active(rules.RPRuleset)
        if pvp then return rp and "RPPvP" or "PvP" end
        if rp then return "RP" end
        if rules.HardcoreRuleset and active(rules.HardcoreRuleset) then return "HC" end
    end
    return "PvE"
end

local function realmName()
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then return ruleset() end
    local realm=GetRealmName and GetRealmName()
    if realm and realm~="" then return realm end
    realm=GetNormalizedRealmName and GetNormalizedRealmName()
    if realm and realm~="" then return realm end
    local connected=GetAutoCompleteRealms and GetAutoCompleteRealms()
    if type(connected)=="table" then
        local first
        for _,name in ipairs(connected) do
            if not first or name<first then first=name end
        end
        if first then return first end
    end
    return ruleset()
end

local function destination(house)
    if W.db.shareRecipes==false or type(ForeverRecipes)~="table" or house~=UnitFactionGroup("player") then return end
    -- Mirror the companion's scanner availability. Never write a backup
    -- snapshot when ForeverRecipes has selected another price provider.
    if Auctionator~=nil or AuctionMaster~=nil or TSM_API~=nil
        or not W.hasForeverRecipesBridge() or C_AddOns.IsAddOnLoaded("TradeSkillMaster") then return end
    local region=(GetCurrentRegion and GetCurrentRegion()) or (GetCVar and GetCVar("portal"))
    if not positive(region) and not (type(region)=="string" and region~="") then return end
    local rate=GetAuctionHouseDepositRate and GetAuctionHouseDepositRate()
    if rate~=nil and rate~=0 and not positive(rate) then return end
    local market=type(rate)=="number" and tostring(rate) or "default"
    local now=time()
    if not positive(now) then return end
    return tostring(region)..":"..realmName()..":"..house,market,now
end

local snapshotFields={market=true,scannedAt=true,prices=true,older=true}

-- An invalid entry must not disappear simply because it also occurs in
-- this scan. Check all timestamps, including those for replaced items.
local function retainPrevious(previous,target,prices,older)
    if type(previous)~="table" or previous.market~=target.market or not positive(previous.scannedAt)
        or previous.scannedAt>=target.started or type(previous.prices)~="table" then return false end
    -- Leave a newer snapshot format intact, even on a patch release.
    for key in pairs(previous) do
        if not snapshotFields[key] then return false end
    end
    if previous.older~=nil then
        if type(previous.older)~="table" then return false end
        for id,seen in pairs(previous.older) do
            if not previous.prices[id] or not positive(seen) or seen>previous.scannedAt then return false end
        end
    end
    for id,price in pairs(previous.prices) do
        if not validQuote(id,price) then return false end
        if not prices[id] then
            prices[id]=price
            older[id]=previous.older and previous.older[id] or previous.scannedAt
        end
    end
    return true
end

-- Never update a shared table in place. The two addons handle missing
-- items, stack rounding, expiration and subsequent price checks differently.
local function publish(task)
    -- Auctions commits the completed manual scan before calling this hook.
    if task.shared or W.market.shared or W.market.prices~=task.prices or not next(task.prices) then return end
    local target=task.recipeTarget
    local key,market,now=destination(task.house)
    if not key or key~=target.key or market~=target.market or not positive(target.started)
        or now<target.started or now-target.started>=86400 then return end
    local db=ForeverRecipesDB
    if db~=nil and type(db)~="table" then return end
    db=db or {}
    local records=db.auctionPrices
    if records~=nil and type(records)~="table" then return end
    records=records or {}
    local previous=records[key]
    local prices,older={},{}
    for id,price in pairs(task.prices) do
        if not validQuote(id,price) then return end
        prices[id]=math.ceil(price)
    end
    if previous~=nil and not retainPrevious(previous,target,prices,older) then return end
    records[key]={prices=prices,market=market,scannedAt=target.started,older=next(older) and older or nil}
    if not db.auctionPrices then db.auctionPrices=records end
    if not ForeverRecipesDB then ForeverRecipesDB=db end
    return true
end

function W.prepareRecipePrices(task)
    task.recipeTarget=nil
    if task.shared or (task.house~="Alliance" and task.house~="Horde") then return end
    local ok,key,market,started=pcall(destination,task.house)
    if ok and key then task.recipeTarget={key=key,market=market,started=started} end
end

function W.shareRecipePrices(task)
    if not task.recipeTarget then return "" end
    local ok,updated=pcall(publish,task)
    if ok and updated then return " Shared with ForeverRecipes. Close the Auction House to refresh prices." end
    return " ForeverRecipes prices unchanged."
end

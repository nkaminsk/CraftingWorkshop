-- Exercise the real slash commands, profession events and plan across pairs
-- of primary skills. Slot handles are not skill line IDs or array indexes.
local checks=0
local function eq(value,expected,why)
    assert(value==expected,why.." (got "..tostring(value)..", expected "..tostring(expected)..")")
    checks=checks+1
end
local function click(name) find(name,"Button"):click() end
local function visible(name,kind) return (pcall(find,name,kind or "Button")) end
local function changeSkills()
    send("SKILL_LINES_CHANGED")
    advance(.6)
end
local function character(first,second)
    local skills={[5]=first,[9]=second}
    CraftingWorkshopDB=nil
    function GetProfessions() return 5,9,nil,nil,nil,skills[13] and 13 end
    function GetProfessionInfo(index)
        return "Localized",100000+skills[index],150,225,0,0,skills[index]
    end
    local W=dofile("tests/client.lua")
    local base,ids,learned
    function C_TradeSkillUI.GetBaseProfessionInfo() return {professionID=base,professionName="Localized"} end
    function C_TradeSkillUI.GetAllRecipeIDs() return ids end
    function C_TradeSkillUI.GetRecipeInfo(id) return {recipeID=id,learned=learned[id]} end
    local function scan(line,recipes,known)
        base,ids,learned=line,recipes,known
        send(W.atProfession and "TRADE_SKILL_DATA_SOURCE_CHANGED" or "TRADE_SKILL_SHOW")
        advance(.6)
    end
    return W,skills,scan,SlashCmdList.CRAFTINGWORKSHOP
end

-- The second profession supplies a material for the first. Scanning either
-- one must leave the other profession and both final goals intact.
local pants,robe,silk,linen=7147,7623,3839,2963
local W,skills,scan,command=character(197,165)
command("")
eq(W.frame.selectedTab,1,"two crafting professions start on Opportunities")
eq(W.db.job,W.myJobs,"both crafting professions selected")
eq(W.jobOptions[2],"Leatherworking","owned professions first")
eq(W.jobOptions[3],"Tailoring","other owned profession second")
eq(W.status(W.byID[pants]),"Unchecked","unknown before scan")
scan(165,{pants,3780},{[pants]=true,[3780]=false})
eq(W.status(W.byID[3780]),"Unlearned","explicitly unlearned recipe in first profession")
eq(W.status(W.byID[silk]),"Unchecked","second profession has not been scanned")
scan(197,{robe,silk,linen},{[robe]=true,[silk]=true,[linen]=true})
eq(W.activeJob,"Tailoring","native profession switched without closing")
eq(W.status(W.byID[pants]),"Learned","second scan retained first profession")
W.frame:Hide()
click("Workshop")
eq(W.db.job,"Tailoring","profession shortcut opens the current skill")
local picker=find("Tailoring","DropdownButton")
picker.options[W.myJobs]()
find("All recipes","DropdownButton").options.Learned()
eq(#W.list("","name",true),4,"combined learned recipes")
picker.options.Leatherworking()
eq(#W.list("","name",true),1,"only the leatherworker's learned recipe")
changeSkills()
eq(W.db.job,"Leatherworking","a skill-up keeps the chosen profession")
eq(W.db.filter,"Learned","a skill-up keeps the recipe filter")
command("Guardian Pants")
click("Add to plan")
click("Add to plan")
command("Brown Linen Robe")
click("Add to plan")
bags[4234],bags[4306],bags[2589]=9,3,2
command("steps")
click("Make my own")
local queue,shopping,_,_,_,steps=W.plan()
local needs={}
for _,row in ipairs(shopping) do needs[row.item]=row.count end
eq(#queue,2,"separate finished recipes in one plan")
eq(#steps,2,"both bolt recipes queued as intermediates")
local order=W.createCraftOrder(UIParent)
order:draw(queue,steps,shopping)
eq(order.list.data[3].recipe.job,"Tailoring","finish tailoring before changing professions")
eq(order.list.data[4].recipe.job,"Leatherworking","one switch to finish the leatherworking goal")
eq(queue[1].id,pants,"display grouping does not reorder the priced queue")
order:Hide()
eq(needs[4306],13,"four silk bolts for two pairs of pants less carried cloth")
eq(needs[2589],4,"three linen bolts for one robe less carried cloth")
eq(needs[4234],15,"leather demand survives the profession switch")
scan(197,{robe,silk,linen},{[robe]=true,[silk]=false,[linen]=true})
eq(W.status(W.byID[silk]),"Unlearned","rescan updates the changed recipe")
eq(#select(6,W.plan()),1,"unlearned subcraft no longer expanded")
eq(W.db.plan[pants],2,"first profession's plan survives a rescan")
eq(W.db.plan[robe],1,"second profession's plan survives a rescan")

-- A profession switch can deliver the new base and the previous list
-- together. Skill line identity must work even with a localized name.
scan(197,{pants},{[pants]=false})
eq(W.status(W.byID[pants]),"Learned","ignore mismatched localized profession response")
eq(W.activeJob,nil,"wait for a consistent profession and recipe list")
scan(197,{robe,silk,linen},{[robe]=true,[silk]=true,[linen]=true})
send("TRADE_SKILL_CLOSE")
W.saveCheck(4306,{30,100})
W.saveCheck(4305,{500,100})
eq(W.cost(4305).price,120,"Tailoring supplies cheaper silk bolts")
eq(W.evaluate(W.byID[pants]).inputs[4305].price,120,"cached pants quote uses Tailoring")
-- The spell book can be unavailable. The live slots still disallow crafts.
skills[5]=182
changeSkills()
eq(W.defaultJob,"Leatherworking","one crafting profession left")
eq(W.learned(W.byID[silk]),false,"dropped Tailoring cannot supply the plan")
eq(W.cost(4305).price,500,"dropped job invalidates cached material costs")
eq(W.evaluate(W.byID[pants]).inputs[4305].price,500,"recipe quote follows the new profession set")
eq(#select(6,W.plan()),0,"no hidden subcrafts from the old profession")
eq(W.db.plan[robe],1,"keep the old goal for review")
scan(165,{pants},{[pants]=true})
skills[9]=393
changeSkills()
eq(W.visibleJob("Leatherworking"),false,"an old active window cannot override skill removal")
eq(not W.guideJobs.Leatherworking,true,"dropped profession does not lend Gathering its recipes")

-- Two gathering primaries should open the combined guide, including when
-- one of them is Mining, which also supplies the smelting recipes.
local names={[182]="Herbalism",[186]="Mining",[393]="Skinning"}
for _,pair in ipairs({{182,393,186},{186,182,393},{393,186,182}}) do
    local W,skills,scan,command=character(pair[1],pair[2])
    local first,second,absent=names[pair[1]],names[pair[2]],names[pair[3]]
    local miner=first=="Mining" or second=="Mining"
    local default=miner and "Mining" or "All professions"
    -- Old skill-line data may linger after a swap. The two primary slots
    -- must win over this fallback when choosing the default filters.
    function C_TradeSkillUI.GetProfessionInfoBySkillLineID(line)
        if line==pair[3] then return {skillLevel=150} end
    end
    command("")
    eq(W.frame.selectedTab,3,first.." and "..second.." start on Gathering")
    eq(W.defaultJob,default,"crafting picker reflects actual professions")
    eq(visible(first),true,"first gathering filter present")
    eq(visible(second),true,"second gathering filter present")
    eq(visible(absent),false,"untrained method hidden")
    eq(visible("Fishing"),false,"untrained secondary hidden")
    if not miner then
        local guide=W.createFieldGuide(UIParent)
        guide:selectMethod("Skinning","Heavy Leather")
        eq(guide.relatedTitle:GetText(),"Also in these zones","gatherers can find a second resource")
        local related=guide.recipes.rows[1]
        local other=related.entry.material
        eq(other.method,"Herbalism","the suggestion comes from the other learned skill")
        local maps={}
        for _,src in ipairs(guide.zones.data) do maps[src.title]=true end
        eq(maps[related.entry.zone],true,"both sources share a reported zone")
        related:click()
        eq(guide.selected,other.item,"click a related material to see its own locations")
        eq(guide.search:GetText(),"","old search does not hide the linked item")
        eq(guide.method,"Herbalism","the other skill is selected")
        guide:Hide()
    end
    click(second)
    eq(W.portraitJob,second,"second gathering filter selected")
    changeSkills()
    eq(W.portraitJob,second,"skill-up keeps the gathering filter")
    click(first)
    eq(W.portraitJob,first,"switch back to the first gathering method")
    click("All")
    click("Browse all")
    eq(visible(absent),true,"reference includes the other gathering skill")
    click("My skills")
    eq(visible(absent),false,"return to the two learned skills")
    CraftingWorkshopFrameTab1:click()
    eq(W.db.job,default,"Opportunities still uses the correct dropdown")
    W.frame:Hide()
    if miner then
        scan(186,{2657},{[2657]=true})
        command("Smelt Copper")
        eq(W.frame.selectedTab,1,"explicit search opens Opportunities")
        click("Add to plan")
        command("gather")
        eq(materialButton(2770).entry.target.missing,1,"ore gathering follows the smelting plan")
        eq(W.portraitJob,"Mining","needed ore selected first")
    else
        command("Guardian Pants")
        eq(visible("Guardian Pants","label"),true,"gather-only character can browse recipes")
        click("Add to plan")
        eq(W.db.plan[pants],1,"a gatherer can collect materials for a catalog recipe")
        eq(W.batchAction({recipe=W.byID[pants],times=1,final=true}).kind,"blocked","planning grants no crafting rights")
    end
    command("plan")
    eq(W.frame.selectedTab,2,"explicit plan navigation wins")
    W.frame:Hide()
    command("")
    eq(W.frame.selectedTab,3,"fresh reopen restores Gathering")
    command("fishing Firefin")
    eq(W.portraitJob,"Fishing","explicit lookup opens the untrained reference")
    W.frame:Hide()
    command("")
    eq(visible("Fishing"),false,"fresh open exits reference mode")
    eq(visible("","EditBox"),true,"fresh open removes the old query")
    skills[13]=356
    changeSkills()
    eq(visible("Fishing"),true,"secondary fishing beyond empty slots is added")
    eq(visible(second),true,"second primary skill retained with fishing")
end
local alchemist,slots,_,open=character(171,182)
slots[13]=356
open("")
eq(alchemist.frame.selectedTab,1,"secondary Fishing does not displace Alchemy")
open("gather")
eq(visible("Fishing") and visible("Herbalism"),true,"both gathering filters remain available")
print("Passed "..checks.." dual profession checks across scans, filters, Gathering and mixed plans.")

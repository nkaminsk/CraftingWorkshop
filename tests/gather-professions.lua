-- The profession index fits without scrolling. Each selection shows a
-- distinct set of item IDs, even where several recipes share an input.
local W=dofile("tests/client.lua")
W.guideJobs={Alchemy=true}
W.gatheringSkills={Herbalism=true}
local g=W.createFieldGuide(UIParent)
local function press(button)
    local down=button:GetScript("OnMouseDown")
    if down then down(button,"LeftButton") end
    button:click()
end
local function choose(menu,name)
    assert(menu.options[name],name)()
    menu:GenerateMenu()
    assert(menu:GetText()==name)
end
local function index()
    assert(g.category.text=="All professions" and g.indexShown and not g.selected)
    assert(g.reagentCount==519 and #g.items.data==12 and not g.items.slider:IsVisible())
    assert(not g.track:IsVisible() and not g.fold:IsVisible() and not g.needLabel:IsVisible())
    assert(not g.items.rows[1].iconButton:IsVisible())
end
g:draw()
assert(g.order=="Plan needs first")
choose(g.sort,"Profession")
index()
local jobs=g.items.data
assert(jobs[1].name=="Alchemy" and jobs[1].learned and jobs[1].count==82)
assert(jobs[2].name=="Herbalism" and jobs[2].learned and jobs[2].count==36)
assert(not jobs[3].learned)
press(g.items.rows[1])
assert(g.category.text=="Alchemy" and g.fold:IsVisible() and g.needLabel:IsVisible())
assert(g.browse.text=="All professions")
local last,drop=0
for _,row in ipairs(g.items.rows) do
    local entry=row.entry
    if entry and entry.key=="Alchemy/Creature drops" then drop=row end
end
for _,entry in ipairs(g.items.data) do
    local band=tonumber(entry.name:match("^Herbs  ·  Skill (%d+)"))
    if band then assert(band>last) last=band end
end
assert(last==225 and drop and drop.entry.collapsed)
press(drop)
assert(not drop.entry.collapsed)
local heart=10286
local function checkHeart(count)
    assert(g.selected==heart and #g.items.data==1 and #g.zones.data==6)
    assert(#g.recipes.data==count and not g.fold:IsVisible())
    for _,use in ipairs(g.recipes.data) do
        assert(g.filter=="All professions" or use.recipe.job==g.filter)
    end
end
g.search:SetText("Heart of the Wild")
checkHeart(2)
press(g.track)
choose(g.category,"Engineering")
checkHeart(1)
bags[heart]=4
g:draw()
checkHeart(1)
assert(g.track.text=="Remove from tracker" and g.items.rows[1].bags.text=="4")
choose(g.sort,"Highest price")
assert(g.filter=="Engineering")
checkHeart(1)
choose(g.sort,"Profession")
choose(g.category,"Tailoring")
checkHeart(3)
press(g.browse)
checkHeart(6)
g.search:SetText("")
index()
press(g.items.rows[1])
assert(not drop.entry.collapsed,"remember the expanded Alchemy group")
local indexed=g.materials
local seen={}
for _,job in ipairs(jobs) do
    choose(g.category,job.name)
    assert(g.fold:IsVisible())
    if g.collapseAll then press(g.fold) end
    assert(not g.selected and g.fold.text=="Expand all")
    press(g.fold)
    local n,ids,makers=0,{},0
    for _,row in ipairs(g.items.data) do
        if row.category then
            if row.name:find("^Crafted  ·") then makers=makers+1 end
        else
            assert(row.jobs[job.name] or row.method==job.name)
            assert(not ids[row.item])
            n=n+1
            ids[row.item],seen[row.item]=true,true
        end
    end
    assert(n==job.count and g.materials==indexed,job.name)
    if job.name=="Engineering" then assert(makers>=3) end
    if job.name=="Mining" then assert(ids[2770] and ids[2771],"include ore without duplicates") end
    if job.name=="Enchanting" then assert(ids[13180],"include enchant-only inputs") end
end
for id in pairs(W.byReagent) do assert(seen[id],W.itemName(id)) end
g.vendors:click()
assert(not g.sort.options.Profession and g.sort.options["Name A-Z"])
g.vendors:click()
index()
-- An explicit slash-command lookup takes precedence for this view only.
g:selectMethod("Fishing","Firefin Snapper")
assert(g.selected==6359 and g.order=="Plan needs first" and W.db.gatherOrder=="Profession")
g:selectMethod("All")
index()
W.guideJobs={Engineering=true,Mining=true}
W.gatheringSkills={Mining=true}
g:draw()
index()
assert(g.items.data[1].name=="Engineering" and g.items.data[2].name=="Mining")
local restored=W.createFieldGuide(UIParent)
restored:draw()
assert(restored.order=="Profession" and restored.indexShown)
choose(g.sort,"Highest price")
assert(g.filter=="All materials" and not g.indexShown and not g.fold:IsVisible())
choose(g.sort,"Profession")
choose(g.category,"Mining")
choose(g.sort,"Name A-Z")
assert(g.filter=="Mining" and #g.items.data==48)
choose(g.sort,"Profession")
choose(g.category,"Fishing")
choose(g.sort,"Highest price")
assert(g.method=="Fishing" and #g.items.data==26)
print("Passed profession index, compact source groups, shared items, search, saved sorts and vendor switching.")

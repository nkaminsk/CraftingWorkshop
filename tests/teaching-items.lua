local W=dofile("tests/client.lua")
W.db.studied.Blacksmithing=true
W.db.studied.Alchemy=true
C_Map.GetMapInfo=function(id) return {name=W.zoneNames[id]} end
for _,case in ipairs({{11456,"Goblin Engineering",12715},{11454,"Gnomish Engineering",12895}}) do
    local r=W.byID[case[1]]
    W.db.sources[r.id]="Vendor"
    assert(W.source(r):find(case[2]) and not W.boundScroll(r.scroll),r.name)
    W.show(nil,tostring(r.item))
    local right=find("Add to plan","Button").parent
    assert(W.db.selected==r.id)
    right.source.parent:click()
    find(W.byID[case[3]].name,"label").parent:click()
    assert(W.db.selected==case[3] and W.db.job=="Engineering","open the recipe for the teaching item")
end
print("Passed engineering plans and recipe navigation across professions.")

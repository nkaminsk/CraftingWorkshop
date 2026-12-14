-- Recycled rows must lose stale odds and colors at 300 or on changing skill.
local rank=155
function GetProfessions() return 1 end
function GetProfessionInfo() return "Alchemy",0,rank,300,0,0,171 end
local W=dofile("tests/ui-sample.lua").W
local edit=find("","EditBox")
edit:SetText("Fire Oil")
local function oilRow()
    local pane=find("Collapse all","Button"):GetParent()
    for _,list in ipairs(pane.children) do
        for _,row in ipairs(list.rows or {}) do
            if row.entry and row.entry.recipe==W.byID[7837] then return row end
        end
    end
    error("Missing Fire Oil")
end
local row=oilRow()
assert(row.height<=25 and #row.parent.rows>=11,"compact one-line list")
assert(row.title.text=="|cffffff00Fire Oil|r" and row.skill.text:find("~75%%"))
assert(find("Skill up","label"):IsVisible())
row:click()
assert(W.db.selected==7837)
rank=160
send("SKILL_LINES_CHANGED")
advance(.6)
assert(oilRow().skill.text:find("~50%%") and oilRow().title.text=="|cff40d940Fire Oil|r")
rank=300
send("SKILL_LINES_CHANGED")
advance(.6)
assert(not pcall(find,"Skill up","label"))
assert(oilRow().title.text=="Fire Oil" and not oilRow().skill:IsVisible())
find("Flat list","Button"):click()
assert(not W.db.byCategory)
W.init()
assert(W.db.byCategory==false)
print("Compact recipe names and skill-up cells follow rank changes through 300.")

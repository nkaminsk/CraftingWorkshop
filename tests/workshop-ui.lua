local sample=dofile("tests/ui-sample.lua")
local W=sample.W
local function click(name) find(name,"Button"):click() end
local function selectedButton(id) return find(W.byID[id].name,"label").parent end
local list=selectedButton(17574).parent
assert(list.up.template=="UIPanelScrollUpButtonTemplate" and list.down.template=="UIPanelScrollDownButtonTemplate")
assert(W.db.byCategory and find("Flat list","Button"),"categories by default")
click("Collapse all")
assert(list.rows[1].entry.category and not list.rows[1].iconButton:IsVisible())
assert(#list.data==11 and list.rows[1].entry.collapsed)
local last=list.rows[#list.data]
local key=last.entry.key
last:click()
assert(list.offset>0 and not W.db.closedCategories[key],"show a child when expanding the bottom group")
local found=false
for _,row in ipairs(list.rows) do if row.entry and row.entry.recipe then found=true end end
assert(found)
click("Collapse all")
local edit=find("","EditBox")
edit:SetText("Greater Fire Protection Potion")
local row=selectedButton(17574)
assert(row.entry.recipe.id==17574 and row.iconButton:IsVisible())
row.iconButton.scripts.OnEnter(row.iconButton)
assert(GameTooltip:IsShown())
edit:SetText("")
assert(not row.iconButton:IsVisible() and not GameTooltip:IsShown(),"headers clear recycled tooltips")
assert(list.rows[1].entry.collapsed,"search expansion is temporary")
click("Expand all")
assert(list.rows[2].entry.recipe and list.rows[2].iconButton:IsVisible())
click("Collapse all")
W.openGuide("Herbalism","Dreamfoil")
local guideRow=selectedButton(17574)
assert(guideRow.ask.text==W.money(32000))
guideRow:click()
assert(W.db.selected==17574 and selectedButton(17574).selection:IsVisible(),"jump opens the right branch")
click("Flat list")
assert(not W.db.byCategory and selectedButton(17574).selection:IsVisible())
W.setTab(2)
for _,mode in ipairs({"Tracker items","Craft order","Shopping list"}) do
    click(mode)
    click("Turn tracker on")
    assert(W.db.tracker.enabled and W.trackerFrame:IsVisible())
    click("Turn tracker off")
    assert(not W.db.tracker.enabled and not W.trackerFrame:IsVisible())
end
local guide=W.createFieldGuide(UIParent)
W.db.plan={[17574]=1}
W.saveBrowseSnapshot({[13457]=9876},1)
guide:selectMethod("Herbalism","Dreamfoil")
assert(guide.selected==13463 and guide.recipes.rows[1].ask.text==W.money(9876))
advance(86401)
guide:draw()
assert(guide.recipes.rows[1].ask.text==W.money(9876) and guide.relatedHint.text:find("over 24h",1,true))
assert(W.price(13457)==nil,"a historical price cannot revive an expired estimate")
W.saveBrowseSnapshot({[13463]=80},1)
guide:draw()
assert(guide.recipes.rows[1].ask.text==W.money(nil),"missing scan result is a dash")
W.db.plan={[2660]=1}
guide:selectMethod("Mining","Rough Stone")
assert(guide.selected==2835 and guide.recipes.rows[1].entry.recipe.id==2660,"queued recipes outside learned professions remain linked")
print("Verified tree controls, page textures, tracker controls, recipe prices and out-of-skill planning.")

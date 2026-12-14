-- A real slider can fire OnValueChanged when the bounds shrink. Exercise
-- page buttons, wheel, drag, filtering and category changes on the same pane.
local sample=dofile("tests/ui-sample.lua")
local W=sample.W
local function check(list)
    local bar=assert(list.slider,"long lists need a drag handle")
    assert(bar:IsVisible() and bar.orientation=="VERTICAL")
    local n=#list.rows
    local limit=#list.data-n
    local function at(offset)
        assert(list.offset==offset and bar:GetValue()==offset)
        assert(list.rows[1].entry==list.data[offset+1] and list.rows[n].entry==list.data[offset+n])
        assert(list.up.enabled==(offset>0) and list.down.enabled==(offset<limit))
    end
    local first,last=bar:GetMinMaxValues()
    assert(first==0 and last==limit and limit>n)
    local selected=W.db.selected
    bar:SetValue(0)
    at(0)
    list.down:click()
    at(n)
    list:GetScript("OnMouseWheel")(list,-1)
    at(n+1)
    local middle=math.floor(limit/2)
    bar:SetValue(middle)
    at(middle)
    bar:SetValue(limit)
    at(limit)
    assert(W.db.selected==selected,"dragging cannot select a recipe")
    list.up:click()
    at(limit-n)
    bar:SetValue(limit)
    return bar
end
local list=find("Greater Fire Protection Potion","label").parent.parent
local slider=check(list)
local edit=find("","EditBox")
edit:SetText("Greater Fire Protection Potion")
assert(not slider:IsVisible() and list.offset==0)
edit:SetText("")
assert(slider:IsVisible() and slider:GetValue()==0)
slider:SetValue(42)
find("Collapse all","Button"):click()
assert(not slider:IsVisible() and list.offset==0)
find("Expand all","Button"):click()
assert(slider:GetValue()==0 and slider:IsVisible())
W.openGuide("Herbalism","")
local guide=W.createFieldGuide(UIParent)
guide:selectMethod("Herbalism","")
local items=guide.items
local choice=guide.selected
local handle=check(items)
assert(guide.selected==choice,"dragging cannot change the material")
guide.search:SetText("Dreamfoil")
assert(not handle:IsVisible() and items.offset==0)
guide.search:SetText("")
assert(handle:IsVisible() and handle:GetValue()==0)

-- Clamp a programmatic jump into a smaller dataset without redrawing it twice.
local paints=0
local pane=W.ui.list(UIParent,0,0,240,6,22,function() end,function() paints=paints+1 end)
pane:set(list.data)
pane.slider:SetValue(20)
paints=0
pane:set({1,2,3,4,5,6,7})
assert(pane.offset==1 and pane.slider:GetValue()==1 and paints==6)
pane:set({})
assert(not pane.slider:IsVisible())
print("Passed drag, wheel, page, category and filter synchronization checks.")

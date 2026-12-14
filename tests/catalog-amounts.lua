-- Check the bundled amounts before any profession has opened. This is the
-- fallback for an unlearned recipe or a character without the skill.
local W=dofile("tests/client.lua")
local function ingredients(id,expected)
    local recipe=assert(W.byID[id])
    for _,mat in ipairs(recipe.mats) do
        assert(expected[mat[1]]==mat[2],recipe.name.." / "..W.itemName(mat[1]))
        expected[mat[1]]=nil
    end
    assert(not next(expected),"missing material in "..recipe.name)
end

-- SpellReagents push 114992 reduced herb counts and switched some vials.
ingredients(1250790,{[8839]=2,[8836]=1,[8925]=1})
ingredients(1250787,{[13463]=3,[13464]=2,[8925]=1})
ingredients(1251734,{[13463]=2,[13465]=1,[8925]=1})
ingredients(17553,{[8838]=1,[8839]=1,[8925]=1})
ingredients(17635,{[8846]=20,[13423]=6,[13468]=1,[8925]=1})
-- Flask of Petrification was outside the four flask adjustments.
ingredients(17634,{[13423]=30,[13465]=10,[13468]=1,[8925]=1})

-- Push 114720 also removed reagents entirely, including Runecloth Bag dyes.
ingredients(18405,{[14048]=5,[8170]=2,[14341]=1})
ingredients(1252308,{[3575]=6,[3486]=2,[13926]=1})
ingredients(1255111,{[2319]=8,[4231]=4,[249409]=1})
ingredients(1308183,{[5507]=1,[4389]=1,[4339]=2})
ingredients(1249064,{[11178]=4,[11177]=2,[11291]=4,[11175]=6,[11176]=8,[249409]=2,[249430]=2})

-- Planning three Greater Mageblood Elixirs multiplies each slot once.
-- Count the herbs already gathered before calculating what to buy.
bags[8839]=1
local _,shopping,_,_,goals=W.plan(true,{[1250790]=3})
local need={[8839]=5,[8836]=3,[8925]=3}
assert(#shopping==3 and #goals==3)
for _,item in ipairs(shopping) do assert(item.count==need[item.item]) end
for _,item in ipairs(goals) do
    assert(item.goal==need[item.item]+(bags[item.item] or 0) and item.missing==need[item.item])
end
print("Passed bundled hotfix checks across six professions and Greater Mageblood Elixir shopping and tracker totals.")

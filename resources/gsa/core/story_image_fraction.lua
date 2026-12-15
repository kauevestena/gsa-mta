-- Original HIST-01 reviewed-image fraction only; not loaded by the MTA resource.
-- The caller provides an already protected ID list and trusted capture validity.
local F = {}

function F.evaluate(snapshot, recipe)
    assert(recipe == 'keep-all' or recipe == 'prune-rejected', 'unknown image-review recipe')
    local seen, all, valid = {}, {}, {}
    for _, id in ipairs(snapshot.photo_ids) do
        if not seen[id] then
            local verdict = snapshot.validity_by_photo_id[id]
            assert(type(id) == 'string' and #id > 0 and type(verdict) == 'boolean', 'invalid protected photo metadata')
            seen[id] = true
            all[#all+1] = id
            if verdict then valid[#valid+1] = id end
        end
    end
    -- Even explicit pruning keeps the rejected records when no valid photo exists.
    local selected = recipe == 'prune-rejected' and #valid > 0 and valid or all
    table.sort(selected)
    local result = {recipe = recipe, selected_photo_ids = selected, valid_photo_count = #valid}
    if #selected > 0 then
        local fraction = #valid / #selected
        result.valid_image_fraction = fraction
        result.fraction_passed = fraction + 1e-12 >= 0.80
    end
    return result
end

return F

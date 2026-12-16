-- Private, stateless Inspector Bia exercise; no campaign or Office receipts.
local R = GSA.rain_recipe
-- A–G from the pinned synthetic corridor. North and Up are zero throughout.
local protected = {
    {id='A', position_enu_m={0.05,0,0}, intensity=0.699999988079071},
    {id='B', position_enu_m={-0.15,0,0}, intensity=0.15000000596046448},
    {id='C', position_enu_m={-0.35,0,0}, intensity=0.15000000596046448},
    {id='D', position_enu_m={1,0,0}, intensity=0.699999988079071},
    {id='E', position_enu_m={1.2,0,0}, intensity=0.699999988079071},
    {id='F', position_enu_m={1.4,0,0}, intensity=0.23999999463558197},
    {id='G', position_enu_m={2.4,0,0}, intensity=0.699999988079071}
}
local clip = {min_enu_m={0,-1,-1}, max_enu_m={3,1,1}}
local function tell(player, message)
    outputChatBox('[GSA Rain Practice] ' .. message, player, 180, 230, 255)
end

addCommandHandler('gsarainpractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode = ...
    if select('#', ...) == 0 then
        tell(player, 'Inspector Bia | Night of Rain practice: keep the raw upload, compare recipe off and on, then crop to the road.')
        tell(player, 'Road East 0 to 3 m. Keep intensity >= 0.24 with at least two other raw points within 0.45 m, even dim or outside the road.')
        local cues = {}
        for _, point in ipairs(protected) do
            cues[#cues+1] = string.format('%s %.2f/%.2f', point.id, point.position_enu_m[1], point.intensity)
        end
        tell(player, 'Raw East/intensity (North and Up zero): ' .. table.concat(cues, ' | '))
        tell(player, 'Predict whether A and G survive, then try /gsarainpractice off and /gsarainpractice on. No campaign progress.')
        return
    end
    if select('#', ...) ~= 1 or (mode ~= 'off' and mode ~= 'on') then
        tell(player, 'Use /gsarainpractice [off|on].')
        return
    end
    local result, clipped = R.review(protected, mode == 'on' and 'filtered' or 'unfiltered', clip)
    tell(player, string.format('Recipe %s | raw: %d | removed by recipe: %d | outside road after recipe: %d.',
        mode, result.input_count, result.removed_by_recipe, clipped))
    tell(player, 'Road point IDs: ' .. table.concat(result.derived_ids, ', ') .. '.')
end)

-- Standalone teaching exercise, not an office form or a campaign command.
local F = GSA.viaduct_height_form
-- Published h and N_g match the pinned HIST-07 height-form fixture. Never store displayed H here.
local controls = {
    V01 = {h_m = 100.8, n_g_m = 11.2235},
    V02 = {h_m = 101.0, n_g_m = 11.2815},
    V03 = {h_m = 101.2, n_g_m = 11.3395}
}

local function tell(player, message)
    outputChatBox('[GSA Height Practice] ' .. message, player, 180, 230, 255)
end

local usage = 'Use /gsaheightpractice <V01|V02|V03> <h> <H>. Enter heights in metres with a decimal point.'

local function decimal(text)
    if type(text) ~= 'string' or #text > 18 or not text:match('^[+-]?%d+%.?%d*$') then return nil end
    return tonumber(text)
end

addCommandHandler('gsaheightpractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    if select('#', ...) == 0 then
        tell(player, 'Standalone practice only. No campaign progress. Ellipsoidal height is h; orthometric height is H = h - N_g.')
        local cues = {}
        for _, id in ipairs({'V01', 'V02', 'V03'}) do
            local c = controls[id]
            cues[#cues + 1] = string.format('%s: h %.1f m, N_g %.4f m', id, c.h_m, c.n_g_m)
        end
        tell(player, table.concat(cues, ' | '))
        tell(player, usage)
        return
    end

    local id, raw_h, raw_orthometric = ...
    local control = type(id) == 'string' and controls[id:upper()] or nil
    local h, orthometric = decimal(raw_h), decimal(raw_orthometric)
    if select('#', ...) ~= 3 or not control or not h or not orthometric then
        tell(player, usage)
        return
    end

    local result = F.practice(control, h, orthometric)
    if result == 'passed' then
        tell(player, 'Both fields are within 0.02 m. Practice only.')
    elseif result == 'swapped' then
        tell(player, 'The two fields look swapped. Enter ellipsoidal h first, then orthometric H.')
    else
        tell(player, 'Try again. Use the published h and calculate H = h - N_g.')
    end
end)

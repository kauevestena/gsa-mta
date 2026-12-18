-- Published HIST-06 vertical QC examples only. No route, recorder, save or award.
local Vertical = GSA.tunnel_vertical
local cases = {
    pooled = {{0,0,0,0,0,0},{0.21,-0.21,0.21,-0.21,0.21,-0.21},{0,0,0,0,0,0}},
    relative = {{0,0,0,0,0},{0.11,0.11,0.11,0.11,0.11},{0,0,0,0,0}},
    sparse = {{0,0,0,0,0},{0,0,0,0},{0,0,0,0,0}},
    boundary = {{0.20,0.20,0.20,0.20,0.20},{0.10,0.10,0.10,0.10,0.10},{0,0,0,0,0}}
}
local hints = {
    pooled = 'Do not pool the plates: the middle plate fails even though its mean is zero.',
    relative = 'Each plate passes on its own. Adjacent plate height differences still fail.',
    sparse = 'Four returns at the middle plate can give a plate RMSE, but not a height estimate for the five-return pair check.',
    boundary = 'The limits are inclusive. Both vertical checks pass; coverage and the two portal stops are separate.'
}
local usage = 'Use /gsatunnelpractice <pooled|relative|sparse|boundary>.'

local function tell(player,message)
    outputChatBox('[GSA Tunnel Practice] ' .. message,player,180,230,255)
end

addCommandHandler('gsatunnelpractice',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)==0 then
        tell(player,'Vertical check plates only: each plate must have RMSE of 0.20 m or less; adjacent height differences must have RMSE of 0.10 m or less.')
        return tell(player,usage)
    end
    if select('#',...)~=1 or type(mode)~='string' or not cases[mode] then return tell(player,usage) end
    local report=Vertical.evaluate(cases[mode])
    local rmse=report.plate_rmse_m
    tell(player,string.format('Plate RMSE (west to east): %.3f / %.3f / %.3f m. Per-plate check: %s.',
        rmse[1],rmse[2],rmse[3],report.absolute_passed and 'pass' or 'fail'))
    if report.relative_rmse_m then
        tell(player,string.format('Adjacent height RMSE: %.3f m. Difference check: %s.',
            report.relative_rmse_m,report.relative_passed and 'pass' or 'fail'))
    else
        tell(player,'Adjacent height check: insufficient evidence (need at least five eligible returns per plate).')
    end
    tell(player,hints[mode] .. ' Practice only.')
end)

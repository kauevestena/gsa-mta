-- Prepared examples only. No live artifact, account, upload or settlement.
local Grid = GSA.viaduct_underside_grid
local examples = {west=true,east=true,pass=true,density=true}
local reports = {}
local usage = 'Use /gsaviaductpractice [west|east|pass|density].'

local function tell(player, message)
    outputChatBox('[GSA Viaduct Practice] ' .. message, player, 180, 230, 255)
end

local function summary(mode)
    if reports[mode] then return reports[mode] end
    local rows = {}
    local total = mode == 'density' and 1999 or 2000
    local covered = (mode == 'east' or mode == 'west') and 89 or 90
    local extra = total-covered*20
    for row=0,1 do
        for column=0,49 do
            local sparse
            if mode == 'west' then
                sparse = column < 6-row
            elseif mode == 'east' then
                sparse = column >= 44+row
            else
                sparse = row == 1 and column >= 40
            end
            if not sparse then
                for _=1,20+extra do
                    rows[#rows+1] = {position_enu_m={500631+2*column,7401199+2*row,105.60}}
                end
                extra = 0
            end
        end
    end
    local report = assert(Grid.evaluate_prepared(rows))
    local accepted = report.coverage_pass and report.density_pass
    local spans = {}
    for _,span in ipairs(Grid.recollection_sections(report.sparse_cells,accepted)) do
        spans[#spans+1] = string.format('%d–%d m',span.start_m,span.end_m)
    end
    reports[mode] = {
        string.format('%d returns · %d/100 covered (%s) · mean %.4f returns/m² (%s).',
            report.point_count,report.covered_cells,report.coverage_pass and 'pass' or 'fail',
            report.mean_density,report.density_pass and 'pass' or 'fail'),
        accepted and 'Both grid checks pass in practice. Panel and height-form checks are separate. No campaign credit.'
            or 'Recollect ' .. table.concat(spans,', ') .. ' from the west edge. This is practice only.'
    }
    return reports[mode]
end

addCommandHandler('gsaviaductpractice',function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode = ...
    if select('#',...) == 0 then
        tell(player,'Standalone exercise: can the same 2,000 returns leave a gap in two different places?')
        tell(player,usage)
        return
    end
    if select('#',...) ~= 1 or type(mode) ~= 'string' or not examples[mode] then
        tell(player,usage)
        return
    end
    for _,message in ipairs(summary(mode)) do tell(player,message) end
end)

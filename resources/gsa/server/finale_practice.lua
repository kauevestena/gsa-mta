-- A comparison of prepared evidence, not a live mission or settlement path.
local F = GSA.finale_sector_review
local old, port, waterfront, serra =
    'final_sector_old_center', 'final_sector_port', 'final_sector_waterfront', 'final_sector_serra'

local function tell(player, message)
    outputChatBox('[GSA Finale Practice] ' .. message, player, 180, 230, 255)
end

addCommandHandler('gsafinalepractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode = ...
    if select('#', ...) == 0 then
        tell(player, 'Arnaldo | Great Survey practice: four batches arrived from the contracted roads. Do they cover all four sectors? This drill does not affect the campaign.')
        tell(player, 'Try /gsafinalepractice before, after, and profile to compare a missing upload, correct recollection, and a pavement check that still fails.')
        return
    end
    if select('#', ...) ~= 1 or (mode ~= 'before' and mode ~= 'after' and mode ~= 'profile') then
        tell(player, 'Use /gsafinalepractice [before|after|profile].')
        return
    end
    local batches = {}
    local sectors = {old, port, waterfront, mode == 'before' and old or serra}
    for _, id in ipairs(sectors) do
        batches[#batches+1] = {sector_id=id, lidar_slice_count=1}
    end
    local quality = {}
    for _, id in ipairs({old, port, waterfront, serra}) do
        quality[#quality+1] = {id=id, cloud_pass=true, pavement_pass=not (mode == 'profile' and id == serra)}
    end
    local report = F.review(batches, quality)
    tell(player, string.format('Protected batches: %d | sectors uploaded: %d/4 | sectors passing both reviews: %d/4.',
        #batches, #report.uploaded_ids, #report.passed_ids))
    if report.passed then
        tell(player, 'All four pass in this exercise. No payout or campaign completion.')
        return
    end
    for _, sector in ipairs(report.sectors) do
        if sector.reason == 'missing_upload' then
            tell(player, sector.title .. ': no protected upload. Recollect and upload from this sector; a second batch from another sector cannot replace it.')
        elseif sector.reason == 'pavement_review' then
            tell(player, sector.title .. ': point cloud passed, pavement profile did not. Review the pavement result independently.')
        end
    end
end)

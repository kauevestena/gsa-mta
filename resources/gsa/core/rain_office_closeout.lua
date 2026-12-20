-- Original Office decision from already-computed summaries. Does not read
-- player accounts, open an upload, pass a mission, or settle a reward.
local C={}
GSA.rain_office_closeout=C

local function count(n)
    return type(n)=='number' and n>=0 and n<2^53 and n%1==0
end

function C.review(row)
    if type(row)~='table' or not count(row.protected_batches)
            or not count(row.eligible_raw_returns) or not count(row.retained_after_recipe)
            or not count(row.inside_pavement) or row.inside_pavement>row.retained_after_recipe
            or row.retained_after_recipe>row.eligible_raw_returns
            or type(row.cloud_pass)~='boolean' or type(row.filter_selected)~='boolean'
            or not row.filter_selected and row.retained_after_recipe~=row.eligible_raw_returns then
        return nil
    end
    if row.protected_batches==0 then
        return {report_available=false,passed=false,next='city.office.requires_lidar'}
    end
    -- Format checks the eligible input before recipe/crop, not the
    -- surviving count. Quality and recipe are separate required gates.
    local valid=row.eligible_raw_returns>0
    local passed=row.cloud_pass and row.filter_selected and valid
    return {report_available=true,format_valid=valid,passed=passed,
        removed_by_recipe=row.eligible_raw_returns-row.retained_after_recipe,
        next=passed and 'settlement_eligible' or
          (row.filter_selected and 'city.rain_survey.cloud_rework' or 'city.rain_survey.apply_filter')}
end

-- Independent HIST-11 check patches for a retained, scientifically unique cloud.
-- No control fitting, cloud density, acquisition, or settlement.
GSA = GSA or {}
local F = {}
GSA.finale_sector_cloud_planes = F
local G = GSA.finale_sector_geometry
local limit, slack = .050, 1e-12

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < math.huge
end

function F.review(sector_id, unique_points)
    return F.review_patches(assert(G.cloud_check_patches(sector_id), 'unknown finale sector'),unique_points)
end

function F.review_patches(refs, unique_points)
    local result = {passes=true, patches={}, recollect={}}
    for _, ref in ipairs(refs) do
        local e, n, z = ref.center_enu_m[1], ref.center_enu_m[2], ref.center_enu_m[3]
        local unit = ref.normal_enu
        local count, sum, peak = 0, 0, 0
        for _, p in ipairs(unique_points) do
            assert(finite(p[1]) and finite(p[2]) and finite(p[3]), 'invalid prepared ENU point')
            if p[1] >= e-1 and p[1] <= e+1 and p[2] >= n-ref.half_width_m
                    and p[2] <= n+ref.half_width_m and p[3] >= z-.4 and p[3] <= z+.4 then
                local r = unit[1]*(p[1]-e) + unit[2]*(p[2]-n) + unit[3]*(p[3]-z)
                sum, count, peak = sum+r*r, count+1, math.max(peak,math.abs(r))
            end
        end
        local rmse = count > 0 and math.sqrt(sum/count) or nil
        local passed = finite(rmse) and rmse <= limit+slack
        result.patches[#result.patches+1] = {id=ref.id, sample_count=count, allowed_rmse_m=limit,
            rmse_m=rmse, max_abs_m=peak, passed=passed}
        if not passed then
            result.passes = false
            result.recollect[ref.id] = count == 0 and 'cq.failure.plane_no_samples'
                or 'cq.failure.plane_rmse_exceeded'
        end
    end
    return result
end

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

-- Retain independent sums in the exact original observation order for
-- each patch. Do not fit a new plane through the check observations.
function F.accumulator(refs)
    local bins={}
    for i,ref in ipairs(refs) do bins[i]={ref=ref,count=0,sum=0,peak=0} end
    return {
        add=function(p)
            assert(finite(p[1]) and finite(p[2]) and finite(p[3]), 'invalid prepared ENU point')
            for _,b in ipairs(bins) do
                local ref=b.ref
                local e,n,z=ref.center_enu_m[1],ref.center_enu_m[2],ref.center_enu_m[3]
                if p[1]>=e-1 and p[1]<=e+1 and p[2]>=n-ref.half_width_m and p[2]<=n+ref.half_width_m
                        and p[3]>=z-.4 and p[3]<=z+.4 then
                    local unit=ref.normal_enu
                    local r=unit[1]*(p[1]-e)+unit[2]*(p[2]-n)+unit[3]*(p[3]-z)
                    b.sum,b.count,b.peak=b.sum+r*r,b.count+1,math.max(b.peak,math.abs(r))
                end
            end
        end,
        finish=function()
            local result={passes=true,patches={},recollect={}}
            for _,b in ipairs(bins) do
                local id,count=b.ref.id,b.count
                local rmse=count>0 and math.sqrt(b.sum/count) or nil
                local passed=finite(rmse) and rmse<=limit+slack
                result.patches[#result.patches+1]={id=id,sample_count=count,allowed_rmse_m=limit,
                    rmse_m=rmse,max_abs_m=b.peak,passed=passed}
                if not passed then
                    result.passes=false
                    result.recollect[id]=count==0 and 'cq.failure.plane_no_samples'
                        or 'cq.failure.plane_rmse_exceeded'
                end
            end
            return result
        end,
    }
end

function F.review_patches(refs,unique_points)
    local acc=F.accumulator(refs)
    for _,p in ipairs(unique_points) do acc.add(p) end
    return acc.finish()
end

-- Prepared axis-aligned ENU rectangles reproduce the original per-sensor diagnostic.
-- This deliberately does not implement live camera geometry or any mission gate.
GSA=GSA or {}
local R={}
GSA.originalRigOverlapReference=R
local null=GSA.codec.null
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
local function dense(a)
    if type(a)~='table' or a==null then return false end
    local n=#a
    for k in pairs(a) do if type(k)~='number' or k<1 or k>n or k%1~=0 then return false end end
    for i=1,n do if a[i]==nil then return false end end
    return true
end
local function rectangle(a)
    if not dense(a) or #a~=4 then return false end
    for i=1,4 do if not finite(a[i]) then return false end end
    return a[3]>a[1] and a[4]>a[2] and finite((a[3]-a[1])*(a[4]-a[2]))
end
function R.summary(footprints)
    if not dense(footprints) or #footprints>64 then return nil end
    for _,a in ipairs(footprints) do if a~=null and not rectangle(a) then return nil end end
    local pairs_out,sum,count,missing,pass={},0,0,0,true
    for i=2,#footprints do
        local a,b=footprints[i-1],footprints[i]
        if a==null or b==null then
            pairs_out[#pairs_out+1]=null
            missing=missing+1
        else
            local area=math.max(0,math.min(a[3],b[3])-math.max(a[1],b[1]))*math.max(0,math.min(a[4],b[4])-math.max(a[2],b[2]))
            local denom=math.max((a[3]-a[1])*(a[4]-a[2]),(b[3]-b[1])*(b[4]-b[2]))
            if denom<=0 then return nil end
            local overlap=area/denom
            if not finite(overlap) or overlap<0 or overlap>1 then return nil end
            pairs_out[#pairs_out+1]=overlap
            count=count+1
            sum=sum+overlap
            if overlap<.6 then pass=false end
        end
    end
    return {pair_overlap=pairs_out,original_mean=count>0 and sum/count or 0,
        original_summary_pass=count>0 and pass,missing_pair_count=missing,
        complete=count>0 and missing==0}
end
function R.example(id)
    local a,b={0,0,10,10},{1,0,11,10}
    if id=='all_pairs_pass' then return {a,b,{5,0,15,10}}
    elseif id=='mean_hides_bad_pair' then return {a,b,{6,0,16,10}}
    elseif id=='partial_geometry_is_not_complete' then return {a,b,null}
    elseif id=='no_measurable_pairs' then return {a,null,{5,0,15,10}}
    elseif id=='one_sample' then return {a}
    elseif id=='disjoint_geometry' then return {a,{20,0,30,10}}
    end
end

-- Acquisition-only synthetic geometry and sampled support-area quality.
local Q={}
GSA.quality=Q
local P,S=GSA.platform,GSA.science
Q.exposure_s=1/125
Q.max_blur_px=2
Q.min_incidence_cos=0.5
Q.minimum_coverage=0.90
local function length(v) return math.sqrt(v[1]^2+v[2]^2+v[3]^2) end
function Q.cell_center(center,id)
    assert(id>=1 and id<=4 and id%1==0)
    return S.add(center,{(id-1)%2-0.5,0,math.floor((id-1)/2)-0.5})
end
function Q.blocked(origin,target,boxes)
    local d=S.sub(target,origin)
    for _,box in ipairs(boxes or {}) do
        local lo,hi=0,1
        for i=1,3 do
            if math.abs(d[i])<1e-12 then
                if origin[i]<box.min[i] or origin[i]>box.max[i] then lo,hi=1,0;break end
            else
                local a,b=(box.min[i]-origin[i])/d[i],(box.max[i]-origin[i])/d[i]
                lo=math.max(lo,math.min(a,b));hi=math.min(hi,math.max(a,b))
                if lo>hi then break end
            end
        end
        if lo<=hi and hi>1e-7 and lo<1-1e-7 then return true end
    end
    return false
end
-- Pinhole translational image-motion derivative; no rotational blur.
function Q.blur(k,pose,target,velocity)
    local c=P.to_camera(pose,S.sub(target,pose.origin))
    local v=P.to_camera(pose,velocity)
    local z=c[3]
    if z<=0 then return math.huge end
    local u=k.fx*(-v[1]*z+c[1]*v[3])/(z*z)
    local w=k.fy*(-v[2]*z+c[2]*v[3])/(z*z)
    return math.sqrt(u*u+w*w)*Q.exposure_s
end
function Q.sample(k,pose,target,velocity,boxes)
    local pixel,reason=P.project(k,pose,target)
    if not pixel then return nil,reason end
    local d=S.sub(pose.origin,target)
    if length(d)<1e-9 or -d[2]/length(d)<Q.min_incidence_cos then return nil,'grazing_view' end
    if Q.blocked(pose.origin,target,boxes) then return nil,'synthetic_occlusion' end
    local blur=Q.blur(k,pose,target,velocity)
    if blur>Q.max_blur_px then return nil,'motion_blur',blur end
    return pixel,nil,blur
end

function Q.sample_cell(k, pose, center, size_m, velocity, boxes)
    local half = size_m / 2
    local pixels = {}
    for _, offset in ipairs({{0,0,0},{-half,0,-half},{half,0,-half},{half,0,half},{-half,0,half}}) do
        local pixel = Q.sample(k, pose, S.add(center, offset), velocity, boxes)
        if not pixel then return nil end
        pixels[#pixels + 1] = pixel
    end
    return pixels
end

-- Four 1 m2 cells per 2 x 2 m panel. Center and corners must qualify.
-- This is sampled area, not exact continuous visibility.
function Q.capture(k,pose,center,velocity,boxes)
    local pixel,reason,blur=Q.sample(k,pose,center,velocity,boxes)
    if not pixel then return nil,reason,blur end
    local cells={}
    for id=1,4 do
        local c=Q.cell_center(center,id)
        if Q.sample_cell(k,pose,c,1,velocity,boxes) then cells[#cells+1]=id end
    end
    return {pixel=pixel,cells=cells,blur_px=blur}
end

-- Original non-sensitive daytime synthetic fallback only. It is neither a
-- native camera image nor an authorized masking or custody operation.
local M={}
GSA.bus_reference_thumbnail=M
local J=GSA.codec
local W,H=256,144
local sky,ground,box=string.char(135,185,230),string.char(64,68,72),string.char(110,165,130)
local function array(v)
    if type(v)~='table' or v==J.null or v==J.empty_object then return false end
    local n=#v
    for k in pairs(v) do if type(k)~='number' or k%1~=0 or k<1 or k>n then return false end end
    for i=1,n do if v[i]==nil then return false end end
    return true
end
local function finite(v)
    return type(v)=='number' and v==v and math.abs(v)<math.huge
end
local function clamp(v,upper) return math.max(0,math.min(v,upper)) end

function M.rasterize(intrinsics,features)
    if type(intrinsics)~='table' or intrinsics.width~=intrinsics.height
        or (intrinsics.width~=512 and intrinsics.width~=1024) then
        return nil,'invalid_reference_dimensions'
    end
    if not array(features) or #features>6 then return nil,'invalid_reference_features' end
    local sx,sy=W/intrinsics.width,H/intrinsics.height
    local rows={}
    for _,feature in ipairs(features) do
        if type(feature)~='table' then return nil,'invalid_reference_feature' end
        -- Restricted to the non-sensitive bus reference; do not interpret
        -- capture flags as permission to generate, mask or release a photo.
        if feature.requires_privacy_review~=false then return nil,'sensitive_or_unknown_reference_feature' end
        local r=feature.bounds_px
        if not array(r) or #r~=4 then return nil,'invalid_reference_bounds' end
        for i=1,4 do
            if not finite(r[i]) or math.abs(r[i])>2147483647 then return nil,'invalid_reference_bounds' end
        end
        if r[1]>r[3] or r[2]>r[4] then return nil,'invalid_reference_bounds' end
        local x0,x1=clamp(math.floor(r[1]*sx),W-1),clamp(math.ceil(r[3]*sx),W-1)
        local y0,y1=clamp(math.floor(r[2]*sy),H-1),clamp(math.ceil(r[4]*sy),H-1)
        for y=y0,y1 do
            rows[y]=rows[y] or {}
            rows[y][#rows[y]+1]={x0,x1}
        end
    end
    -- Same inclusive pixels as the original per-feature fill. Since every
    -- eligible rectangle has one RGB color, merge intervals per scanline.
    local out={}
    for y=0,H-1 do
        local background=y<H/2 and sky or ground
        local segments=rows[y]
        if not segments then out[#out+1]=string.rep(background,W)
        else
            table.sort(segments,function(a,b)return a[1]<b[1] or (a[1]==b[1] and a[2]<b[2]) end)
            local cursor,left,right=0,segments[1][1],segments[1][2]
            local function emit()
                if cursor<left then out[#out+1]=string.rep(background,left-cursor) end
                out[#out+1]=string.rep(box,right-left+1)
                cursor=right+1
            end
            for i=2,#segments do
                local seg=segments[i]
                if seg[1]<=right+1 then right=math.max(right,seg[2])
                else emit();left,right=seg[1],seg[2] end
            end
            emit()
            if cursor<W then out[#out+1]=string.rep(background,W-cursor) end
        end
    end
    return table.concat(out)
end
return M

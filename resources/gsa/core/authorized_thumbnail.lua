-- Original inclusive RGB8 thumbnail raster, AFTER authorization.
-- A trusted caller supplies already-authorized rectangles; this module
-- does not detect regions, interpret capture flags or certify privacy.
local M={}
GSA.authorized_thumbnail=M
local J=GSA.codec
local W,H=256,144
local rgb32=string.char(32,32,32)
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function size(v)return finite(v) and v>0 and v%1==0 end
local function array(t)
    if type(t)~='table' or t==J.null or t==J.empty_object then return false end
    local n=#t
    for k in pairs(t) do
        if type(k)~='number' or k%1~=0 or k<1 or k>n then return false end
    end
    for i=1,n do if t[i]==nil then return false end end
    return true
end
local function clamp(v,max)return math.max(0,math.min(v,max)) end
function M.rasterize(raw,image_width,image_height,authorized_regions)
    if type(raw)~='string' or #raw~=W*H*3 then return nil,'invalid_thumbnail' end
    if not size(image_width) or not size(image_height) then return nil,'invalid_source_dimensions' end
    if not array(authorized_regions) then return nil,'invalid_authorized_regions' end
    local sx,sy=W/image_width,H/image_height
    local rows={}
    for _,rect in ipairs(authorized_regions) do
        if not array(rect) or #rect~=4 then return nil,'invalid_authorized_region' end
        for i=1,4 do if not finite(rect[i]) then return nil,'invalid_authorized_region' end end
        if rect[1]>rect[3] or rect[2]>rect[4] then return nil,'invalid_authorized_region' end
        local a,b,c,d=rect[1]*sx,rect[2]*sy,rect[3]*sx,rect[4]*sy
        for _,v in ipairs({a,b,c,d}) do
            if not finite(v) or math.abs(v)>2147483647 then return nil,'invalid_authorized_region' end
        end
        local x0,x1=clamp(math.floor(a),W-1),clamp(math.ceil(c),W-1)
        local y0,y1=clamp(math.floor(b),H-1),clamp(math.ceil(d),H-1)
        for y=y0,y1 do
            rows[y]=rows[y] or {}
            rows[y][#rows[y]+1]={x0,x1}
        end
    end
    -- Merge overlap/adjacency without touching original source bytes.
    -- Original rectangles include both endpoint pixels after clipping.
    local pixels={}
    for y=0,H-1 do
        local base=y*W*3
        local segments=rows[y]
        if not segments then
            pixels[#pixels+1]=raw:sub(base+1,base+W*3)
        else
            table.sort(segments,function(a,b)return a[1]<b[1] or (a[1]==b[1] and a[2]<b[2]) end)
            local cursor=0
            local left,right=segments[1][1],segments[1][2]
            local function emit()
                if cursor<left then pixels[#pixels+1]=raw:sub(base+3*cursor+1,base+3*left) end
                pixels[#pixels+1]=string.rep(rgb32,right-left+1)
                cursor=right+1
            end
            for i=2,#segments do
                local seg=segments[i]
                if seg[1]<=right+1 then right=math.max(right,seg[2])
                else emit();left,right=seg[1],seg[2] end
            end
            emit()
            if cursor<W then pixels[#pixels+1]=raw:sub(base+3*cursor+1,base+W*3) end
        end
    end
    return table.concat(pixels)
end
return M

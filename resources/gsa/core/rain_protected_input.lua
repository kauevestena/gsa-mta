-- Bounded original Waterfront Office intake on an already verified snapshot.
-- The host owns custody verification; this code neither grants nor saves it.
local Slice,Ranges=GSA.tunnel_slice,GSA.rain_range_replay
local Recipe,Layout=GSA.rain_recipe,GSA.rain_reference_layout
local O={}
GSA.rain_protected_input=O
local invalid='invalid_rain_protected_input'

local function id(v)
    -- Original city_hazard_ IDs are ASCII. Use an ASCII ordinal here for
    -- deterministic ordering of the bounded prepared input as well.
    return type(v)=='string' and v:match('^[A-Za-z0-9_%-]+$')~=nil
end

local function ordinal(a,b)
    for i=1,math.min(#a,#b) do
        local x,y=string.byte(a,i),string.byte(b,i)
        if x~=y then return x<y end
    end
    return #a<#b
end

function O.select(view)
    if type(view)~='table' then return nil,invalid end
    if view.contract==nil then return {batch_ids={},slices={}} end
    if view.contract~='HIST-08' or not Slice.valid_return_array(view.artifacts,0,256)
            or not Slice.valid_return_array(view.machine_protected_batch_ids,0,256) then return nil,invalid end
    local ids,visited,selected={},{},{}
    for _,value in ipairs(view.machine_protected_batch_ids) do
        if not id(value) or ids[value] then return nil,invalid end
        ids[value]=true
    end
    for _,art in ipairs(view.artifacts) do
        if type(art)~='table' or not id(art.id) or visited[art.id] then return nil,invalid end
        visited[art.id]=true
        if ids[art.id] and art.contract==view.contract and art.stage=='protected'
                and art.committed==true and art.slices~=nil then
            if type(art.registered_at_s)~='number' or not (art.registered_at_s>=0)
                    or art.registered_at_s>=math.huge or not Slice.valid_return_array(art.slices,0,256) then
                return nil,invalid
            end
            if #art.slices>0 then selected[#selected+1]=art end
        end
    end
    table.sort(selected,function(a,b)
        if a.registered_at_s~=b.registered_at_s then return a.registered_at_s<b.registered_at_s end
        return ordinal(a.id,b.id)
    end)
    local result={batch_ids={},slices={}}
    for index,art in ipairs(selected) do
        result.batch_ids[index]=art.id
        for _,row in ipairs(art.slices) do
            if type(row)~='table' or type(row.rack_needs_calibration)~='boolean' then return nil,invalid end
            if row.corridor=='waterfront_rain_avenue' and not row.rack_needs_calibration then
                result.slices[#result.slices+1]={pass=index-1,slice=row}
                if #result.slices>256 then return nil,invalid end
            end
        end
    end
    return result
end

function O.replay(view,recipe)
    if recipe~='filtered' and recipe~='unfiltered' then return nil,invalid end
    local accepted=O.select(view)
    if not accepted then return nil,invalid end
    if #accepted.batch_ids==0 then return {available=false,batch_ids={}} end
    local points,passes={},{}
    for _,item in ipairs(accepted.slices) do
        local slice=item.slice.recorded
        local ok,samples=pcall(function()
            assert(Slice.valid_calibrated_header(slice) and Slice.valid_mount(slice.mount))
            assert(Slice.valid_return_array(slice.returns,1,256-#points))
            return Slice.project_returns(slice,Ranges.solve(slice.rain_ranges,slice.time_s))
        end)
        if not ok then return nil,invalid end
        for _,p in ipairs(samples) do
            points[#points+1]={id=p.id,position_enu_m={p.east,p.north,p.up},intensity=p.intensity}
            passes[#passes+1]=item.pass
        end
    end
    local report,clipped=Recipe.review_original_office(points,recipe,Layout.read())
    return {available=true,batch_ids=accepted.batch_ids,source_passes=passes,report=report,clipped=clipped,
        format_valid=#points>0}
end

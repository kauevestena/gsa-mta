-- Original camera-visibility inputs for HIST-05. Only visible image metadata
-- escapes this module: never a true scene point, depth, QC or delivery credit.
GSA = GSA or {}
local V={}
GSA.panoramic_visibility=V
local S,C=GSA.science,GSA.camera
local function tags_include(tags,needle)
    for _,tag in ipairs(tags) do if tag==needle then return true end end
    return false
end

local function facing_box(center,size,origin)
    local h=S.scale(size,0.5)
    local d=S.sub(origin,center)
    local x,y,z=math.abs(d[1])/math.max(h[1],1e-6),math.abs(d[2])/math.max(h[2],1e-6),
        math.abs(d[3])/math.max(h[3],1e-6)
    -- Preserve the original axis tie preference: X before Y before Z.
    local axis=x>=y and x>=z and 1 or (y>=z and 2 or 3)
    local a,b=axis==1 and 2 or 1,axis==3 and 2 or 3
    local corners={}
    for _,sign in ipairs({{-1,-1},{1,-1},{1,1},{-1,1}}) do
        local p={center[1],center[2],center[3]}
        p[axis]=p[axis]+(d[axis]>=0 and h[axis] or -h[axis])
        p[a]=p[a]+sign[1]*h[a]
        p[b]=p[b]+sign[2]*h[b]
        corners[#corners+1]=p
    end
    return corners
end

local function camera_point(pose,world)
    local q=pose.camera_to_map_xyzw
    return S.rotate({-q[1],-q[2],-q[3],q[4]},S.sub(world,pose.position_enu_m))
end

local function projected_shift(k,point,center_px,finish)
    local moved=C.project(k,camera_point(finish,point))
    if not moved then return 0 end
    local u,v=moved[1]-center_px[1],moved[2]-center_px[2]
    return math.sqrt(u*u+v*v)
end

local function at_readout_row(start,finish,fraction)
    local sa,ea=start.position_enu_m,finish.position_enu_m
    local pose={position_enu_m=S.add(S.scale(sa,1-fraction),S.scale(ea,fraction))}
    local a,b=start.camera_to_map_xyzw,finish.camera_to_map_xyzw
    local d=a[1]*b[1]+a[2]*b[2]+a[3]*b[3]+a[4]*b[4]
    local sign=d<0 and -1 or 1
    pose.camera_to_map_xyzw={}
    for i=1,4 do pose.camera_to_map_xyzw[i]=a[i]+fraction*(sign*b[i]-a[i]) end
    -- S.rotate normalizes this same shortest-path interpolated quaternion.
    return pose
end

function V.evaluate(face,candidates,occluded)
    assert(type(occluded)=='function','an actual scene visibility callback is required')
    local pose,k=face.true_start,face.intrinsics
    local origin,q=pose.position_enu_m,pose.camera_to_map_xyzw
    local function within_range(p)
        local local_point=camera_point(pose,p)
        if local_point[3]>0 and local_point[3]<=face.range_m then
            return C.project(k,local_point)
        end
    end
    local result,max_blur={},0
    for _,candidate in ipairs(candidates) do
        local tags=candidate.tags
        local center=candidate.center_enu_m
        local cp=not tags_include(tags,'ground') and within_range(center)
        if cp then
            local corners=facing_box(center,candidate.size_enu_m,origin)
            local center_face=S.scale(S.add(S.add(S.add(corners[1],corners[2]),corners[3]),corners[4]),0.25)
            local function clear(point)
                -- Visibility adapters may convert ray coordinates in
                -- place to their native frame. Do not let that rewrite
                -- this camera pose or the reference geometry.
                return within_range(point) and occluded({origin[1],origin[2],origin[3]},
                    {point[1],point[2],point[3]},candidate.id)==false
            end
            local rays=clear(center_face) and 1 or 0
            for _,corner in ipairs(corners) do
                local inset=S.add(center_face,S.scale(S.sub(corner,center_face),0.65))
                if clear(inset) then rays=rays+1 end
            end
            if rays>=3 then
                local u0,v0,u1,v1=math.huge,math.huge,-math.huge,-math.huge
                local in_front=true
                for _,corner in ipairs(corners) do
                    local p=camera_point(pose,corner)
                    if p[3]<=0.05 then in_front=false; break end
                    local u,v=k.fx*(p[1]/p[3])+k.cx,k.fy*(p[2]/p[3])+k.cy
                    u0,v0,u1,v1=math.min(u0,u),math.min(v0,v),math.max(u1,u),math.max(v1,v)
                end
                local span=math.min(u1-u0,v1-v0)
                if in_front and span>=16 then
                    local function clamp(n,upper) return math.max(0,math.min(n,upper)) end
                    local row=clamp(cp[2]/k.height,1)
                    local row_pose=at_readout_row(pose,face.true_readout_end,row)
                    local rolling_shift=projected_shift(k,center,cp,row_pose)
                    -- Exposure can end after readout (e.g. night). Do not
                    -- reorder or substitute the two independent intervals.
                    max_blur=math.max(max_blur,projected_shift(k,center,cp,face.true_exposure_end))
                    result[#result+1]={target_id=candidate.id,object_class=candidate.class,
                        center_px=cp,bounds_px={clamp(u0,k.width),clamp(v0,k.height),
                            clamp(u1,k.width),clamp(v1,k.height)},min_projected_dimension_px=span,
                        visible_sample_rays=rays,total_sample_rays=5,
                        rolling_shutter_shift_px=rolling_shift,
                        requires_privacy_review=tags_include(tags,'privacy_review')}
                end
            end
        end
    end
    if #result==0 then
        -- Preserve the original ten-metre nominal feature for the frame
        -- blur diagnostic; this does not create an observed feature.
        local nominal=S.add(origin,S.rotate(q,{0,0,10}))
        local start_px=C.project(k,camera_point(pose,nominal))
        if start_px then max_blur=projected_shift(k,nominal,start_px,face.true_exposure_end) end
    end
    return result,max_blur
end

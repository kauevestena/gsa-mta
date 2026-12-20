-- Rigid 1:1 placement for a separately modeled HIST-08 course. Nothing
-- here chooses a GTA location or observes or controls a live driver or clock.
local Layout, Field = GSA.rain_reference_layout, GSA.rain_field_reference
local F = {}
GSA.rain_course_frame = F

local site = Layout.read()
local datum = site.centerline[1]
local span = site.centerline[2][1] - datum[1]
local north_check = site.half_width * 2
local anchor_tolerance = 0.001 -- placement check only; never widens field gates

local function finite(x)
    return type(x)=='number' and x==x and math.abs(x)<math.huge
end

local function point(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

local function triple(x,y,z)
    if finite(x) and finite(y) and finite(z) then return {x,y,z} end
end

function F.new(west,east,north)
    if not point(west) or not point(east) or not point(north) then return nil end
    local x,y,z=west[1],west[2],west[3]
    local dx,dy=east[1]-x,east[2]-y
    local length=math.sqrt(dx*dx+dy*dy)
    if not finite(length) or math.abs(length-span)>anchor_tolerance
            or math.abs(east[3]-z)>anchor_tolerance then return nil end
    local ex,ey=dx/length,dy/length
    local nx,ny=-ey,ex
    -- Independent check 4 m north of the west centerline at road height.
    -- This rejects a mirrored, scaled or materially sloped placement.
    local nox,noy=north[1]-x-nx*north_check,north[2]-y-ny*north_check
    if math.sqrt(nox*nox+noy*noy)>anchor_tolerance or math.abs(north[3]-z)>anchor_tolerance then return nil end

    local C = {}
    function C.to_reference(world)
        if not point(world) then return nil end
        local wx,wy=world[1]-x,world[2]-y
        return triple(datum[1]+wx*ex+wy*ey,datum[2]+wx*nx+wy*ny,datum[3]+(world[3]-z))
    end

    function C.to_world(reference)
        if not point(reference) then return nil end
        local ei,ni=reference[1]-datum[1],reference[2]-datum[2]
        return triple(x+ei*ex+ni*nx,y+ei*ey+ni*ny,z+(reference[3]-datum[3]))
    end

    -- The caller must supply a trusted field snapshot. Its ENU value is
    -- not trusted: this projection supplies the position at the given point.
    function C.gates(world,snapshot)
        local ref = C.to_reference(world)
        if not ref or type(snapshot)~='table' then return false,false end
        return Field.gates({mission=snapshot.mission,product=snapshot.product,active=snapshot.active,
            enabled=snapshot.enabled,platform=snapshot.platform,owned=snapshot.owned,disabled=snapshot.disabled,
            rain=snapshot.rain,now_s=snapshot.now_s,expires_at_s=snapshot.expires_at_s,enu_m=ref,
            rack_needs_calibration=snapshot.rack_needs_calibration})
    end
    return C
end

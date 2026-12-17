-- Authored HIST-11 reference in metres (ENU). No map placement or upload.
GSA = GSA or {}
local F = {}
GSA.finale_sector_geometry = F

local length, drive_half_width, surface_half_width = 64, .85, 1.25
local lane_extension, lane_half_height, pad_extension, pad_radius = 3, 1, 9, 5
local sectors = {
    {id='final_sector_old_center', check_tag='old', east=500560, north=7400596, grade=0, crossfall=.015},
    {id='final_sector_port', check_tag='port', east=500540, north=7401556, grade=0, crossfall=-.018},
    {id='final_sector_waterfront', check_tag='waterfront', east=501560, north=7400716, grade=0, crossfall=.020},
    {id='final_sector_serra', check_tag='serra', east=501520, north=7401608, grade=.028, crossfall=.028, serra=true},
}
local by_id = {}
for _, sector in ipairs(sectors) do by_id[sector.id] = sector end

local function finite(value)
    return type(value) == 'number' and value == value
        and value > -math.huge and value < math.huge
end

local function valid(p)
    return type(p) == 'table' and finite(p[1]) and finite(p[2]) and finite(p[3])
end

local function clamp_unit(x) return math.min(1, math.max(0, x)) end

local function drive_up(sector, east)
    if not sector.serra then return 100 end
    return 100 + 28 * (clamp_unit((east - 501000)/1000)
        + clamp_unit((sector.north - 7401000)/1000))
end

local function drive_position(sector, east)
    return {east, sector.north, drive_up(sector, east)}
end

function F.sector_ids()
    local ids = {}
    for i, sector in ipairs(sectors) do ids[i] = sector.id end
    return ids
end

function F.anchors(id)
    local s = by_id[id]
    if not s then return nil end
    return {
        start=drive_position(s, s.east),
        finish=drive_position(s, s.east + length),
        upload=drive_position(s, s.east + length + pad_extension),
        view_half_width_m=surface_half_width,
        crossfall_fraction=s.crossfall,
        check_chainages_m={16, 48},
    }
end

function F.drive_up(id, east)
    local s = by_id[id]
    if not s or not finite(east) then return nil end
    return drive_up(s, east)
end

function F.surface_up(id, east, north)
    local s = by_id[id]
    if not s or not finite(east) or not finite(north) then return nil end
    return drive_up(s, s.east) + (s.serra and .12 or .06)
        + s.grade*(east-s.east) + s.crossfall*(north-s.north)
end

function F.cloud_check_patches(id)
    local s = by_id[id]
    if not s then return nil end
    local anchor = F.anchors(id)
    local length_normal = math.sqrt(1+s.grade*s.grade+s.crossfall*s.crossfall)
    local checks = {}
    for index, chainage in ipairs(anchor.check_chainages_m) do
        local e = s.east+chainage
        checks[index] = {id=string.format('cp_final_%s_%02d',s.check_tag,index),
            chainage_m=chainage,center_enu_m={e,s.north,F.surface_up(id,e,s.north)},
            normal_enu={-s.grade/length_normal,-s.crossfall/length_normal,1/length_normal},
            half_width_m=surface_half_width}
    end
    return checks
end

function F.lane_at(p, tolerance)
    if tolerance == nil then tolerance = 0 end
    if not valid(p) or not finite(tolerance) or tolerance < 0 then return nil end
    local e, n, u = p[1], p[2], p[3]
    for _, s in ipairs(sectors) do
        if e >= s.east-lane_extension-tolerance and e <= s.east+length+lane_extension+tolerance
            and math.abs(n-s.north) <= drive_half_width+tolerance
            and math.abs(u-drive_up(s,e)) <= lane_half_height+tolerance then
            return s.id
        end
    end
end

function F.upload_at(p)
    if not valid(p) then return nil end
    for _, s in ipairs(sectors) do
        local east = s.east+length+pad_extension
        local x, y, z = p[1]-east, p[2]-s.north, p[3]-drive_up(s,east)
        if x*x+y*y+z*z <= pad_radius*pad_radius then return s.id end
    end
end

-- Export the authored tunnel in its local east/north/up metre frame.
-- Keep collision separate so markings and survey plates cannot block vehicles.
local resource,out=arg[1],arg[2]
assert(resource and out, 'usage: lua tools/export_tunnel_course.lua resources/gsa OUTPUT_DIRECTORY')
dofile(resource..'/core/tunnel_surfaces.lua')
local boxes=GSA.tunnel_surfaces.authored_boxes()
local materials={
    {'road',.16,.17,.19}, {'concrete',.36,.40,.43}, {'survey_plate',.28,.58,.72},
    {'orange_stop',.98,.67,.16}, {'blue_offload',.28,.58,.72}, {'ceiling_strip',.88,.94,1.0},
}
local function decimal(x)
    return (string.format('%.6f',x):gsub(',','.'))
end
local function open(name)
    return assert(io.open(out..'/'..name,'wb'))
end
do
    local f=open('port-tunnel.mtl')
    for _,m in ipairs(materials) do
        f:write('newmtl ',m[1],'\nKd ',decimal(m[2]),' ',decimal(m[3]),' ',decimal(m[4]),'\n')
        if m[1]=='ceiling_strip' then f:write('Ke 0.880000 0.940000 1.000000\n') end
        f:write('\n')
    end
    assert(f:close())
end
local corners={{-1,-1,-1},{1,-1,-1},{1,1,-1},{-1,1,-1},{-1,-1,1},{1,-1,1},{1,1,1},{-1,1,1}}
local quads={{1,4,3,2},{5,6,7,8},{1,2,6,5},{4,8,7,3},{1,5,8,4},{2,3,7,6}}
local function mesh(name,collision)
    local f=open(name)
    f:write('# Port tunnel: local east north up in metres, origin at west portal reference\n')
    if not collision then f:write('mtllib port-tunnel.mtl\n') end
    local base=0
    for _,part in ipairs(boxes) do
        if not collision or part.vehicle_collision then
            f:write('o ',part.id,'\n')
            if not collision then f:write('usemtl ',part.material,'\n') end
            for _,point in ipairs(corners) do
                local c,s=part.center_m,part.size_m
                f:write('v ',decimal(c[1]+s[1]*point[1]/2),' ',decimal(c[2]+s[2]*point[2]/2),
                    ' ',decimal(c[3]+s[3]*point[3]/2),'\n')
            end
            for _,q in ipairs(quads) do
                -- Triangulate with outward winding for downstream collision import.
                f:write('f ',base+q[1],' ',base+q[2],' ',base+q[3],'\n')
                f:write('f ',base+q[1],' ',base+q[3],' ',base+q[4],'\n')
            end
            base=base+#corners
        end
    end
    assert(f:close())
end
mesh('port-tunnel-visual.obj',false)
mesh('port-tunnel-vehicle-collision.obj',true)

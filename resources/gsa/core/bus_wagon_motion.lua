-- Physical pose of the native vehicle in the modeled lane frame. This
-- value belongs to simulated exposure/blur, not to the GNSS/IMU estimator.
local M={}
GSA.bus_wagon_motion=M
local A=GSA.bus_lane_adapter
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function vector(v)
    return type(v)=='table' and finite(v[1]) and finite(v[2]) and finite(v[3])
end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function cross(a,b)
    return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]}
end
local function basis_ok(r,f,u)
    return math.abs(dot(r,r)-1)<1e-4 and math.abs(dot(f,f)-1)<1e-4 and math.abs(dot(u,u)-1)<1e-4
        and math.abs(dot(r,f))<1e-4 and math.abs(dot(r,u))<1e-4 and math.abs(dot(f,u))<1e-4
        and math.abs(dot(cross(r,f),u)-1)<1e-4
end
local function unit_rotation(r,f,u)
    -- The projected right, forward, up vectors are columns. Choose the
    -- stable diagonal branch near 180 degrees rather than dividing by w.
    local a,b,c=r[1],f[1],u[1]
    local d,e,g=r[2],f[2],u[2]
    local h,i,j=r[3],f[3],u[3]
    local trace=a+e+j
    local q,s
    if trace>0 then
        s=2*math.sqrt(1+trace)
        q={(i-g)/s,(c-h)/s,(d-b)/s,s/4}
    elseif a>=e and a>=j then
        s=2*math.sqrt(1+a-e-j)
        q={s/4,(b+d)/s,(c+h)/s,(i-g)/s}
    elseif e>=j then
        s=2*math.sqrt(1+e-a-j)
        q={(b+d)/s,s/4,(g+i)/s,(c-h)/s}
    else
        s=2*math.sqrt(1+j-a-e)
        q={(c+h)/s,(g+i)/s,s/4,(d-b)/s}
    end
    local l=math.sqrt(q[1]^2+q[2]^2+q[3]^2+q[4]^2)
    for k=1,4 do q[k]=q[k]/l end
    return q
end

function M.read(frame,matrix,velocity_per_tick,second_of_day)
    if type(matrix)~='table' or not vector(velocity_per_tick)
        or not finite(second_of_day) or second_of_day<0 or second_of_day>=86400
        or not vector(matrix[1]) or not vector(matrix[2]) or not vector(matrix[3]) or not vector(matrix[4]) then
        return nil,'invalid_native_sample'
    end
    local position=A.to_reference(frame,{matrix[4][1],matrix[4][2],matrix[4][3]})
    if not position or not basis_ok(matrix[1],matrix[2],matrix[3]) then return nil,'invalid_native_basis' end
    local function direction(v,k)
        return {k*(v[1]*frame.ny-v[2]*frame.nx),k*(v[1]*frame.nx+v[2]*frame.ny),k*v[3]}
    end
    local r,f,u=direction(matrix[1],1),direction(matrix[2],1),direction(matrix[3],1)
    local vel=direction(velocity_per_tick,50)
    if not vector(vel) then return nil,'invalid_native_velocity' end
    local heading=f[1]^2+f[2]^2>1e-8 and math.atan2(f[1],f[2]) or nil
    if not heading then return nil,'vertical_vehicle_heading' end
    local pitch=math.atan2(f[3],math.sqrt(f[1]^2+f[2]^2))
    return {time_s=second_of_day,position_enu_m=position,velocity_enu_mps=vel,
        body_to_map_xyzw=unit_rotation(r,f,u),heading_cw_from_north_rad=heading%(2*math.pi),pitch_rad=pitch}
end

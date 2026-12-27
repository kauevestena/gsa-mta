local folder=assert(arg[1])
local mounted,stopped,inspected=0,0,0
local dimension,interior=0,0
local resource,object={},{}
local ready,exists=false,false
local events,texts={},{}
local command
localPlayer,resourceRoot={},{}
function addCommandHandler(name,handler) assert(name=='gsaraincoursecheck');command=handler end
function addEventHandler(name,el,handler) assert(el==localPlayer or el==resourceRoot);events[name]=handler end
function getResourceFromName(n) assert(n=='gsa_rain_course');return resource end
function getResourceState(r) assert(r==resource);return ready and 'running' or 'loaded' end
function isElement(el) return el==object and exists end
function getElementDimension(el) assert(el==localPlayer);return dimension end
function getElementInterior(el) assert(el==localPlayer);return interior end
function outputChatBox(text) texts[#texts+1]=text end
exports={gsa_rain_course={
    mountRainCourse=function(_,w,e,n,d)
        assert(d==71 and w[1]==10 and e[1]==310 and n[2]==24)
        mounted=mounted+1;exists=true;return object
    end,
    inspectRainCourse=function(_,station)
        inspected=inspected+1
        if station=='north' then error('unsupported command passed through') end
        if station=='west_end' then return {surface_up_m=0,verified_outside_end=true} end
        if station=='east' then return false,'not_streamed' end
        return {surface_up_m=0.04,adjacent_deck_up_m=0}
    end,
    inspectRainCourseDriver=function(_,token)
        assert(token==object and exists)
        return {source='local_driver_surface_not_lidar',surface_id='RainCheckPanel1',east_offset_m=150,north_offset_m=0,
            surface_up_m=.082,expected_up_m=.08,up_error_m=.002,in_lane_at_top=true}
    end,
    inspectRainCourseStation=function(_,token)
        assert(token==object and exists)
        return {source='ideal_local_driver_geometry_not_observation',station=15,antenna_baseline_m=1.6,
            front={origin=4,east=5,north=6,up=7},rear={origin=5,east=6,north=7,up=8}}
    end,
    inspectRainCourseRoundtrip=function(_,token)
        assert(token==object and exists)
        return {source='ideal_local_range_roundtrip_not_navigation',station=15,
            east_offset_m=150,north_offset_m=0,up_offset_m=1,heading_rad=0,recovered_baseline_m=1.6}
    end,
    inspectRainCourseSynthetic=function(_,token,tick)
        assert(token==object and exists and tick==31)
        return {source='synthetic_local_range_practice_not_live_navigation',station=15,teaching_tick=tick,
            east_offset_m=150.001,north_offset_m=.001,up_offset_m=1,heading_rad=0,recovered_baseline_m=1.6}
    end,
    unmountRainCourse=function() assert(exists);exists=false;stopped=stopped+1 end,
}}
dofile(folder..'/placement.lua')
dofile(folder..'/client.lua')
assert(mounted==0 and stopped==0 and inspected==0 and #texts==0)
local function run(action,part,extra)
    command('gsaraincoursecheck',action,extra)
    assert(texts[#texts]:find(part,1,true), texts[#texts])
end
run('mount','configure a private')
RainCourseCheckPlacement={dimension=71,west={10,20,400},east={310,20,400},north={10,24,400}}
run('mount','Join the configured')
dimension=71;interior=1;run('mount','Join the configured');interior=0
run('mount','Start gsa_rain_course');ready=true
run('west','Mount the course')
run('mount','Use mount','extra')
run('north','Use mount')
assert(mounted==0 and stopped==0 and inspected==0)
run('mount','Mounted locally')
run('mount','already mounted')
run('west','panel 0.040 m; adjacent deck 0.000 m')
run('drive','measured 0.082 m; reference 0.080 m; error 0.002 m; inside survey lane at surface')
run('station','Rear ranges O/E/N/U: 5.000 / 6.000 / 7.000 / 8.000 m.')
assert(texts[#texts-2]:find('Ideal station 15; antenna baseline 1.60 m.',1,true))
run('solve','range-only local E 150.000 N 0.000 U 1.000 m, heading 0.00 deg, baseline 1.600 m. Not navigation or measured ranges.')
local roundtrip=exports.gsa_rain_course.inspectRainCourseRoundtrip
exports.gsa_rain_course.inspectRainCourseRoundtrip=function() return true end
run('solve','invalid local result')
exports.gsa_rain_course.inspectRainCourseRoundtrip=function() return false,'not_streamed' end
run('solve','not_streamed')
exports.gsa_rain_course.inspectRainCourseRoundtrip=roundtrip
run('sample','integer teaching tick')
run('sample','integer teaching tick','-1')
run('sample','integer teaching tick','1e2')
run('sample','Synthetic tick 31, station 15: local E 150.001 N 0.001 U 1.000 m','31')
run('west_end','outside end clear')
run('east','not_streamed')
dimension=72;run('west','Join the configured');dimension=71
assert(mounted==1 and stopped==0 and inspected==3)
events.onClientElementDimensionChange()
assert(stopped==1 and not exists)
run('mount','Mounted locally')
events.onClientElementInteriorChange()
assert(stopped==2 and not exists)
run('mount','Mounted locally')
events.onClientResourceStop()
assert(stopped==3 and not exists)
run('mount','Mounted locally')
run('stop','Check stopped')
run('stop','Check stopped')
assert(stopped==4 and not exists)
print('GSA_MTA_RAIN_COURSE_CHECK_CONSOLE_PASS')

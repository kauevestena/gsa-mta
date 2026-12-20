-- One bounded calibrated Waterfront teaching slice. No live sensor,
-- capture pose, upload, coverage, or campaign outcome is implied.
local Slice, Ranges = GSA.tunnel_slice, GSA.rain_range_replay
local Recipe, Layout = GSA.rain_recipe, GSA.rain_reference_layout
local P = {}
GSA.rain_polar_replay = P

function P.replay(slice,recipe)
    assert(Slice.valid_calibrated_header(slice),'invalid recorded rain slice')
    assert(Slice.valid_mount(slice.mount),'invalid recorded rain mount')
    assert(Slice.valid_return_array(slice.returns,1,256),'invalid rain practice return count')
    local pose=Ranges.solve(slice.rain_ranges,slice.time_s)
    local samples=Slice.project_returns(slice,pose)
    local points={}
    for i,p in ipairs(samples) do
        points[i]={id=p.id,position_enu_m={p.east,p.north,p.up},intensity=p.intensity}
    end
    local review,clipped=Recipe.review_original_office(points,recipe,Layout.read())
    return {samples=samples,review=review,clipped=clipped}
end

function P.reference_slice()
    -- Shared fixture hist-08-original-polar-office/0.1.0; physical inputs only.
    return {
        tick=17,
        time_s=0.2833333333333333,
        profile_id='lidar-l6',
        rack_calibrated=true,
        rain_ranges={corridor='waterfront_rain_avenue',station=0,
            front={origin=7.074655089372186,east=4.434132611863803,north=6.7993784891785864,up=8.171675186195706},
            rear={origin=5.836298369595507,east=4.05444834202449,north=5.500721064155263,up=7.126082883259916}},
        mount={lever_arm_body_m={0.31,-0.04,1.4},sensor_to_body_xyzw={0,0.08489768280241602,0,0.9963896745022904},time_offset_s=0},
        returns={
            {azimuth_rad=3.0829837844512986,elevation_rad=-0.4748995071071622,range_m=5.524066061727948,intensity=0.699999988079071,number=1,total=1,rain=true},
            {azimuth_rad=3.085295223065737,elevation_rad=-0.4619066594893944,range_m=5.710521429027008,intensity=0.15000000596046448,number=1,total=1,rain=false},
            {azimuth_rad=3.0873813932168868,elevation_rad=-0.45461687511896176,range_m=5.9062626374753195,intensity=0.15000000596046448,number=1,total=1,rain=false},
            {azimuth_rad=3.069053130594148,elevation_rad=-0.5363544125886726,range_m=4.628423456545642,intensity=0.699999988079071,number=1,total=1,rain=true},
            {azimuth_rad=3.0652435429429734,elevation_rad=-0.5524171063422663,range_m=4.442745485458509,intensity=0.699999988079071,number=1,total=1,rain=false},
            {azimuth_rad=3.061016314638951,elevation_rad=-0.5698683033874832,range_m=4.258364850976408,intensity=0.23999999463558197,number=1,total=1,rain=false},
            {azimuth_rad=3.0303181525721734,elevation_rad=-0.6851528199437358,range_m=3.36334505839896,intensity=0.699999988079071,number=1,total=1,rain=true},
        }
    }
end

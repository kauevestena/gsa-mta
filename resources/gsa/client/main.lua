-- Client presentation only. No client-supplied observations or settlement.
local state={active=false}
local show=true
local sight={}
local trainingBlip
local function inTrainingWorld()
    return getElementDimension(localPlayer)==state.dimension
        and getElementInterior(localPlayer)==state.interior
end
local function updateTrainingBlip()
    if not show or not state.active or state.settled or not state.anchor or not inTrainingWorld() then
        if isElement(trainingBlip) then destroyElement(trainingBlip) end
        trainingBlip=nil
        return
    end
    local x,y,z=state.anchor[1],state.anchor[2],state.anchor[3]
    if isElement(trainingBlip) then
        setElementPosition(trainingBlip,x,y,z)
    else
        trainingBlip=createBlip(x,y,z,0,2,105,215,245)
    end
    if isElement(trainingBlip) then
        setElementDimension(trainingBlip,state.dimension)
        setElementInterior(trainingBlip,state.interior)
    end
end
addEventHandler('onClientElementDimensionChange',localPlayer,updateTrainingBlip,false)
addEventHandler('onClientElementInteriorChange',localPlayer,updateTrainingBlip,false)
-- Client view obstruction is advisory only; never transmitted to server.
setTimer(function()
    sight={}
    if not show or not state.active or not inTrainingWorld() then return end
    local x,y,z=getCameraMatrix()
    local ignored=getPedOccupiedVehicle(localPlayer) or localPlayer
    for _,t in ipairs(state.targets or {}) do
        if (x-t.x)^2+(y-t.y)^2+(z-t.z)^2<=60^2 then
            sight[t.id]=isLineOfSightClear(x,y,z,t.x,t.y,t.z,true,true,false,true,false,false,false,ignored)
        end
    end
end,500,0)
local function request(action)
    triggerServerEvent('gsa:surveyAction',resourceRoot,action)
end
addEvent('gsa:surveySnapshot',true)
addEventHandler('gsa:surveySnapshot',resourceRoot,function(view)
    if source==resourceRoot and type(view)=='table' then
        state=view
        updateTrainingBlip()
    end
end,false)
-- Named commands let players rebind keys in MTA Settings > Binds. Defaults avoid
-- MTA's console (F8) and the stock play gamemode: freeroam F1/F2/J, radio F3,
-- scoreboard settings F7, help manager F9 and handling editor B.
local controls={
    {command='gsa_start',key='F5',label='Start',action=function() request('start') end},
    {command='gsa_capture',key='c',label='Capture',action=function() if state.active then request('capture') end end},
    {command='gsa_lens',key='l',label='Lens',action=function() if state.active then request('lens') end end},
    {command='gsa_pose',key='p',label='Pose',action=function() if state.active then request('pose') end end},
    {command='gsa_qc',key='F6',label='QC',action=function() request('status') end},
    {command='gsa_deliver',key='F10',label='Deliver',action=function() if state.active then request('deliver') end end},
    {command='gsa_auto',key='k',label='Auto',action=function() if state.active then request('auto') end end},
    {command='gsa_hud',key='F4',label='HUD',action=function() show=not show;updateTrainingBlip() end}
}
local byCommand={}
for _,c in ipairs(controls) do byCommand[c.command]=c;addCommandHandler(c.command,c.action) end
-- Current key for a command, following any player rebinding.
local function key(command)
    local bound=getKeyBoundToCommand(command)
    return string.upper(bound or byCommand[command].key)
end
local function help()
    local parts={}
    for _,c in ipairs(controls) do parts[#parts+1]=key(c.command)..' '..c.label end
    outputChatBox('GSA MMS: '..table.concat(parts,' | ')..'  (rebind in Settings > Binds)')
end
addCommandHandler('gsahelp',help)
addEventHandler('onClientResourceStart',resourceRoot,function()
    for _,c in ipairs(controls) do
        if not getKeyBoundToCommand(c.command) then bindKey(c.key,'down',c.command) end
    end
    request('sync')
    help()
end)
local function rgba(r,g,b,a) return tocolor(r,g,b,a or 255) end
local function distance(x,y,z,tx,ty,tz)
    return math.sqrt((x-tx)^2+(y-ty)^2+(z-tz)^2)
end
local function drawWorldSegment(ax,ay,az,bx,by,bz,color,width)
    local sx1,sy1=getScreenFromWorldPosition(ax,ay,az)
    local sx2,sy2=getScreenFromWorldPosition(bx,by,bz)
    if sx1 and sy1 and sx2 and sy2 then
        dxDrawLine(sx1,sy1,sx2,sy2,color,width)
    end
end
local function drawWorldLoop(pts,color,width)
    for i=1,#pts do
        local a,b=pts[i],pts[i%#pts+1]
        drawWorldSegment(a[1],a[2],a[3],b[1],b[2],b[3],color,width)
    end
end
addEventHandler('onClientRender',root,function()
    if not show then return end
    local sw,sh=guiGetScreenSize()
    local scale=math.max(0.65,math.min(1.2,sw/1280,sh/720))
    local x,y,w=18*scale,sh-358*scale,330*scale
    local bg=rgba(12,22,32,225);local white=rgba(235,245,250)
    local cyan=rgba(105,215,245);local green=rgba(105,230,160);local amber=rgba(255,190,90)
    local function text(t,xx,yy,color,bold)
        dxDrawText(t,xx,yy,xx+w,yy+20*scale,color or white,scale,bold and 'default-bold' or 'default')
    end
    if not state.active then
        dxDrawRectangle(x,sh-72*scale,w,50*scale,bg)
        text('GSA | Mobile mapping',x+10*scale,sh-67*scale,cyan,true)
        text(key('gsa_start')..'  Start / restore training    '..key('gsa_hud')..'  Hide',x+10*scale,sh-45*scale)
        return
    end
    dxDrawRectangle(x,y,w,340*scale,bg)
    dxDrawRectangle(x,y,w,3*scale,cyan)
    text('MMS / FACADE TRAINING',x+12*scale,y+10*scale,cyan,true)
    local poseText=state.pose_source=='gnss_imu'
        and string.format('Synthetic targets | GNSS/IMU pose%s (%s)',state.pose_sigma_m and string.format(' ~%.2fm',state.pose_sigma_m) or '',key('gsa_pose'))
        or string.format('Synthetic targets | ideal pose (%s)',key('gsa_pose'))
    text(poseText,x+12*scale,y+30*scale)
    local reconstructed=state.reconstructed or 0
    dxDrawRectangle(x+12*scale,y+55*scale,w-24*scale,8*scale,rgba(50,67,76))
    dxDrawRectangle(x+12*scale,y+55*scale,(w-24*scale)*reconstructed/3,8*scale,green)
    text(string.format('%d/3 reconstructed    %d observations',reconstructed,state.total or 0),x+12*scale,y+70*scale,white,true)
    if state.coverage_required then
        text(string.format('Area: %.0f%% (%d/%d m2) | need 90%%',(state.coverage or 0)*100,state.area_m2 or 0,state.required_area_m2 or 12),x+12*scale,y+90*scale,cyan,true)
    else text('Legacy training: feature-only QC',x+12*scale,y+90*scale) end
    local same=inTrainingWorld()
    local px,py,pz=getElementPosition(localPlayer)
    if state.coverage_required then
        text('Hollow = gap  |  west left, upper cells on top',x+12*scale,y+108*scale)
    end
    local diagnosticLabels={
        single_view='Need 2nd view',
        short_baseline='Move 1+ m apart',
        ray_separation='Ray mismatch',
        behind_ray='Invalid ray pair',
        insufficient_parallax='More parallax'
    }
    local needsParallax=false
    for i,t in ipairs(state.targets or {}) do
        local color=t.complete and green or (t.count>0 and amber or white)
        local status=t.complete and '3D ready' or (diagnosticLabels[t.diagnostic] or (t.count>0 and 'More parallax' or 'Not captured'))
        if not t.complete and t.diagnostic=='insufficient_parallax' then needsParallax=true end
        local rowY=y+(108+i*20)*scale
        local label=string.upper(t.id)..'  '..status
        local covered={}
        if state.coverage_required then
            for _,id in ipairs(t.cells) do covered[id]=true end
            -- IDs 1/2 are lower west/east; IDs 3/4 are upper west/east.
            for id=1,4 do
                local cellX=x+(12+(id-1)%2*9)*scale
                local cellY=rowY+(1-math.floor((id-1)/2))*9*scale
                dxDrawRectangle(cellX,cellY,8*scale,8*scale,covered[id] and green or amber)
                if not covered[id] then
                    dxDrawRectangle(cellX+2*scale,cellY+2*scale,4*scale,4*scale,bg)
                end
            end
            label=label..string.format(' | %d/4 cells',#t.cells)
            text(label,x+38*scale,rowY,color)
        else
            text(label,x+12*scale,rowY,color)
        end
        if same and distance(px,py,pz,t.x,t.y,t.z)<=60 then
            -- Screen projection is a virtual navigation overlay, not a visibility test.
            local lineW=math.max(1,1.5*scale)
            if state.coverage_required then
                for id=1,4 do
                    local cx=t.x+((id-1)%2-0.5)
                    local cz=t.z+(math.floor((id-1)/2)-0.5)
                    local cellColor=covered[id] and green or amber
                    drawWorldLoop({
                        {cx-0.5,t.y,cz-0.5},{cx+0.5,t.y,cz-0.5},
                        {cx+0.5,t.y,cz+0.5},{cx-0.5,t.y,cz+0.5}
                    },cellColor,lineW)
                end
            end
            local sx,sy=getScreenFromWorldPosition(t.x,t.y,t.z)
            if sx and sy then
                dxDrawRectangle(sx-5*scale,sy-5*scale,10*scale,10*scale,color)
                local blocked=sight[t.id]==false and ' | view blocked' or ''
                dxDrawText(string.format('%s | %.0f m%s',t.id,distance(px,py,pz,t.x,t.y,t.z),blocked),
                    sx-115*scale,sy+8*scale,sx+115*scale,sy+28*scale,color,scale,'default-bold','center')
            end
        end
    end
    if same and not state.settled then
        local lineW=math.max(1,1.5*scale)
        for _,box in ipairs(state.occluders or {}) do
            local lo,hi=box.min,box.max
            local mx,my,mz=(lo[1]+hi[1])/2,(lo[2]+hi[2])/2,(lo[3]+hi[3])/2
            if distance(px,py,pz,mx,my,mz)<=60 then
                local bottom={{lo[1],lo[2],lo[3]},{hi[1],lo[2],lo[3]},{hi[1],hi[2],lo[3]},{lo[1],hi[2],lo[3]}}
                local top={{lo[1],lo[2],hi[3]},{hi[1],lo[2],hi[3]},{hi[1],hi[2],hi[3]},{lo[1],hi[2],hi[3]}}
                drawWorldLoop(bottom,amber,lineW)
                drawWorldLoop(top,amber,lineW)
                for i=1,4 do
                    drawWorldSegment(bottom[i][1],bottom[i][2],bottom[i][3],top[i][1],top[i][2],top[i][3],amber,lineW)
                end
                local ox,oy=getScreenFromWorldPosition(mx,my,hi[3])
                if ox and oy then
                    dxDrawText('virtual obstruction',ox-90*scale,oy-20*scale,ox+90*scale,oy,amber,0.85*scale,'default-bold','center')
                end
            end
        end
    end
    local qc=state.settled and 'Delivered' or (state.status or 'pending')
    local metric=state.rmse and string.format(' | RMSE %.3f m',state.rmse) or ''
    text('QC: '..qc..metric,x+12*scale,y+194*scale,(state.status=='approved' or state.settled) and green or amber,true)
    local east,north,outside
    if same and state.anchor and not state.settled then
        local x,y=px,py
        local vehicle=getPedOccupiedVehicle(localPlayer)
        if vehicle then x,y=getElementPosition(vehicle) end
        east,north=x-state.anchor[1],y-state.anchor[2]
        local halfWidth=state.training_half_width_m
        outside=halfWidth and (math.abs(east)>halfWidth or math.abs(north)>halfWidth)
    end
    local guide
    if not same then guide='Return to original interior / dimension.'
    elseif state.settled then guide='Training ledger: '..tostring(state.payment or 0)..' Coords'
    elseif state.wasted then guide='Respawn to resume acquisition.'
    elseif state.limit_reached and state.status~='approved' then guide='Log full. Type /gsarecollect.'
    elseif outside and state.status~='approved' then guide='Return to the training area.'
    elseif state.mount_disturbed and state.platform~='handheld' then guide='Mount disturbed. Stop and type /gsacalibrate.'
    elseif state.reason=='coverage_limit' then
        guide=state.lens=='Standard' and 'Make a wider pass or try the wide lens ('..key('gsa_lens')..').' or 'Make a wider pass facing the hollow cells.'
    elseif state.reason=='rmse_limit' then guide='Position error too high. Recheck viewpoints.'
    elseif state.reason=='image_quality' then guide='Image quality too low. Recollect clear views.'
    elseif state.status=='approved' then guide=state.can_save and key('gsa_deliver')..'  Deliver product' or 'Log in to deliver durably.'
    elseif (state.total or 0)==0 then guide=key('gsa_capture')..'  Capture from the starting area'
    elseif needsParallax then guide='Move sideways across the panels for parallax.'
    else guide='Move east/west 2+ m and capture again.' end
    text(guide,x+12*scale,y+216*scale,cyan,true)
    if outside then
        local hint=isElement(trainingBlip) and ' | cyan map marker' or ''
        text(string.format('Anchor: %.0f m away',math.sqrt(east^2+north^2))..hint,x+12*scale,y+238*scale)
    elseif east then
        text(string.format('Offset: E %+.1f m  N %+.1f m',east,north),x+12*scale,y+238*scale)
    end
    text(string.format('%s | %s (%s) | AUTO %s (%s)',state.platform or 'handheld',state.lens or 'Standard',key('gsa_lens'),state.auto and 'ON' or 'OFF',key('gsa_auto')),x+12*scale,y+258*scale,cyan,true)
    text(key('gsa_capture')..' Capture | '..key('gsa_qc')..' QC | '..key('gsa_deliver')..' Deliver',x+12*scale,y+278*scale)
    if state.message and state.message~='' then
        dxDrawText(state.message,x+12*scale,y+298*scale,x+w-12*scale,y+339*scale,white,0.8*scale,'default','left','top',true,true)
    end
end)

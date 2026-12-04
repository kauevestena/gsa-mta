-- Client presentation only. No client-supplied observations or settlement.
local state={active=false}
local show=true
local sight={}
local board={open=false,cursor=1}
local blip,blipKey
-- Client view obstruction is advisory only; never transmitted to server.
setTimer(function()
    sight={}
    if not show or not state.active or getElementDimension(localPlayer)~=state.dimension
        or getElementInterior(localPlayer)~=state.interior then return end
    local x,y,z=getCameraMatrix()
    local ignored=getPedOccupiedVehicle(localPlayer) or localPlayer
    for _,t in ipairs(state.targets or {}) do
        if (x-t.x)^2+(y-t.y)^2+(z-t.z)^2<=60^2 then
            sight[t.id]=isLineOfSightClear(x,y,z,t.x,t.y,t.z,true,true,false,true,false,false,false,ignored)
        end
    end
end,500,0)
local function request(action,argument)
    triggerServerEvent('gsa:surveyAction',resourceRoot,action,argument)
end
-- One map blip for the selected contract's site while it has not started.
local function updateBlip()
    local site=state.site
    local wanted=site and (site.name..site.x..site.y) or nil
    if wanted==blipKey then return end
    if blip then destroyElement(blip);blip=nil end
    blipKey=wanted
    if site then blip=createBlip(site.x,site.y,0,41) end
end
-- Board rows: contracts first, then equipment.
local function rows()
    local out={}
    for _,c in ipairs(state.board or {}) do out[#out+1]={kind='contract',item=c} end
    for _,e in ipairs(state.shop or {}) do out[#out+1]={kind='equipment',item=e} end
    return out
end
local function move(step)
    local n=#rows()
    if n==0 then return end
    board.cursor=(board.cursor-1+step)%n+1
end
local function up() move(-1) end
local function down() move(1) end
local function setBoard(open)
    if board.open==open then return end
    board.open=open
    if open then
        bindKey('arrow_u','down',up);bindKey('arrow_d','down',down)
        request('sync')
    else
        unbindKey('arrow_u','down',up);unbindKey('arrow_d','down',down)
    end
end
local function choose()
    local row=rows()[board.cursor]
    if not row then return end
    if row.kind=='contract' then request('accept',row.item.id) else request('buy',row.item.id) end
end
-- Contract weather: the engine fog follows the contract's visibility and is
-- restored when the contract has none (or the resource stops).
local fogged=false
local function applyFog(fog)
    if fog and fog.visibility_m then
        setFogDistance(fog.visibility_m);fogged=true
    elseif fogged then
        resetFogDistance();fogged=false
    end
end
addEventHandler('onClientResourceStop',resourceRoot,function() applyFog(nil) end)
addEvent('gsa:surveySnapshot',true)
addEventHandler('gsa:surveySnapshot',resourceRoot,function(view)
    if source==resourceRoot and type(view)=='table' then
        state=view
        applyFog(view.fog)
        if board.cursor>#rows() then board.cursor=1 end
        updateBlip()
    end
end,false)
-- Named commands let players rebind keys in MTA Settings > Binds. Defaults avoid
-- MTA's console (F8) and the stock play gamemode: freeroam F1/F2/J, radio F3,
-- scoreboard settings F7, help manager F9 and handling editor B.
local controls={
    {command='gsa_start',key='F5',label='Start/Select',action=function()
        if board.open then choose() else request('start') end
    end},
    {command='gsa_capture',key='c',label='Capture',action=function() if state.active then request('capture') end end},
    {command='gsa_lens',key='l',label='Lens',action=function() if state.active then request('lens') end end},
    {command='gsa_qc',key='F6',label='QC',action=function() request('status') end},
    {command='gsa_deliver',key='F10',label='Deliver',action=function() if state.active then request('deliver') end end},
    {command='gsa_auto',key='k',label='Auto',action=function() if state.active then request('auto') end end},
    {command='gsa_board',key='i',label='Contracts',action=function() setBoard(not board.open) end},
    {command='gsa_hud',key='F4',label='HUD',action=function() show=not show end}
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
local compass={'N','NE','E','SE','S','SW','W','NW'}
local function bearing(dx,dy)
    local a=math.deg(math.atan2(dx,dy))%360
    return compass[math.floor((a+22.5)/45)%8+1]
end
local facingName={N='north',E='east',S='south',W='west',NE='north-east',NW='north-west',SE='south-east',SW='south-west'}
local statusColor={delivered={105,230,160},active={105,215,245},available={235,245,250},locked={120,132,140}}

local function drawBoard(sw,sh,scale)
    local list=rows()
    local w=420*scale
    local x=sw-w-24*scale
    local h=(118+#list*22+90)*scale
    local y=math.max(10*scale,(sh-h)/2)
    local white=rgba(235,245,250);local cyan=rgba(105,215,245)
    dxDrawRectangle(x,y,w,h,rgba(12,22,32,235))
    dxDrawRectangle(x,y,w,3*scale,cyan)
    local function line(t,yy,color,bold,align)
        dxDrawText(t,x+14*scale,yy,x+w-14*scale,yy+20*scale,color or white,scale,bold and 'default-bold' or 'default',align or 'left')
    end
    line('CONTRACT BOARD',y+10*scale,cyan,true)
    line(string.format('Balance %d Coords',state.balance or 0),y+10*scale,white,true,'right')
    local rowY=y+38*scale
    local selected
    for i,row in ipairs(list) do
        if i==1 then line('Contracts',rowY,cyan);rowY=rowY+20*scale end
        if row.kind=='equipment' and (i==1 or list[i-1].kind~='equipment') then
            rowY=rowY+6*scale;line('Equipment',rowY,cyan);rowY=rowY+20*scale
        end
        local item=row.item
        if i==board.cursor then
            selected=row
            dxDrawRectangle(x+8*scale,rowY-1*scale,w-16*scale,20*scale,rgba(40,70,86))
        end
        local text,detail,color
        if row.kind=='contract' then
            local c=statusColor[item.status] or statusColor.available
            color=rgba(c[1],c[2],c[3])
            text=item.title
            detail=item.stars and string.format('%d C | %d stars',item.payment,item.stars)
                or string.format('%d C | %s',item.payment,item.status)
        else
            color=item.owned and rgba(105,230,160) or white
            text=item.name
            detail=item.owned and 'owned' or string.format('%d C',item.price)
        end
        line(text,rowY,color,i==board.cursor)
        line(detail,rowY,color,false,'right')
        rowY=rowY+22*scale
    end
    rowY=rowY+6*scale
    if selected and selected.kind=='contract' then
        local item=selected.item
        local where='Site: '..(item.site or 'Anywhere')
        if item.status=='locked' and item.requires then where='Requires: '..item.requires end
        line(where,rowY,cyan)
        dxDrawText(item.brief or '',x+14*scale,rowY+20*scale,x+w-14*scale,rowY+56*scale,white,0.85*scale,'default','left','top',true,true)
    elseif selected then
        line(selected.item.owned and 'Already owned.' or 'Coords are earned by delivering contracts.',rowY,cyan)
    end
    -- PLAY-04: same objectives, QC and pay; the calm variant has no interruptions.
    line(string.format('Variant: %s (/gsacalm to switch)',state.calm and 'calm' or 'hazardous'),y+h-44*scale,cyan)
    line('ARROWS select | '..key('gsa_start')..' accept / buy | '..key('gsa_board')..' close',y+h-24*scale,white,false)
end

-- World overlays for the virtual scene: presentation only, not visibility.
local d=math.sqrt(0.5)
local normals={N={0,1},E={1,0},S={0,-1},W={-1,0},NE={d,d},NW={-d,d},SE={d,-d},SW={-d,-d}}
local function line(a,b,color,width) dxDrawLine3D(a[1],a[2],a[3],b[1],b[2],b[3],color,width or 2) end
local function drawPanel(t,covered,color)
    local n=normals[t.facing or 'S']
    local h={-n[2],n[1]} -- viewer's right when facing the panel
    for id=1,4 do
        local a=(id-1)%2-0.5
        local b=math.floor((id-1)/2)-0.5
        local cx,cy,cz=t.x+h[1]*a,t.y+h[2]*a,t.z+b
        local function corner(u,v) return {cx+h[1]*u,cy+h[2]*u,cz+v} end
        local c1,c2,c3,c4=corner(-0.5,-0.5),corner(0.5,-0.5),corner(0.5,0.5),corner(-0.5,0.5)
        local cellColor=covered[id] and color.done or color.gap
        line(c1,c2,cellColor);line(c2,c3,cellColor);line(c3,c4,cellColor);line(c4,c1,cellColor)
    end
    -- Short tick from the panel centre toward the side it faces.
    line({t.x,t.y,t.z},{t.x+n[1],t.y+n[2],t.z},color.normal,1)
end
local function drawBox(o,color)
    local lo,hi=o.min,o.max
    local c={}
    for i=0,7 do
        c[i]={i%2==0 and lo[1] or hi[1],math.floor(i/2)%2==0 and lo[2] or hi[2],i<4 and lo[3] or hi[3]}
    end
    for _,e in ipairs({{0,1},{1,3},{3,2},{2,0},{4,5},{5,7},{7,6},{6,4},{0,4},{1,5},{2,6},{3,7}}) do
        line(c[e[1]],c[e[2]],color)
    end
end
local function drawWorld(px,py,pz)
    local colors={done=tocolor(105,230,160,220),gap=tocolor(255,190,90,220),normal=tocolor(105,215,245,200),
        pit=tocolor(240,90,80,220)}
    for _,t in ipairs(state.targets or {}) do
        if distance(px,py,pz,t.x,t.y,t.z)<=80 then
            if t.kind=='square' then
                -- Pavement square painted on the road; a cross marks a measured pit.
                local h=(t.size or 1.6)/2
                local z=t.z+0.05
                local color=t.complete and colors.done or colors.gap
                local c={{t.x-h,t.y-h,z},{t.x+h,t.y-h,z},{t.x+h,t.y+h,z},{t.x-h,t.y+h,z}}
                for i=1,4 do line(c[i],c[i%4+1],color) end
                if t.detected then line(c[1],c[3],colors.pit,1);line(c[2],c[4],colors.pit,1) end
            else
                local covered={}
                for _,id in ipairs(t.cells or {}) do covered[id]=true end
                drawPanel(t,covered,colors)
            end
        end
    end
    local red=tocolor(240,90,80,200)
    for _,o in ipairs(state.obstructions or {}) do
        if distance(px,py,pz,o.min[1],o.min[2],o.min[3])<=80 then drawBox(o,red) end
    end
    -- LiDAR points (a server LOD subset): short ticks, brighter for stronger returns.
    for _,pt in ipairs(state.points or {}) do
        if distance(px,py,pz,pt[1],pt[2],pt[3])<=60 then
            local i=pt[4] or 128
            line({pt[1],pt[2],pt[3]-0.05},{pt[1],pt[2],pt[3]+0.05},tocolor(80+i*0.6,160+i*0.35,255,230),3)
        end
    end
    local hz=state.hazard
    if hz and not state.calm and hz.phase~='cleared' and distance(px,py,pz,(hz.x1+hz.x2)/2,(hz.y1+hz.y2)/2,hz.z)<=100 then
        -- Exposed zone of the hazardous variant: a ground outline.
        local orange=tocolor(255,120,60,170)
        local corners={{hz.x1,hz.y1},{hz.x2,hz.y1},{hz.x2,hz.y2},{hz.x1,hz.y2}}
        for i,c in ipairs(corners) do
            local d=corners[i%4+1]
            line({c[1],c[2],hz.z+0.15},{d[1],d[2],hz.z+0.15},orange,2)
        end
    end
    local amber=tocolor(255,190,90,160)
    for _,o in ipairs(state.outages or {}) do
        if distance(px,py,pz,(o.x1+o.x2)/2,(o.y1+o.y2)/2,o.z)<=100 then
            -- Footprint on the ground, overpass deck above and corner posts.
            local corners={{o.x1,o.y1},{o.x2,o.y1},{o.x2,o.y2},{o.x1,o.y2}}
            for i,c in ipairs(corners) do
                local d=corners[i%4+1]
                line({c[1],c[2],o.z+0.1},{d[1],d[2],o.z+0.1},amber)
                line({c[1],c[2],o.z+5},{d[1],d[2],o.z+5},amber)
                line({c[1],c[2],o.z+0.1},{c[1],c[2],o.z+5},amber,1)
            end
        end
    end
    local mark=state.ppk
    if mark and distance(px,py,pz,mark.x,mark.y,mark.z)<=100 then
        -- Survey mark (cyan cross); once set up, a tripod with the base receiver.
        local cyan=tocolor(105,215,245,220)
        local z=mark.z+0.05
        line({mark.x-0.5,mark.y,z},{mark.x+0.5,mark.y,z},cyan)
        line({mark.x,mark.y-0.5,z},{mark.x,mark.y+0.5,z},cyan)
        if mark.base then
            local top={mark.x,mark.y,mark.z+1.6}
            for _,leg in ipairs({{0.5,0},{-0.25,0.43},{-0.25,-0.43}}) do
                line({mark.x+leg[1],mark.y+leg[2],mark.z},top,cyan,1)
            end
        end
        local sx,sy=getScreenFromWorldPosition(mark.x,mark.y,mark.z+2)
        if sx and sy then
            dxDrawText(mark.base and string.format('GNSS BASE | logging %d s',mark.logging_s or 0) or 'SURVEY MARK | /gsabase on foot',
                sx-120,sy,sx+120,sy+20,cyan,1,'default-bold','center')
        end
    end
end
addEventHandler('onClientRender',root,function()
    if not show then return end
    if state.active and getElementDimension(localPlayer)==state.dimension
        and getElementInterior(localPlayer)==state.interior then
        drawWorld(getElementPosition(localPlayer))
    end
    local sw,sh=guiGetScreenSize()
    local scale=math.max(0.65,math.min(1.2,sw/1280,sh/720))
    if board.open then drawBoard(sw,sh,scale) end
    local bg=rgba(12,22,32,225);local white=rgba(235,245,250)
    local cyan=rgba(105,215,245);local green=rgba(105,230,160);local amber=rgba(255,190,90)
    local w=330*scale
    local x=18*scale
    local function text(t,xx,yy,color,bold)
        dxDrawText(t,xx,yy,xx+w,yy+20*scale,color or white,scale,bold and 'default-bold' or 'default')
    end
    local px,py,pz=getElementPosition(localPlayer)
    local contract=state.contract or {title='Facade training',training=true}
    if not state.active then
        dxDrawRectangle(x,sh-94*scale,w,72*scale,bg)
        text('GSA | Mobile mapping',x+10*scale,sh-89*scale,cyan,true)
        if state.balance then
            dxDrawText(string.format('%d Coords',state.balance),x,sh-89*scale,x+w-10*scale,sh-69*scale,white,scale,'default-bold','right')
        end
        local where=''
        if state.site then
            where=string.format(' | %s %.0f m %s',state.site.name,distance(px,py,0,state.site.x,state.site.y,0),bearing(state.site.x-px,state.site.y-py))
        end
        text(contract.title..where,x+10*scale,sh-67*scale)
        text(key('gsa_start')..'  Start / restore    '..key('gsa_board')..'  Contracts    '..key('gsa_hud')..'  Hide',x+10*scale,sh-45*scale)
        return
    end
    local targets=state.targets or {}
    local lidar=state.lidar
    -- Rows tighten beyond six panels so twelve still fit a 720p screen.
    local rowH=#targets>6 and 16 or 20
    local extra=math.max(0,#targets*rowH-60)
    local y=sh-(358+extra)*scale
    local function at(offset) return y+(offset+extra)*scale end
    dxDrawRectangle(x,y,w,(340+extra)*scale,bg)
    dxDrawRectangle(x,y,w,3*scale,cyan)
    text(contract.training and 'MMS / FACADE TRAINING' or 'MMS / '..string.upper(contract.title),x+12*scale,y+10*scale,cyan,true)
    local nav=state.nav
    local speed=0
    local vehicle=getPedOccupiedVehicle(localPlayer)
    if vehicle then
        local vx,vy,vz=getElementVelocity(vehicle)
        speed=math.sqrt(vx*vx+vy*vy+vz*vz)*50
    end
    if lidar then
        local limit=lidar.speed_hint or 11
        local mode=not lidar.owned and 'not owned' or (lidar.scanning and string.format('SCANNING %d lines/s',lidar.line_hz or 20) or 'off')
        -- Integrated contracts add the pose source and its uncertainty.
        local pose,poseOk='',true
        if nav then
            local source={gnss='GNSS',dead_reckoning='OUTAGE',initializing='no fix',no_unit='no nav unit',autonomous='autonomous GNSS'}
            pose=' | pose '..(source[nav.mode] or nav.mode)..(nav.sigma_m and string.format(' %.2f m',nav.sigma_m) or '')
            poseOk=nav.sigma_m~=nil and nav.sigma_m<=nav.limit_m
        end
        text(string.format('Profiler: %s | %.0f km/h',mode,speed*3.6)..pose,x+12*scale,y+30*scale,
            lidar.scanning and speed<=limit and poseOk and green or amber)
    elseif nav then
        local navText={gnss='GNSS + IMU/DMI',autonomous='autonomous GNSS + IMU/DMI',dead_reckoning='GNSS OUTAGE: dead reckoning',
            initializing='waiting for GNSS fix',no_unit='no navigation unit'}
        local sigma=nav.sigma_m and string.format(' %.2f m',nav.sigma_m) or ''
        local good=nav.mode=='gnss' and nav.sigma_m and nav.sigma_m<=nav.limit_m
        text('Pose: '..(navText[nav.mode] or nav.mode)..sigma,x+12*scale,y+30*scale,good and green or amber)
    else
        text('Synthetic targets | ideal platform pose',x+12*scale,y+30*scale)
    end
    local reconstructed=state.reconstructed or 0
    local features=state.features or #targets
    if features<1 then features=3 end
    dxDrawRectangle(x+12*scale,y+55*scale,w-24*scale,8*scale,rgba(50,67,76))
    local progress=lidar and (state.coverage or 0) or reconstructed/features
    dxDrawRectangle(x+12*scale,y+55*scale,(w-24*scale)*progress,8*scale,green)
    local calib=state.calibration
    if calib then
        text(string.format('%d returns | %d passes (need %d)',lidar.returns or 0,calib.passes or 0,calib.min_passes or 3),x+12*scale,y+70*scale,white,true)
    elseif lidar then
        local unusable=(lidar.uncertain or 0)>0 and string.format(' | %d unusable',lidar.uncertain) or ''
        text(string.format('%d returns | %d lines | %d dropped',lidar.returns or 0,lidar.lines or 0,lidar.dropped or 0)..unusable,
            x+12*scale,y+70*scale,white,true)
    else
        text(string.format('%d/%d reconstructed    %d observations',reconstructed,features,state.total or 0),x+12*scale,y+70*scale,white,true)
    end
    local pave=state.pavement
    if calib then
        text(string.format('Control panels fitted: %d/%d | two speeds',state.area_m2 or 0,state.required_area_m2 or 0),x+12*scale,y+90*scale,cyan,true)
    elseif pave then
        text(string.format('Squares sampled: %d/%d | lines %.2f m apart or closer',state.area_m2 or 0,state.required_area_m2 or 0,
            pave.max_line_spacing or 0.25),x+12*scale,y+90*scale,cyan,true)
    elseif lidar then
        text(string.format('Area: %.0f%% (%d/%d m2) | need 90%% at %d/m2',(state.coverage or 0)*100,state.area_m2 or 0,state.required_area_m2 or 0,lidar.min_density or 0),x+12*scale,y+90*scale,cyan,true)
    elseif state.coverage_required then
        text(string.format('Area: %.0f%% (%d/%d m2) | need 90%%',(state.coverage or 0)*100,state.area_m2 or 0,state.required_area_m2 or 12),x+12*scale,y+90*scale,cyan,true)
    else text('Legacy training: feature-only QC',x+12*scale,y+90*scale) end
    local same=getElementDimension(localPlayer)==state.dimension and getElementInterior(localPlayer)==state.interior
    if state.coverage_required then
        text('Hollow = gap | as seen facing the panel',x+12*scale,y+108*scale)
    end
    local unseenNorth=false
    for i,t in ipairs(targets) do
        local color=t.complete and green or (t.count>0 and amber or white)
        local status=t.complete and '3D ready' or (t.count>0 and 'More parallax' or 'Not captured')
        if calib then status=t.complete and 'Fitted' or (t.count>0 and 'Few returns' or 'No returns')
        elseif t.kind=='square' then
            status=t.complete and (t.detected and string.format('Pit %.1f cm',(t.depth or 0)*100) or 'Sound')
                or (t.count>0 and 'Thin' or 'No returns')
        elseif lidar then status=t.complete and 'Dense' or (t.count>0 and 'Thin' or 'No returns') end
        if t.count==0 and t.facing=='N' then unseenNorth=true end
        local rowY=y+(128+(i-1)*rowH)*scale
        local label=string.upper(t.id)..'  '..status
        if t.facing and t.facing~='S' then label=label..' | faces '..facingName[t.facing] end
        if t.material=='dark' then label=label..' | dark' end
        if calib then label=label..string.format(' | %d returns',t.count or 0)
        elseif t.kind=='square' then
            label=label..(t.spacing and string.format(' | %d lines, %.2f m apart',t.lines or 0,t.spacing) or ' | no lines')
        elseif lidar then label=label..string.format(' | min %d/m2',t.density or 0) end
        if state.coverage_required then
            local covered={}
            for _,id in ipairs(t.cells) do covered[id]=true end
            -- IDs 1/2 are lower left/right as seen facing the panel; 3/4 are upper.
            for id=1,4 do
                local cellX=x+(12+(id-1)%2*9)*scale
                local cellY=rowY+(1-math.floor((id-1)/2))*math.min(9,rowH/2)*scale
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
            local sx,sy=getScreenFromWorldPosition(t.x,t.y,t.z)
            if sx and sy then
                dxDrawRectangle(sx-5*scale,sy-5*scale,10*scale,10*scale,color)
                local blocked=sight[t.id]==false and ' | view blocked' or ''
                dxDrawText(string.format('%s | %.0f m%s',t.id,distance(px,py,pz,t.x,t.y,t.z),blocked),
                    sx-115*scale,sy+8*scale,sx+115*scale,sy+28*scale,color,scale,'default-bold','center')
            end
        end
    end
    for _,o in ipairs(state.outages or {}) do
        local cx,cy=(o.x1+o.x2)/2,(o.y1+o.y2)/2
        if same and distance(px,py,pz,cx,cy,o.z)<=80 then
            -- Virtual GNSS outage zone (an overpass in the teaching scenario).
            local sx,sy=getScreenFromWorldPosition(cx,cy,o.z+4)
            if sx and sy then
                dxDrawText(string.format('GNSS OUTAGE (virtual overpass) | %.0f m',distance(px,py,pz,cx,cy,o.z)),
                    sx-150*scale,sy,sx+150*scale,sy+20*scale,amber,scale,'default-bold','center')
            end
        end
    end
    local qc=state.settled and (state.stars and string.format('Delivered %d stars',state.stars) or 'Delivered')
        or (state.status or 'pending')
    local metric=state.rmse and string.format(lidar and ' | plane RMSE %.3f m' or ' | RMSE %.3f m',state.rmse) or ''
    if calib then
        metric=state.rmse and string.format(' | held-out %.3f m (nominal %.3f)',state.rmse,calib.nominal_rmse or 0)
            or (calib.nominal_rmse and string.format(' | nominal %.3f m',calib.nominal_rmse) or '')
    elseif pave then
        metric=state.rmse and string.format(' | depth RMSE %.3f m (%s)',state.rmse,state.calibration_id or 'nominal') or ''
    elseif lidar and state.calibration_id and state.rmse then
        metric=string.format(' | RMSE %.3f m (%s)',state.rmse,state.calibration_id)
    end
    local ppkv=state.ppk
    if ppkv and ppkv.processed then
        metric=metric..string.format(' | PPK %d/%d fixes',ppkv.paired or 0,(ppkv.paired or 0)+(ppkv.unpaired or 0))
    end
    if lidar and lidar.max_strip_spread then
        metric=metric..(lidar.strip_spread and string.format(' | strips %.3f m',lidar.strip_spread)
            or string.format(' | overlap %d/%d',lidar.overlap_panels or 0,lidar.min_overlap_panels or 0))
    end
    text('QC: '..qc..metric,x+12*scale,at(194),(state.status=='approved' or state.settled) and green or amber,true)
    local guide
    if not same then guide='Return to original interior / dimension.'
    elseif state.settled then
        guide=contract.training and 'Training ledger: '..tostring(state.payment or 0)..' Coords'
            or string.format('Paid %d Coords. %s  Next contract',state.payment or 0,key('gsa_board'))
    elseif state.wasted then guide='Respawn to resume acquisition.'
    elseif state.hazard and state.hazard.phase=='holding' then
        guide=string.format('%s Wait %d s.',state.hazard.text,state.hazard.remaining or 0)
    elseif lidar then
        local limit=math.floor((lidar.speed_hint or 11)*3.6)
        if not lidar.owned then guide='Buy the roof LiDAR profiler ('..key('gsa_board')..').'
        elseif lidar.full then guide='Storage full: deliver, or /gsadiscard twice to start over.'
        elseif state.status=='approved' and not lidar.scanning then
            guide=state.can_save and key('gsa_deliver')..'  Deliver product' or 'Log in to deliver durably.'
        elseif ppkv and not ppkv.base and not lidar.scanning then
            guide=ppkv.owned and 'Walk to the survey mark (cyan cross) and type /gsabase before you drive.'
                or 'Buy the portable GNSS base ('..key('gsa_board')..'): this site has no correction network.'
        elseif state.platform~='car' then guide='Drive a car: the profiler is roof-mounted.'
        elseif nav and nav.mode=='no_unit' then guide='Buy the navigation unit ('..key('gsa_board')..') to georeference the profiler.'
        elseif nav and nav.mode=='initializing' then guide='Hold still in open sky for a GNSS fix.'
        elseif ppkv and lidar.scanning then
            guide='Live fixes are autonomous (about 1 m): returns are georeferenced by PPK after the pass.'
        elseif ppkv and ppkv.processed and (ppkv.unpaired or 0)>0 and state.status~='approved' then
            guide='Fixes without base epochs stay autonomous: drive another pass while the base logs.'
        elseif nav and lidar.scanning and nav.sigma_m and nav.sigma_m>nav.limit_m then
            guide=string.format('Pose past %d cm: these returns are unusable. Keep moving.',math.floor(nav.limit_m*100+0.5))
        elseif state.fog and not lidar.scanning and state.reason=='coverage_limit' and (lidar.returns or 0)>0 then
            guide='Fog swallows echoes from dark walls: drive within 6 m of them.'
        elseif not lidar.scanning and state.reason=='coverage_limit' and (lidar.uncertain or 0)>0 then
            guide='Returns lost to pose drift: cross the outage without slowing.'
        elseif not lidar.scanning and state.reason=='overlap_limit' then
            guide=string.format('Too little overlap: drive another pass below %d km/h.',limit)
        elseif pave and not lidar.scanning and state.reason=='coverage_limit' and (lidar.returns or 0)>0 then
            guide=string.format('Thin squares: drive over them below %d km/h, or add a pass.',limit)
        elseif pave and not lidar.scanning and state.reason=='missed_defect' then
            guide='The audit found a pit you missed: drive slower over the squares.'
        elseif pave and not lidar.scanning and state.reason=='false_defect' then
            guide='A sound square looks pitted: passes disagree. Calibrate the profiler first.'
        elseif pave and not lidar.scanning and state.reason=='depth_limit' then
            guide='Pit depths too uncertain: add a slow pass.'
        elseif not lidar.scanning and state.reason=='strip_spread_limit' then
            guide='Passes disagree: /gsadiscard twice and drive again.'
        elseif calib and lidar.scanning then guide='Drive along the field; switch off ('..key('gsa_capture')..') to end the pass.'
        elseif calib and state.reason=='unobservable' then
            guide='Cannot separate '..table.concat(calib.weak or {},' / ')..': drive a pass at another speed.'
        elseif calib and state.reason=='heldout_residual' then guide='The last pass disagrees: drive one more clean pass.'
        elseif calib and state.reason=='heldout_too_small' then guide='Last pass too short: drive a full pass past the panels.'
        elseif calib and (calib.passes or 0)>0 then
            guide=string.format('Pass %d done: %s for another, at a different speed.',calib.passes,key('gsa_capture'))
        elseif not lidar.scanning then
            guide=(lidar.returns or 0)==0 and key('gsa_capture')..'  Start profiler, then drive past the panels'
                or key('gsa_capture')..'  Resume profiler for thin or empty cells'
        elseif state.status=='approved' then guide=key('gsa_capture')..'  Stop profiler, then deliver'
        elseif pave then guide=string.format('Drive below %d km/h along the lanes, over the squares.',limit)
        else guide=string.format('Drive below %d km/h past each facade, square to it.',limit) end
    elseif nav and nav.mode=='no_unit' then guide='Buy the navigation unit ('..key('gsa_board')..') to georeference images.'
    elseif nav and nav.mode=='initializing' then guide='Hold still in open sky for a GNSS fix.'
    elseif nav and nav.sigma_m and nav.sigma_m>nav.limit_m then guide='Pose too uncertain: drive back into GNSS coverage.'
    elseif unseenNorth and state.platform=='handheld' then
        guide='Handheld camera faces north. Mount it on a vehicle for north-facing panels.'
    elseif state.reason=='coverage_limit' then
        guide=state.lens=='Standard' and 'Make a wider pass or try the wide lens ('..key('gsa_lens')..').' or 'Make a wider pass facing the hollow cells.'
    elseif state.reason=='rmse_limit' then guide='Position error too high. Recheck viewpoints.'
    elseif state.reason=='image_quality' then guide='Image quality too low. Recollect clear views.'
    elseif state.status=='approved' then guide=state.can_save and key('gsa_deliver')..'  Deliver product' or 'Log in to deliver durably.'
    elseif (state.total or 0)==0 then guide=key('gsa_capture')..'  Capture from the starting area'
    else guide='Move 2+ m along the facade and capture again.' end
    text(guide,x+12*scale,at(216),cyan,true)
    if same and state.anchor and not state.settled then
        local ax,ay=state.anchor[1],state.anchor[2]
        text(string.format('Offset: E %+.1f m  N %+.1f m',px-ax,py-ay),x+12*scale,at(238))
        -- SCI-04 quote: what delivering now would pay.
        if state.quote then
            dxDrawText(string.format('%d stars | %d C',state.quote.stars,state.quote.payment),x,at(238),x+w-12*scale,at(258),
                green,scale,'default-bold','right')
        end
    end
    if lidar then
        text(string.format('%s | PROFILER %s (%s) | storage %d%%',state.platform or 'handheld',lidar.scanning and 'ON' or 'OFF',
            key('gsa_capture'),math.floor(100*(lidar.returns or 0)/(lidar.capacity or 1))),x+12*scale,at(258),cyan,true)
        text(key('gsa_capture')..' Profiler | '..key('gsa_qc')..' QC | '..key('gsa_deliver')..' Deliver',x+12*scale,at(278))
    else
        text(string.format('%s | %s (%s) | AUTO %s (%s)',state.platform or 'handheld',state.lens or 'Standard',key('gsa_lens'),state.auto and 'ON' or 'OFF',key('gsa_auto')),x+12*scale,at(258),cyan,true)
        text(key('gsa_capture')..' Capture | '..key('gsa_qc')..' QC | '..key('gsa_deliver')..' Deliver',x+12*scale,at(278))
    end
    if state.message and state.message~='' then
        dxDrawText(state.message,x+12*scale,at(298),x+w-12*scale,at(339),white,0.8*scale,'default','left','top',true,true)
    end
end)

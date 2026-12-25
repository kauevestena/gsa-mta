-- Disposable keyboard rehearsal over a scale drawing, not a GTA-world
-- mission. Never moves the local ped, creates a vehicle or calls the server.
local Park, Clock = GSA.park_sprint, GSA.park_preview_clock
local rider, layout
local records, known_best, best_saved, submitted
local record_mode = 'bicycle'

local function record_path(mode, slot)
    return ('@gsa-park-practice-v1-%s-%d.txt'):format(mode,slot)
end

local function read_record(mode, slot)
    local path = record_path(mode,slot)
    if type(fileExists)~='function' then return false end
    if not fileExists(path) then return nil end
    local stream = fileOpen(path,true)
    if not stream then return false end
    local size = fileGetSize(stream)
    local packet
    if type(size)~='number' or size<0 then packet=false
    elseif size>96 or size==0 then packet=''
    else
        packet=fileRead(stream,size)
        if type(packet)~='string' or #packet~=size then packet=false end
    end
    if not fileClose(stream) then return false end
    return packet
end

local function write_record(mode, slot, packet)
    local path = record_path(mode,slot)
    local stream = fileCreate(path)
    if not stream then return false end
    local written = fileWrite(stream,packet)
    local flushed = fileFlush(stream)
    local closed = fileClose(stream)
    return written==#packet and flushed==true and closed==true
end
local keymap = {w=true,s=true,a=true,d=true,space=true,r=true,backspace=true}
local status = {
    ready='Cross the start eastbound to begin.', riding='Keep both head angles within 5 degrees.',
    missed_gate='Missed a gate. Press R to retry.', left_course='Left the lane. Press R to retry.',
    unsteady='Need 95% steady. Press R to retry.', finished='Finished. Press R to retry.',
}
local title, help = 'Gimbalina’s Park Sprint', 'W/S Pedal or reverse  |  A/D Steer  |  Space Brake  |  R Retry  |  Backspace Close'

local function ui_owns_keys()
    return isMTAWindowFocused() and not isMTAWindowActive()
end

local function key(button, pressed)
    if not rider or not keymap[button] or not ui_owns_keys() then return end
    if pressed then cancelEvent() end -- MTA key releases cannot be cancelled.
    if button == 'backspace' then
        if pressed then rider,layout = nil,nil end
    elseif button == 'r' then
        if pressed then rider.retry(); submitted=false end
    else
        rider.input(button,pressed)
    end
end

local function pre_render(ms)
    if not rider then return end
    if isPedInVehicle(localPlayer) or isPedDead(localPlayer) then rider,layout=nil,nil; return end
    rider.frame(ms,ui_owns_keys())
    if not submitted then
        local score = rider.score()
        if score.state=='finished' then
            submitted=true
            records.submit(record_mode,score)
            known_best,best_saved=records.best(record_mode)
        end
    end
end

local function draw()
    if not rider or not ui_owns_keys() then return end
    local sw,sh = guiGetScreenSize()
    local y,h = sh*0.22, sh*0.55
    local w = math.min(sw*0.94, h*3.65)
    local x = (sw-w)/2
    local scale = math.min(w/232, h/65)
    local ox,oy = x+(w-232*scale)/2+18*scale, y+h*0.56
    local function pos(e,n) return ox+e*scale, oy-n*scale end
    local ink, land = tocolor(14,22,26,248), tocolor(38,62,53)
    local chalk, active, pale = tocolor(117,173,159), tocolor(255,194,84), tocolor(240,233,216)
    local report = rider.score()
    local pose = rider.pose()
    local px,py = pos(pose[1],pose[2])
    dxDrawRectangle(x,y,w,h,ink)
    local size = math.max(0.70,math.min(1.4,sw/1060))
    dxDrawText(title..'  |  Closed-course diagram',x+12,y+7,x+w-12,y+h*0.15,pale,size,'default-bold')
    -- Match the original HUD: round down, never turn a near miss into 95%.
    local steady = report.samples>0 and math.floor(100*report.stable/report.samples+1e-9) or 0
    local running = ('%s   %d/%d lines   %.2f s   %d%% steady (95%% needed) %s'):format(
        status[report.state] or 'Attempt ended.',report.gate,#layout.gates,report.seconds,steady,
        report.medal ~= 'none' and (' | '..report.medal:upper()) or '')
    dxDrawText(running,x+12,y+h*0.16,x+w-12,y+h*0.27,chalk,size,'default')
    if report.state=='ready' or report.state=='riding' then
        local pick = report.gate+1
        local next_line = layout.gates[pick]
        if next_line then
            local label = next_line.role=='start' and 'Start' or
                (next_line.role=='finish' and 'Finish' or ('Gate '..(pick-1)))
            local lateral = pose[2]-next_line.center[2]
            local drift = math.abs(lateral)<0.05 and 'aligned' or
                ('%.1f m %s of centre'):format(math.abs(lateral), lateral>0 and 'north' or 'south')
            local ahead = next_line.center[1]-pose[1]
            local along = math.abs(ahead)<0.05 and 'at the line' or
                ('%.1f m %s'):format(math.abs(ahead), ahead>0 and 'ahead' or 'behind')
            dxDrawText(('Next: %s  |  %s  |  %s'):format(label,along,drift),
                x+12,y+h*0.26,x+w-12,y+h*0.37,pale,size,'default')
        end
    elseif report.state=='missed_gate' then
        local miss = rider.missed_gate()
        local line = miss and layout.gates[miss.index]
        if line then
            local label = line.role=='finish' and 'Finish' or ('Gate '..(miss.index-1))
            local outside = math.abs(miss.offset)-miss.half_width
            local distance = outside<0.01 and '<0.01 m' or ('%.2f m'):format(outside)
            local direction = miss.offset>0 and 'north' or 'south'
            dxDrawText(('%s crossing: %s outside the %s edge (±%.2f m).'):format(
                label,distance,direction,miss.half_width),
                x+12,y+h*0.26,x+w-12,y+h*0.37,pale,size,'default')
        end
    end
    local left,top = pos(-12,layout.corridor_north_limit_m)
    dxDrawRectangle(left,top,221*scale,2*layout.corridor_north_limit_m*scale,land)
    for i,gate in ipairs(layout.gates) do
        local gx,gy = pos(gate.center[1],gate.center[2])
        if i>1 then
            local last = layout.gates[i-1].center
            local a,b = pos(last[1],last[2])
            dxDrawLine(a,b,gx,gy,tocolor(75,99,87),layout.paint_width_m*scale)
        end
    end
    for i,gate in ipairs(layout.gates) do
        local gx,gy = pos(gate.center[1],gate.center[2])
        local half = layout.scored_half_width_m * scale
        dxDrawLine(gx,gy-half,gx,gy+half,i==report.gate+1 and active or chalk,math.max(2,scale*0.46))
    end
    for _,stall in ipairs(layout.stalls) do
        local sx,sy = pos(stall.center[1],stall.center[2])
        local s = math.max(32,29*scale)
        dxDrawText(stall.label,sx-s,sy+2,sx+s,sy+18,pale,math.min(size,0.82),'default','center')
    end
    -- Clamp only the display after a failed run, never the scoring pose.
    px,py = math.max(x+5,math.min(x+w-5,px)), math.max(y+5,math.min(y+h-5,py))
    if report.state=='ready' or report.state=='riding' then
        -- Local east points right, north points up. Camera coordinates
        -- only; no predictions or marks in the measurement reducer.
        local ux,uy = math.cos(pose[3]),-math.sin(pose[3])
        local function arrow_point(along,cross)
            return math.max(x+2,math.min(x+w-2,px+along*ux-cross*uy)),
                math.max(y+2,math.min(y+h-2,py+along*uy+cross*ux))
        end
        local tipx,tipy = arrow_point(13,0)
        local ax,ay = arrow_point(6,-4)
        local bx,by = arrow_point(6,4)
        dxDrawLine(px,py,tipx,tipy,active,2)
        dxDrawLine(tipx,tipy,ax,ay,active,2)
        dxDrawLine(tipx,tipy,bx,by,active,2)
    end
    dxDrawRectangle(px-4,py-4,8,8,active)
    -- Show the exact latest modeled angles used by the scorer,
    -- distinct from the fraction accumulated since the start line.
    if report.gate>0 then
        local pitch,roll = rider.head()
        local level = math.abs(pitch)<=5 and math.abs(roll)<=5
        local sample = ('Last head sample (pitch / roll): %+.1f° / %+.1f°  |  Body bank: %+.1f°'):format(pitch,roll,rider.body_bank())
        dxDrawText(sample,x+12,y+h*0.84,x+w-12,y+h*0.90,level and chalk or active,math.min(size,0.95),'default')
    end
    if known_best then
        local best = ('Practice best: %.2f s%s'):format(known_best,best_saved and '' or ' (this session only)')
        dxDrawText(best,x+12,y+h*0.77,x+w-12,y+h*0.83,pale,math.min(size,0.95),'default')
    elseif report.state~='riding' then
        -- Original quick-start HUD shows the gold target when no best exists,
        -- on the grid and at the result. It is not a new score criterion.
        local gold = GSA.park_sprint.medal_limits(record_mode)
        dxDrawText(('Gold target: %.2f s'):format(gold),x+12,y+h*0.77,x+w-12,y+h*0.83,
            pale,math.min(size,0.95),'default')
    end
    dxDrawText(help,x+12,y+h*0.91,x+w-12,y+h-6,pale,math.min(size,1),'default')
end

addCommandHandler('gsaparkpreview',function(...)
    if select('#',...) ~= 1 then return end
    if rider then rider,layout=nil,nil; return end
    if isPedInVehicle(localPlayer) or isPedDead(localPlayer) then
        outputChatBox('[GSA] Open Park Sprint on foot.',230,200,120)
        return
    end
    records = records or GSA.park_practice_records.new(read_record,write_record)
    known_best,best_saved=records.best(record_mode)
    submitted=false
    layout, rider = Park.course_layout(), Clock.new()
end)
addEventHandler('onClientKey',root,key)
addEventHandler('onClientPreRender',root,pre_render)
addEventHandler('onClientRender',root,draw)
addEventHandler('onClientMTAFocusChange',root,function()
    if rider then rider.clear_input() end
end)

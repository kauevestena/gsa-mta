-- Trusted server map declarations and private course-mount requests only.
-- Never accept an anchor, mount acknowledgement or survey evidence from a client.
local M={}
GSA.bus_course_host=M
local Adapter,Routes,Field=GSA.bus_lane_adapter,GSA.bus_route_declaration,GSA.bus_field_host
local layouts,dimensions,players={},{},{}
local function copy(p)return {p[1],p[2],p[3]} end
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function point(p)return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3]) end
function M.configure(dimension,corner,portEnd,waterfrontEnd,upload_anchors)
    if not finite(dimension) or dimension%1~=0 or dimension<1 or dimension>65535
        or dimensions[dimension] or not point(corner) or not point(portEnd) or not point(waterfrontEnd) then return nil end
    -- The native client kit requires these raw level, orthogonal anchors
    -- before it allocates any models. The route declaration alone permits
    -- a looser coordinate roundoff, so it must not be used as mount proof.
    local nx,ny=(portEnd[1]-corner[1])/230,(portEnd[2]-corner[2])/230
    local ex,ey=ny,-nx
    if math.abs(nx*nx+ny*ny-1)>1e-6 or math.abs(portEnd[3]-corner[3])>.001
        or math.abs(waterfrontEnd[1]-corner[1]-230*ex)>.001
        or math.abs(waterfrontEnd[2]-corner[2]-230*ey)>.001
        or math.abs(waterfrontEnd[3]-corner[3])>.001 then return nil end
    local frame=Adapter.new(corner,{nx,ny,(portEnd[3]-corner[3])/230})
    if not frame then return nil end
    local d={id='port_waterfront_bus_corridor',dimension=dimension,interior=0,
        corner=copy(corner),port_end=copy(portEnd),waterfront_end=copy(waterfrontEnd),stops={},upload_anchors=upload_anchors}
    for _,stop in ipairs(GSA.bus_lane.reference_stops()) do
        local region,ordinal=stop.id:match('^bus_stop_(%l+)_(%d%d)$')
        d.stops[stop.id]=Adapter.stop_world(frame,region..'-'..ordinal)
    end
    local route=Routes.declare(d)
    if not route then return nil end
    local handle={}
    local placement={dimension=dimension,corner=d.corner,port=d.port_end,waterfront=d.waterfront_end,route=route}
    layouts[handle],dimensions[dimension]=placement,placement
    return handle
end
function M.unconfigure(handle)
    local p=layouts[handle]
    if not p or p.session then return false end
    layouts[handle],dimensions[p.dimension]=nil,nil
    return true
end
local function release(p,s)
    if p.session~=s then return false end
    if s.field and not s.field.close() then return false end
    p.session=nil
    if players[s.player]==s then players[s.player]=nil end
    if s.requested and isElement(s.player) then
        triggerClientEvent(s.player,'gsa:busCourseUnmount',resourceRoot)
    end
    return true
end
local cancel
function M.open(player,handle,store,done)
    if type(done)~='function' then return false end
    local p=layouts[handle]
    if not p or p.session or players[player] or not isElement(player)
        or getElementType(player)~='player' or getElementDimension(player)~=p.dimension
        or getElementInterior(player)~=0 then done(nil,'invalid_private_course');return false end
    local assignment=GSA.bus_calendar_session.handle(player)
    if not assignment then done(nil,'invalid_assignment');return false end
    local s={player=player,vehicle=getPedOccupiedVehicle(player)}
    p.session,players[player]=s,s
    local finished=false
    local started=Field.open(player,assignment,store,function(lease,reason)
        if finished then return end
        finished=true
        if not lease then release(p,s);done(nil,reason);return end
        s.field=lease
        if s.cancelled or players[player]~=s or p.session~=s or not lease.sample() then
            release(p,s);done(nil,'field_host_changed');return
        end
        -- A successful dispatch means only that the owner was requested
        -- to mount visual assets. It is not proof of client geometry.
        s.requested=triggerClientEvent(player,'gsa:busCourseMount',resourceRoot,
            copy(p.corner),copy(p.port),copy(p.waterfront),p.dimension)==true
        if not s.requested then release(p,s);done(nil,'mount_dispatch_failed');return end
        done({sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.sample()
            if not current then cancel(player);return nil,why end
            current.mount_requested=true
            return current
        end,motion_sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.motion_sample()
            -- A transient invalid pose is not evidence and need not end
            -- an otherwise valid course. It cannot emit a mount or photo.
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,timed_motion_sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.timed_motion_sample()
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,virtual_truth_sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.virtual_truth_sample()
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,modeled_navigation_sample=function(initial,provider)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.modeled_navigation_sample(initial,provider)
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,modeled_course_sweep=function(tick,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            -- The server owns the modeled static geometry. A clear result
            -- does not verify native streaming, traffic or actual imagery.
            local current,why=lease.modeled_reference_sweep(tick,GSA.bus_course_occlusion.adapter(),environment)
            if not current or p.session~=s or players[player]~=s or s.cancelled then
                return nil,why or 'field_host_changed'
            end
            current.source='committed_static_course_geometry_not_native_visibility_or_receipt'
            return current
        end,modeled_course_packet_preview=function(tick,resources,queues,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            -- Connect the owned admission cursor and authored static rays
            -- to the actual modeled packet author without allocating IDs.
            -- Resource/queue/environment rows remain prepared, not native.
            local current,why=lease.modeled_owned_attempt(tick,resources,queues,
                GSA.bus_course_occlusion.adapter(),environment)
            if not current or p.session~=s or players[player]~=s or s.cancelled then
                return nil,why or 'field_host_changed'
            end
            local packet,error=GSA.bus_reference_packet.preview(current.reference,
                current.calendar_bracket_s[2],current.scheduler_tick/30)
            if not packet then return nil,error end
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return {source='committed_owned_static_course_packet_preview_not_photo_or_receipt',
                virtual_tick=current.virtual_tick,scheduler_tick=current.scheduler_tick,
                calendar_bracket_s=current.calendar_bracket_s,navigation_quality=current.navigation_quality,
                packet=packet}
        end,modeled_autonomy_start=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_autonomy_start(function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_autonomy_step=function(index,dt,delta)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_autonomy_step(index,dt,delta,function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_autonomy_status=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_autonomy_status()
        end,modeled_gimbalina_start=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_gimbalina_start(function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_gimbalina_event=function(index,event)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_gimbalina_event(index,event,function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_gimbalina_status=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_gimbalina_status()
        end,modeled_lens_start=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_lens_start(function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_lens_event=function(index,event)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_lens_event(index,event,function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_lens_status=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_lens_status()
        end,modeled_course_admit=function(tick,resources,queues,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            -- Only the authored static geometry is used for modeled
            -- admission. This is a private server method, not a shutter
            -- or native image claim and never a client event.
            return lease.modeled_owned_admit(tick,resources,queues,GSA.bus_course_occlusion.adapter(),environment,
                function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_course_auto_drained_admit=function(tick,resources,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            -- The original city loop calls TryEnqueueSimulatedCapture with
            -- autoDrain=true, so every normal completed attempt leaves its
            -- six per-face queues empty. This private prepared course path
            -- owns those inputs rather than accepting a caller's backlog.
            -- Pending protected-photo storage remains independent.
            local queues={front=0,right=0,back=0,left=0,up=0,down=0}
            return lease.modeled_owned_admit(tick,resources,queues,GSA.bus_course_occlusion.adapter(),environment,
                function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_transfer_status=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.modeled_transfer_status()
            if not current or p.session~=s or players[player]~=s or s.cancelled then
                return nil,why or 'field_host_changed'
            end
            return current
        end,modeled_course_offload=function(batch_id,resources,complete)
            if type(complete)~='function' then return false end
            if p.session~=s or players[player]~=s or s.cancelled then
                complete(nil,'field_host_changed');return false
            end
            return lease.modeled_offload(batch_id,resources,complete,
                function()return p.session==s and players[player]==s and not s.cancelled end)
        end,modeled_reference_sweep=function(tick,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_reference_sweep(tick,occluded,environment)
        end,modeled_reference_attempt=function(tick,resources,states,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_reference_attempt(tick,resources,states,occluded,environment)
        end,modeled_owned_attempt=function(tick,resources,queues,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_owned_attempt(tick,resources,queues,occluded,environment)
        end,modeled_packet_preview=function(tick,resources,states,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_packet_preview(tick,resources,states,occluded,environment)
        end,admission_watermarks=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local marks,why=lease.admission_watermarks()
            if not marks or p.session~=s or players[player]~=s or s.cancelled then
                return nil,why or 'field_host_changed'
            end
            return marks
        end,upload_location=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local witness,why=lease.upload_location()
            if not witness or p.session~=s or players[player]~=s or s.cancelled then
                return nil,why or 'field_host_changed'
            end
            return witness
        end,close=function()return release(p,s)end})
    end,p.route)
    if not started and not finished then finished=true;release(p,s);done(nil,'field_host_failed') end
    return started==true
end
-- Only the registry's active, already-dispatched owner session may
-- supply this readout. It uses native position and committed time,
-- neither a practice frame nor a new clock or sensor sample.
function M.status(player)
    local s=players[player]
    if not s or s.cancelled or not s.requested or not s.field then return nil,'course_unavailable' end
    local current,why=s.field.peek()
    if not current or not current.route or players[player]~=s or s.cancelled or not s.requested then
        return nil,why or 'course_unavailable'
    end
    local route=current.route
    return {source='native_vehicle_position_last_committed_calendar',mount_requested=true,
        reference_enu_m=copy(route.reference_enu_m),in_lane=route.in_lane,lane_open=current.lane_open,
        place_and_time_pass=route.place_and_time_pass,pending_count=current.pending_count}
end
-- Native position and committed assignment only. An upload-location
-- pass is independent of the capture lane window and is not a receipt.
function M.upload_status(player)
    local s=players[player]
    if not s or s.cancelled or not s.requested or not s.field then return nil,'course_unavailable' end
    local field=s.field
    local current,why=field.upload_location()
    if not current or players[player]~=s or s.cancelled or not s.requested or s.field~=field then
        return nil,why or 'course_unavailable'
    end
    local transfer=field.modeled_transfer_status()
    if not transfer or transfer.pending_count~=current.pending_count
        or players[player]~=s or s.cancelled or not s.requested or s.field~=field then
        return nil,'course_unavailable'
    end
    return {source='native_vehicle_original_upload_location_not_custody',
        near=current.near,pending_count=current.pending_count,transfer_state=transfer.state,
        nearest_anchor_id=current.nearest_anchor_id,horizontal_distance_m=current.horizontal_distance_m}
end
local upload_labels={
    en={missing='No verified private course or declared upload anchors.',
        near='Within the original 10 m horizontal upload radius.',far='Outside the original 10 m horizontal upload radius.',
        nearest='Nearest: %s (%.1f m horizontal).',
        pending='Pending records: %d. Location only; no upload or custody receipt.',
        in_flight='Modeled upload in progress; wait for the verified result.',
        retry_required='Prior modeled upload needs reconciliation. Pending data retained.'},
    pt={missing='Nenhum percurso privado verificado ou ponto de envio declarado.',
        near='Dentro do raio horizontal original de 10 m para envio.',far='Fora do raio horizontal original de 10 m para envio.',
        nearest='Mais próximo: %s (%.1f m na horizontal).',
        pending='Registros pendentes: %d. Somente localização; sem envio ou recibo de custódia.',
        in_flight='Envio modelado em andamento; aguarde a verificação.',
        retry_required='Envio modelado anterior precisa de conciliação. Dados pendentes mantidos.'}
}
addCommandHandler('gsabusuploadstatus',function(player,_,language,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local function tell(message)outputChatBox('[GSA Bus] '..message,player,180,230,255)end
    local t=upload_labels[language or 'en']
    if not t or extra~=nil then tell('Use /gsabusuploadstatus [en|pt].');return end
    local row=M.upload_status(player)
    if not row then tell(t.missing);return end
    local names=language=='pt' and {office_entry='Entrada do escritório',unload_point='Ponto sul',
        unload_point_north='Ponto norte',wifi_zone_office='Wi-Fi do escritório'}
        or {office_entry='Office entrance',unload_point='Southern unload',unload_point_north='Northern unload',wifi_zone_office='Office Wi-Fi'}
    local name=names[row.nearest_anchor_id]
    if not name or type(row.horizontal_distance_m)~='number' then tell(t.missing);return end
    tell((row.near and t.near or t.far)..' '..string.format(t.nearest,name,row.horizontal_distance_m)..' '..string.format(t.pending,row.pending_count))
    if t[row.transfer_state] then tell(t[row.transfer_state]) end
end)
local labels={
    en={unavailable='No verified active private course. /gsabuslane remains a separate practice.',
        position='Native vehicle in reference ENU: E %.2f / N %.2f / U %.2f m.',
        lane='Lane position: %s; last committed survey window: %s.',inside='inside',outside='outside',open='open',closed='closed',
        gate='Place and time: %s. Mount requested, not client geometry proof.',pass='pass',fail='fail',
        scope='Pending records: %d. No native capture or delivery approval.'},
    pt={unavailable='Nenhum percurso privado ativo verificado. /gsabuslane é um exercício separado.',
        position='Veículo nativo no ENU de referência: E %.2f / N %.2f / U %.2f m.',
        lane='Posição na faixa: %s; janela registrada: %s.',inside='dentro',outside='fora',open='aberta',closed='fechada',
        gate='Local e horário: %s. Montagem solicitada, sem prova da geometria no cliente.',pass='válidos',fail='inválidos',
        scope='Registros pendentes: %d. Sem validação de coleta nativa ou entrega.'},
}
addCommandHandler('gsabuscourse',function(player,_,language,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local function tell(message)outputChatBox('[GSA Bus] '..message,player,180,230,255)end
    local t=labels[language or 'en']
    if not t or extra~=nil then tell('Use /gsabuscourse [en|pt].');return end
    local row=M.status(player)
    if not row then tell(t.unavailable);return end
    local p=row.reference_enu_m
    tell(string.format(t.position,p[1],p[2],p[3]))
    tell(string.format(t.lane,row.in_lane and t.inside or t.outside,row.lane_open and t.open or t.closed))
    tell(string.format(t.gate,row.place_and_time_pass and t.pass or t.fail))
    tell(string.format(t.scope,row.pending_count))
end)
cancel=function(player)
    local s=players[player]
    if not s then return end
    s.cancelled=true
    -- Geometry is never custody. Remove the private presentation even
    -- when a future nonempty field buffer prevents releasing its lease.
    if s.requested and isElement(player) then
        -- Latch before dispatch so a nested cancellation cannot send a
        -- duplicate unmount. The pending field still owns its lease.
        s.requested=false
        triggerClientEvent(player,'gsa:busCourseUnmount',resourceRoot)
    end
    if s.field then
        for _,p in pairs(layouts) do if p.session==s then return release(p,s) end end
    end
    return false
end

-- A prior native exit may already have unmounted the assets while the
-- nonempty field kept the reservation. Only the exact applied loss,
-- not merely the explosion or an empty-looking client, can finish it.
function M.complete_confirmed_loss(player,vehicle,serial)
    local s=players[player]
    if not s or not s.field or s.vehicle~=vehicle then return false end
    local field=s.field
    if not Field.is_applied_native_loss(player,vehicle,serial)
        or players[player]~=s or s.field~=field or s.vehicle~=vehicle then return false end
    return cancel(player)==true
end

addEventHandler('onPlayerQuit',root,function()cancel(source)end)
addEventHandler('onPlayerLogout',root,function()cancel(source)end)
addEventHandler('onPlayerWasted',root,function()cancel(source)end)
addEventHandler('onPlayerVehicleExit',root,function(vehicle)
    local s=players[source]
    if s and s.vehicle==vehicle then cancel(source) end
end)
-- Native player or ride transitions invalidate even an in-flight mount
-- request. Unrelated element transitions must not affect the lease.
for _,event in ipairs({'onElementDimensionChange','onElementInteriorChange','onElementDestroy'}) do
    addEventHandler(event,root,function()
        if players[source] then cancel(source);return end
        for player,s in pairs(players) do
            if s.vehicle==source then cancel(player);break end
        end
    end)
end
addEventHandler('onResourceStop',resourceRoot,function()for player in pairs(players) do cancel(player) end end)
return M

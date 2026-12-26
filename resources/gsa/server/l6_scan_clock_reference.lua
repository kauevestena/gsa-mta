local L=GSA.originalL6ScanClock
local function tell(player,line) outputChatBox('[GSA Geopédia] '..line,player) end
addCommandHandler('gsal6clock',function(player,_,lang,extra)
 if not isElement(player) or getElementType(player)~='player' then return end
 if extra or (lang and lang~='en' and lang~='pt') then tell(player,'Usage: /gsal6clock [en|pt]');return end
 local counts={}
 for _,fps in ipairs({20,60,120}) do counts[#counts+1]=assert(L.schedule({render_fps=fps,duration_s=2,trajectory_window={0,2.4},snapshots={{'stale',99}}})) end
 local a=counts[1]
 if lang=='pt' then
  tell(player,('L6 em 2 s: 20/60/120 FPS, %d/%d/%d quadros; %d varreduras, %d raios primários programados.'):format(a.render_ticks,counts[2].render_ticks,counts[3].render_ticks,a.scan_count,a.scheduled_primary_rays))
  tell(player,('%d épocas com objeto desatualizado; a varredura estática permanece. Tolerância temporal 50 ms + 1 ns.'):format(a.expired_snapshot_epochs))
  tell(player,'Planejamento de referência: raios não são retornos aceitos nem densidade de CQ.')
 else
  tell(player,('L6 in 2 s: 20/60/120 FPS, %d/%d/%d frames; %d scans, %d scheduled primary rays.'):format(a.render_ticks,counts[2].render_ticks,counts[3].render_ticks,a.scan_count,a.scheduled_primary_rays))
  tell(player,('%d epochs with an expired object snapshot; static scans remain. Time tolerance 50 ms + 1 ns.'):format(a.expired_snapshot_epochs))
  tell(player,'Reference planning: primary rays are not accepted returns or scientific QC density.')
 end
end)

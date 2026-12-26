-- Private bilingual prepared reference. No account read, shop, world or survey effects.
local V=GSA.originalVanRig
local function tell(player,line) outputChatBox('[GSA Geopédia] '..line,player) end
addCommandHandler('gsavanrig',function(player,_,lang,extra)
 if not isElement(player) or getElementType(player)~='player' then return end
 if extra or (lang and lang~='en' and lang~='pt') then
  tell(player,'Usage: /gsavanrig [en|pt]');return
 end
 local rig=assert(V.configure(6));local mascot=V.mascot()
 local trip=assert(V.replay({distance_m=600,target_speed_mps=25,storage_per_s=100,initial_used_storage=0,initial_used_autonomy_s=0}))
 assert(mascot.retired_dashboard_mascot and not mascot.injured and not mascot.feeds_stabilization_error and mascot.bobble_visual_only)
 if lang=='pt' then
  tell(player,('Van de engenharia, exemplo nível 6: %d montagens, %d W e %.2f kg. Dois LiDAR L6, duas câmeras de pavimento, GNSS, IMU, DMI e panorama.'):format(rig.mount_count,rig.power_w,rig.weight_g/1000):gsub('%.',',',1))
  tell(player,'Gimbalina se aposenta feliz como mascote do painel: sem ferimentos, sem estresse e sem erro de estabilização. O balanço é apenas visual.')
  tell(player,('Reprodução: %d m, velocidade limitada a %d m/s, %d unidades de armazenamento. Não compra a van nem aprova o levantamento.'):format(trip.distance_m,trip.peak_speed_mps,trip.consumed_storage))
 else
  tell(player,('Engineering van, level 6 example: %d mounts, %d W, %.2f kg. Dual L6 LiDAR and pavement cameras, GNSS, IMU, DMI and panorama.'):format(rig.mount_count,rig.power_w,rig.weight_g/1000))
  tell(player,'Gimbalina retires happily as a dashboard mascot: no injury, no stress, no stabilization error. The bobble is visual only.')
  tell(player,('Replay: %d m, speed capped at %d m/s, %d storage units. This does not purchase a van or approve a survey.'):format(trip.distance_m,trip.peak_speed_mps,trip.consumed_storage))
 end
end)

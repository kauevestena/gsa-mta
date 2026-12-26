-- Private original model lesson. Does not read/write account or mission.
local K=GSA.originalKombiRig
local function tell(player,line) outputChatBox('[GSA Geopédia] '..line,player) end
addCommandHandler('gsakombirig',function(player,_,lang,extra)
 if not isElement(player) or getElementType(player)~='player' then return end
 if extra or (lang and lang~='en' and lang~='pt') then tell(player,'Usage: /gsakombirig [en|pt]');return end
 local rig=assert(K.configure({player_level=4,lidar_grade=4,include_dmi=true,include_dual=false,include_panorama=true}))
 local segments={{id='west',length_m=1200,speed_mps=12,blackout=false,passes=1},{id='tunnel',length_m=3200,speed_mps=12,blackout=true,passes=1},{id='east',length_m=1200,speed_mps=12,blackout=false,passes=1}}
 local route=assert(K.replay({segments=segments,returns_per_s=8000,unload_after_indices={},unload_stop_s=45}))
 if lang=='pt' then
  tell(player,('Kombi nível 4: %d montagens, %d W e %.2f kg. LiDAR L4, IMU tática, DMI, panorama e PPK.'):format(rig.mount_count,rig.power_w,rig.weight_g/1000):gsub('%.',',',1))
  tell(player,('Corredor preparado: %d m, %d de 4000 unidades de armazenamento a uma taxa hipotética de retornos.'):format(route.distance_m,route.peak_storage))
  tell(player,'Apenas planejamento de recursos; não é o túnel jogável nem altera a aprovação HIST-06.')
 else
  tell(player,('Level 4 Kombi: %d mounts, %d W, %.2f kg. L4 LiDAR, tactical IMU, DMI, panorama and PPK.'):format(rig.mount_count,rig.power_w,rig.weight_g/1000))
  tell(player,('Prepared corridor: %d m, %d of 4000 storage units at a supplied hypothetical return rate.'):format(route.distance_m,route.peak_storage))
  tell(player,'Resource planning only; not the playable tunnel or a change to HIST-06 approval.')
 end
end)

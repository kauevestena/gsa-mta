-- Private prepared educational reference. No world, account or mission changes.
local P=GSA.originalPickupRig
local function tell(player,line) outputChatBox('[GSA Geopédia] '..line,player) end
addCommandHandler('gsapickuprig',function(player,_,lang,extra)
 if not isElement(player) or getElementType(player)~='player' then return end
 if extra or (lang and lang~='en' and lang~='pt') then tell(player,'Usage: /gsapickuprig [en|pt]');return end
 local rig=assert(P.configure(5))
 local row={initial_speed_mps=0,dt_s=.2,slope_rad=.2,surface_grip=.45,throttle=1,four_wheel_drive=true}
 local four=assert(P.step(row));row.four_wheel_drive=false;local two=assert(P.step(row))
 assert(two.stalled)
 if lang=='pt' then
  tell(player,('Picape nível 5: %d montagens, %d W e %.2f kg. Dois LiDAR L5, GNSS duplo, IMU, DMI e câmera.'):format(rig.mount_count,rig.power_w,rig.weight_g/1000):gsub('%.',',',1))
  tell(player,('Rampa molhada preparada: em 0,2 s, 4x4 avança %.3f m e 4x2 não avança.'):format(four.distance_m):gsub('%.',',',1))
  tell(player,'Apenas modelo de referência; não compra veículo, altera direção, inicia captura nem aprova missão.')
 else
  tell(player,('Level 5 pickup: %d mounts, %d W, %.2f kg. Dual L5 LiDAR, dual GNSS, IMU, DMI and camera.'):format(rig.mount_count,rig.power_w,rig.weight_g/1000))
  tell(player,('Prepared wet slope: in 0.2 s, 4WD moves %.3f m while 2WD stalls.'):format(four.distance_m))
  tell(player,'Reference model only; no vehicle purchase, steering change, capture or mission approval.')
 end
end)

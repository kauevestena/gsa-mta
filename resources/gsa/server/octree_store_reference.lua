local O=GSA.originalOctreeStore
local function tell(player,line) outputChatBox('[GSA Geopédia] '..line,player) end
addCommandHandler('gsacloudstore',function(player,_,lang,extra)
 if not isElement(player) or getElementType(player)~='player' then return end
 if extra or (lang and lang~='en' and lang~='pt') then tell(player,'Usage: /gsacloudstore [en|pt]');return end
 local sizes,bytes=O.chunks(150000);local primary,pages=O.overflow(6000)
 if lang=='pt' then
  tell(player,('150000 pontos: chunks %d + %d + %d; %d bytes no primeiro.'):format(sizes[1],sizes[2],sizes[3],bytes[1]))
  tell(player,('Folha terminal: %d + %d referências (overflow); nenhuma descartada. Limite visual %d, não é contagem científica.'):format(primary,pages[1],O.visual_budget(500000)))
  tell(player,'Consulta científica usa coordenadas originais; recarga exige SHA-256. Exemplo de recursos, não armazena dados nem aprova missão.')
 else
  tell(player,('150000 points: chunks %d + %d + %d; %d bytes in the first.'):format(sizes[1],sizes[2],sizes[3],bytes[1]))
  tell(player,('Terminal leaf: %d + %d overflow references; none dropped. Visual cap %d is not a scientific count.'):format(primary,pages[1],O.visual_budget(500000)))
  tell(player,'Scientific queries retain original coordinates; reload requires SHA-256. Resource example only; no live storage or mission approval.')
 end
end)

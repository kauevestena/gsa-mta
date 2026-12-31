-- Detached resource accounting and exact supplied-double membership.
-- No actual cache allocation, hash verification or mission approval here.
local O={};GSA.originalOctreeStore=O
O.chunk_capacity=65536;O.leaf_capacity=4096;O.depth=16;O.record_bytes=48;O.ram_max=268435456;O.visual_max=250000
local function whole(n) return type(n)=='number' and n>=0 and n<=1e9 and n%1==0 end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
function O.chunks(n)
 if not whole(n) then return nil end
 local sizes,bytes={},{}
 while n>0 do local count=math.min(n,O.chunk_capacity);sizes[#sizes+1]=count;bytes[#bytes+1]=count*O.record_bytes;n=n-count end
 return sizes,bytes
end
function O.overflow(n)
 if not whole(n) then return nil end
 local primary=math.min(n,O.leaf_capacity);local pages={};n=n-primary
 while n>0 do local count=math.min(n,O.leaf_capacity);pages[#pages+1]=count;n=n-count end
 return primary,pages
end
function O.visual_budget(n)
 if not whole(n) or n==0 then return nil end
 return math.min(n,O.visual_max)
end
function O.contains(row,lo,hi)
 if type(row)~='table' or type(lo)~='table' or type(hi)~='table' then return false end
 for i=1,3 do
  local v=row[i+2]
  if not finite(v) or not finite(lo[i]) or not finite(hi[i]) or v<lo[i] or v>hi[i] then return false end
 end
 return true
end
function O.replay(c)
 if type(c)~='table' or not whole(c.budget_bytes) or c.budget_bytes==0 or c.budget_bytes>O.ram_max or type(c.chunk_bytes)~='table' or type(c.steps)~='table' then return nil end
 local mru,corrupt,results={}, {}, {}
 local resident,evictions,reloads=0,0,0
 for _,s in ipairs(c.steps) do
  if type(s)~="table" then return nil end
  local n=s.chunk;if not whole(n) then return nil end;local bytes=c.chunk_bytes[n+1];if not whole(bytes) or bytes==0 or bytes>c.budget_bytes then return nil end
  local hit=nil
  for i,id in ipairs(mru) do if id==n then hit=i;break end end
  if s.action=='corrupt_evicted' then
   if hit then return nil end;corrupt[n]=true
  elseif s.action=='query_corrupt' then
   -- Supplied negative integrity outcome, not a hash implementation.
   if hit or not corrupt[n] then return nil end
  elseif s.action=='ingest' or s.action=='query' then
   if hit then table.remove(mru,hit)
   else
    if corrupt[n] then return nil end
    if s.action=='query' then reloads=reloads+1 end
    while resident+bytes>c.budget_bytes do local old=table.remove(mru);resident=resident-c.chunk_bytes[old+1];evictions=evictions+1 end
    resident=resident+bytes
   end
   table.insert(mru,1,n)
  else return nil end
  local order={};for i,id in ipairs(mru) do order[i]=id end
  results[#results+1]={mru=order,resident_bytes=resident,evictions=evictions,reloads=reloads}
 end
 return results
end

-- The original's signed-long record weights can exceed exact Lua-double integers.
-- Only convert a positive canonical decimal after proving it <= the small budget.
function O.admission(n,budget,weight)
 if not whole(n) or not whole(budget) or budget==0 or budget>O.ram_max or type(weight)~='string' or not weight:match('^[1-9]%d*$') or #weight>19 or (#weight==19 and weight>'9223372036854775807') then return nil end
 if n==0 then return true end
 local limit=string.format("%.0f",budget)
 if #weight>#limit or (#weight==#limit and weight>limit) then return false end
 return math.min(n,O.chunk_capacity)<=math.floor(budget/tonumber(weight))
end
-- A miniature detached revision witness. A rejected preflight cannot clear
-- the previously committed records or invalidate their derived data.
function O.replay_admission(c)
 if type(c)~='table' or type(c.steps)~='table' or O.admission(0,c.budget_bytes,c.weight_bytes_decimal)~=true then return nil end
 local revision,committed,derived,results=0,{},false,{}
 for _,step in ipairs(c.steps) do
  if type(step)~='table' or type(step.sample_ids)~='table' then return nil end
  local ids={};for i,id in ipairs(step.sample_ids) do if not whole(id) then return nil end;ids[i]=id end
  local accepted=O.admission(#ids,c.budget_bytes,c.weight_bytes_decimal)
  if accepted then revision=revision+1;committed=ids;derived=true end
  local snapshot={};for i,id in ipairs(committed) do snapshot[i]=id end
  results[#results+1]={accepted=accepted,revision=revision,committed_ids=snapshot,derived_valid=derived}
 end
 return results
end

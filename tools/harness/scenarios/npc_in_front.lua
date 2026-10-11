local best, bd
for id, st in pairs(db.storage) do
  local o = level.object_by_id(id)
  if o and IsStalker(o) and o:alive() and o:id() ~= db.actor:id() then
    local d = o:position():distance_to(db.actor:position())
    if not bd or d < bd then best, bd = o, d end
  end
end
if not best then return "no npc" end
CreateTimeEvent("zone_ab", "facenpc", 1, function()
  db.actor:set_actor_position(vector():set(28.826, -11.706, -280.368))
  db.actor:set_actor_direction(0, 0)
  best:set_npc_position(vector():set(28.826, -11.706, -280.368 + 2.5))
  return true
end)
return string.format("npc %s dist %.1f", best:name(), bd)

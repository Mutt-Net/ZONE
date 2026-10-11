CreateTimeEvent("zone_ab", "tp", 3, function()
  local want = vector():set(26.3 - 8, -11.6, -243.2 - 8)
  local lv = level.vertex_id(want)
  local p = (lv and lv < 4294967295) and level.vertex_position(lv) or want
  db.actor:set_actor_position(p)
  db.actor:set_actor_direction(0.8, 0)
  printf("zone_ab tp_outdoor3 -> lv=%s pos=%.1f,%.1f,%.1f", tostring(lv), p.x, p.y, p.z)
  return true
end)
return true

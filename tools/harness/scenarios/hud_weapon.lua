CreateTimeEvent("zone_ab", "pin", 2, function()
  db.actor:set_actor_position(vector():set(28.826, -11.706, -280.368))
  db.actor:set_actor_direction(0, 0)
  local slot = db.actor:item_in_slot(3) and 3 or (db.actor:item_in_slot(2) and 2 or 1)
  db.actor:activate_slot(slot)
  return true
end)
local w3, w2 = db.actor:item_in_slot(3), db.actor:item_in_slot(2)
return string.format("slot3=%s slot2=%s", w3 and w3:section() or "-", w2 and w2:section() or "-")

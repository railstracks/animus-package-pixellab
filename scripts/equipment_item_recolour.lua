-- equipment item recolour: POST
-- /characters/{character_id}/equipment/items/{item_id}/recolour (sync,
-- free). Recolours an item: a colour name (black, white, red, blue, steel,
-- gold, auburn ...) or #rrggbb (max 32 chars).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  if a.item_id == nil or a.item_id == "" then
    return {success = false, error = "item_id required (from character equipment get)"}
  end
  if a.colour == nil or a.colour == "" then
    return {success = false, error = "colour required - a colour name (black, white, red, blue, steel, gold, auburn ...) or #rrggbb"}
  end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/items/" .. shared.encode_query_value(a.item_id) .. "/recolour", { colour = a.colour }, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "equipment_item_recolour", character_id = tostring(a.character_id), item_id = tostring(a.item_id) }
  }
end

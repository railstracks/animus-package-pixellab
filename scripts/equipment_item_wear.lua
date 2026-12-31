-- equipment item wear: POST
-- /characters/{character_id}/equipment/items/{item_id}/wear (sync, free).
-- true: wear the item in its slot; false: take it off. Exposed as the one
-- boolean the spec names (worn), not as two commands.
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
  if a.worn == nil then
    return {success = false, error = "worn required - true to wear the item in its slot, false to take it off"}
  end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/items/" .. shared.encode_query_value(a.item_id) .. "/wear", { worn = a.worn == true }, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "equipment_item_wear", character_id = tostring(a.character_id), item_id = tostring(a.item_id), worn = a.worn == true }
  }
end

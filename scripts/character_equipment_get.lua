-- character equipment get: GET /characters/{character_id}/equipment (sync,
-- free). Returns the character's equipment: worn items, their slots, names.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment", shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "character_equipment_get", character_id = tostring(a.character_id) }
  }
end

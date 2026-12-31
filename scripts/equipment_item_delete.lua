-- equipment item delete: DELETE
-- /characters/{character_id}/equipment/items/{item_id} (sync, free).
-- Permanently deletes an equipment item - nothing upstream undoes a delete.
-- Upstream 200 returns {usage, deleted_count, label}.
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
  local r = shared.delete(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/items/" .. shared.encode_query_value(a.item_id), shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "equipment_item_delete", character_id = tostring(a.character_id), item_id = tostring(a.item_id) }
  }
end

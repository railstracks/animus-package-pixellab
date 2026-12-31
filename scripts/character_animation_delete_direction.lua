-- character animation delete direction: DELETE
-- /characters/{character_id}/animations/{animation_group_id}/directions/{direction}
-- (sync, free). Deletes a single direction of one animation group. Nothing
-- upstream undoes a delete. Upstream 200 returns {usage, animation_group_id,
-- deleted_directions, label}.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  if a.animation_group_id == nil or a.animation_group_id == "" then
    return {success = false, error = "animation_group_id required ([group: ...] from character get)"}
  end
  if a.direction == nil or a.direction == "" then
    return {success = false, error = "direction required (south, south-east, east, north-east, north, north-west, west, south-west)"}
  end
  local r = shared.delete(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/animations/" .. shared.encode_query_value(a.animation_group_id) .. "/directions/" .. shared.encode_query_value(a.direction), shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "character_animation_delete_direction", character_id = tostring(a.character_id), animation_group_id = tostring(a.animation_group_id), direction = tostring(a.direction) }
  }
end

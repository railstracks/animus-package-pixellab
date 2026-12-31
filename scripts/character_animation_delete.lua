-- character animation delete: DELETE /characters/{character_id}/animations
-- (sync, free). Deletes character animations; with no filter passed, every
-- animation of the character is deleted at once (nothing upstream undoes a
-- delete). Upstream prefers `character animation delete group` when you only
-- want all directions of one animation. Optional narrowers: animation_type
-- (matches display name), animation_group_id ([group: ...] from character
-- get), direction (single direction, omit for all). Upstream 200 returns
-- {usage, success, deleted_count, label, error}.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local q = {}
  if a.animation_type ~= nil and a.animation_type ~= "" then q.animation_type = a.animation_type end
  if a.animation_group_id ~= nil and a.animation_group_id ~= "" then q.animation_group_id = a.animation_group_id end
  if a.direction ~= nil and a.direction ~= "" then q.direction = a.direction end
  local r = shared.delete(ctx, pkg, shared.with_query("/characters/" .. shared.encode_query_value(a.character_id) .. "/animations", q), shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "character_animation_delete", character_id = tostring(a.character_id) }
  }
end

-- object animation delete: DELETE /objects/{object_id}/animations (sync, free).
-- Deletes object animations by animation_type (matches display_name OR the
-- legacy animation_name) or by animation_group_id, optionally narrowed to
-- one direction. At least one identifier is required (upstream 400 when
-- neither is supplied); when animation_type is ambiguous upstream answers
-- 409 - pass the animation_group_id instead.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local q = {}
  if a.animation_type ~= nil and a.animation_type ~= "" then
    q.animation_type = a.animation_type
  end
  if a.animation_group_id ~= nil and a.animation_group_id ~= "" then
    q.animation_group_id = a.animation_group_id
  end
  if a.direction ~= nil and a.direction ~= "" then
    q.direction = a.direction
  end
  local n = 0
  for _ in pairs(q) do n = n + 1 end
  if n == 0 then
    return {success = false, error = "nothing to delete - pass animation_type or animation_group_id (direction only narrows an animation delete)"}
  end
  local r = shared.delete(ctx, pkg, shared.with_query("/objects/" .. shared.encode_query_value(a.object_id) .. "/animations", q), shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "object_animation_delete", object_id = tostring(a.object_id) }
  }
end

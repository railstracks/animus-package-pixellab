-- object ungroup: POST /objects/{object_id}/ungroup (sync, free).
-- Splits this state off into an object of its own: the new object takes the
-- old name with the next copy number; the state keeps its own name,
-- rotations and animations. A single-state object has nothing to split
-- (upstream 400: not completed / nothing to split off).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local r = shared.post(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id) .. "/ungroup", {}, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { id = j.id, group_id = j.group_id, name = j.name, state_name = j.state_name },
    meta = { usage = shared.usage_meta(j), model = "object_ungroup", object_id = tostring(a.object_id) }
  }
end

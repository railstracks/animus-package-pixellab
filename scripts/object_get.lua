-- object get: GET /objects/{object_id} (sync, free) - full detail.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  if type(j) ~= "table" or j.id == nil then
    return {success = false, error = "unexpected response shape (no object detail)"}
  end
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "object_get", object_id = tostring(a.object_id) }
  }
end

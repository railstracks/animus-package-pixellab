-- object delete: DELETE /objects/{object_id} (sync, free).
-- Permanently deletes the object: its record, all rotation images from
-- storage and animations. Destructive warning carried in the command
-- description. The 200 body carries success/object_id and can carry an
-- error field: surface it, never swallow it.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local r = shared.delete(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  if type(j) ~= "table" then
    return {success = false, error = "unexpected response shape (no delete result)"}
  end
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "object_delete", object_id = tostring(a.object_id) }
  }
end

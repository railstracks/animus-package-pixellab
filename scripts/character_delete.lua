-- character delete: DELETE /characters/{character_id} (sync, free).
-- Deletes ONE state of a character (the given id) with its rotations,
-- animations and files. Irreversible (upstream's own warning, carried into
-- the command description per the issue). The 200 body lists what went
-- (files_deleted, animations_deleted) and can carry an error field:
-- surface it, never swallow it.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local r = shared.delete(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id))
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
    meta = { usage = shared.usage_meta(j), model = "character_delete", character_id = tostring(a.character_id) }
  }
end

-- character duplicate: POST /characters/{character_id}/duplicate (sync, free).
-- Copies this character state into a new state of the same character:
-- rotations, tags and project links; animations are NOT copied. The copy is
-- named after the source ('Idle (copy)', 'Idle (copy 2)', ...).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/duplicate", {}, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { id = j.id, group_id = j.group_id, name = j.name, state_name = j.state_name },
    meta = { usage = shared.usage_meta(j), model = "character_duplicate", character_id = tostring(a.character_id) }
  }
end

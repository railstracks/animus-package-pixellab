-- character animation create: the /characters/animations route — adds
-- motion to an existing character (same upstream request schema as
-- 'character animate'; upstream's section text names this route as the one
-- that adds motion). Answers 200 with one job id PER DIRECTION and the
-- animation's group id; poll each with 'job get'.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (the ID of the character to animate)"}
  end
  local body, berr = shared.build_animate_body(ctx, a)
  if body == nil then return {success = false, error = berr} end
  body.character_id = tostring(a.character_id)

  local r = shared.post(ctx, pkg, "/characters/animations", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected character animation create response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — poll every listed direction with 'job get <job id>'; the clips land in your library when they complete",
    model = "characters-animations"
  })
end

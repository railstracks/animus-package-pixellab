-- character animate: add motion to an existing character
-- (POST /v2/animate-character) — answers 200 with one job id PER DIRECTION
-- (background_job_ids + the directions they map to) and the animation's
-- group id. Poll each direction with 'job get'; the clips land in the
-- account's library when the jobs complete.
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

  local r = shared.post(ctx, pkg, "/animate-character", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected character animate response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — poll every listed direction with 'job get <job id>'; the clips land in your library when they complete",
    model = "animate-character"
  })
end

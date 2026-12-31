-- equipment fit hair: POST /characters/{character_id}/equipment/fit-hair
-- (job: 200 + job id, tier 1+). Refits the character's hair item(s) onto the
-- current animation set. Pass estimate=true to only return the cost.
-- Returns the standard receipt, then call job get <job id>.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local body = {}
  if a.estimate == true then body.estimate = true end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/fit-hair", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "equipment_fit_hair", character_id = tostring(a.character_id)
  })
end

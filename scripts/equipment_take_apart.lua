-- equipment take apart: POST /characters/{character_id}/equipment/take-apart
-- (job: 200 + job id, tier 1+). Splits a clothed character back into a
-- paperdoll base plus separate items. from_character_id: the clothed
-- character this paperdoll base was made from. Pass estimate=true to only
-- return the cost. Returns the standard receipt, then call job get <job id>.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (the paperdoll base to receive the split)"}
  end
  if a.from_character_id == nil or a.from_character_id == "" then
    return {success = false, error = "from_character_id required - the clothed character this paperdoll base was made from"}
  end
  local body = { from_character_id = a.from_character_id }
  if a.estimate == true then body.estimate = true end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/take-apart", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "equipment_take_apart", character_id = tostring(a.character_id), from_character_id = tostring(a.from_character_id)
  })
end

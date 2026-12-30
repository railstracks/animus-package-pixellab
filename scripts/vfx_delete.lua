-- vfx delete: remove a saved effect (DELETE /vfx/effects/{effect_id}, sync)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.effect_id == nil or a.effect_id == "" then
    return {success = false, error = "effect_id required (a previous result's effect_id)"}
  end
  local r = shared.delete(ctx, pkg, "/vfx/effects/" .. shared.encode_query_value(a.effect_id), shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { success = type(j) == "table" and j.success or nil },
    meta = { usage = shared.usage_meta(j), model = "vfx_delete", effect_id = tostring(a.effect_id) }
  }
end

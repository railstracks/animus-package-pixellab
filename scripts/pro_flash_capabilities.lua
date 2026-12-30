-- pro flash capabilities: what the Pro Flash engine can do (GET /v2/pro-flash/capabilities)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local r = shared.get(ctx, pkg, "/pro-flash/capabilities")
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if type(r.json) ~= "table" then
    return {success = false, error = "unexpected capabilities response"}
  end
  return { success = true, data = r.json, meta = { usage = shared.usage_meta(r.json) } }
end

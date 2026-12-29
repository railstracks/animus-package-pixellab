-- balance get: account balance (GET /v2/balance)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local r = shared.get(ctx, pkg, "/balance")
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  if type(j) ~= "table" or type(j.credits) ~= "table" then
    return {success = false, error = "unexpected balance response"}
  end
  return {
    success = true,
    data = {
      balance_usd = j.credits.usd,
      credits = j.credits,
      subscription = j.subscription
    },
    meta = { usage = shared.usage_meta(r.json) }
  }
end

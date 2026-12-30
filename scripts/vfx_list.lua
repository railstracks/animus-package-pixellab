-- vfx list: saved effects (GET /vfx/effects, sync, free)
-- Cursor pagination: pass limit / cursor_updated_at / cursor_id.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local limit, lerr = shared.int_arg(a, "limit")
  if lerr then return {success = false, error = lerr} end
  if limit ~= nil and (limit < 1 or limit > 100) then
    return {success = false, error = "limit must be 1-100"}
  end

  local params = {}
  if limit ~= nil then params.limit = tostring(limit) end
  if a.cursor_updated_at ~= nil and a.cursor_updated_at ~= "" then
    params.cursor_updated_at = tostring(a.cursor_updated_at)
  end
  if a.cursor_id ~= nil and a.cursor_id ~= "" then
    params.cursor_id = tostring(a.cursor_id)
  end
  local path = shared.with_query("/vfx/effects", params)

  local r = shared.get(ctx, pkg, path, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { effects = type(j) == "table" and j.effects or nil },
    meta = { usage = shared.usage_meta(j), model = "vfx_list" }
  }
end

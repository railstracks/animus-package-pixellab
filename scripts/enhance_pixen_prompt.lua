-- enhance pixen prompt: upstream-tuned pixen prompt
-- (POST /v2/enhance-pixen-prompt, sync, free)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 chars)"}
  end
  if #a.description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  if w == nil then
    return {success = false, error = h or 'image_size required ("WxH", 16-768, %4)'}
  end
  local err = shared.check_enum(a.outline, shared.OUTLINES, "outline")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.detail, shared.DETAILS, "detail")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end

  local body = {
    description = tostring(a.description),
    image_size = { width = w, height = h }
  }
  if a.outline ~= nil and a.outline ~= "" then body.outline = a.outline end
  if a.detail ~= nil and a.detail ~= "" then body.detail = a.detail end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if shared.bool_arg(a, "no_background") then body.no_background = true end

  local r = shared.post(ctx, pkg, "/enhance-pixen-prompt", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { prompt = type(j) == "table" and j.enhanced_prompt or nil },
    meta = { usage = shared.usage_meta(j), model = "enhance_pixen_prompt" }
  }
end

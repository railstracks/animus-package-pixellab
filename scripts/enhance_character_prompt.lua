-- enhance character prompt: upstream-tuned character prompt
-- (POST /v2/enhance-character-v3-prompt, sync, free)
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
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.char_v3)
  if w == nil then
    return {success = false, error = h or 'image_size required ("WxH", 32-256 each)'}
  end
  local err = shared.check_enum(a.view, shared.VIEWS_CHAR, "view")
  if err then return {success = false, error = err} end

  local body = {
    description = tostring(a.description),
    image_size = { width = w, height = h }
  }
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.outline ~= nil and a.outline ~= "" then body.outline = tostring(a.outline) end
  if a.detail ~= nil and a.detail ~= "" then body.detail = tostring(a.detail) end

  local r = shared.post(ctx, pkg, "/enhance-character-v3-prompt", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { prompt = type(j) == "table" and j.enhanced_prompt or nil },
    meta = { usage = shared.usage_meta(j), model = "enhance_character_prompt" }
  }
end

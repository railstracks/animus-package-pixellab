-- enhance animation prompt: upstream-tuned animation prompt
-- (POST /v2/enhance-animation-v3-prompt, sync, free)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.first_frame == nil or a.first_frame == "" then
    return {success = false, error = "first_frame required (filespace path)"}
  end
  local ff, ferr = shared.read_image(ctx, a.first_frame, "first_frame")
  if ff == nil then return {success = false, error = ferr} end
  if a.action == nil or a.action == "" then
    return {success = false, error = "action required (1-500 chars, e.g. 'walking', 'sword swing')"}
  end
  if #a.action > 500 then
    return {success = false, error = "action must be 1-500 characters"}
  end
  local err = shared.check_enum(a.engine, shared.ENHANCE_ENGINES, "engine")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end
  local fc, fcerr = shared.int_arg(a, "frame_count")
  if fcerr then return {success = false, error = fcerr} end
  if fc ~= nil and (fc < 1 or fc > 40) then
    return {success = false, error = "frame_count must be 1-40"}
  end

  local body = { first_frame = ff, action = tostring(a.action) }
  if a.last_frame ~= nil and a.last_frame ~= "" then
    local lf, lerr = shared.read_image(ctx, a.last_frame, "last_frame")
    if lf == nil then return {success = false, error = lerr} end
    body.last_frame = lf
  end
  if a.engine ~= nil and a.engine ~= "" then body.engine = a.engine end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if fc ~= nil then body.frame_count = fc end

  local r = shared.post(ctx, pkg, "/enhance-animation-v3-prompt", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { prompt = type(j) == "table" and j.enhanced_prompt or nil },
    meta = { usage = shared.usage_meta(j), model = "enhance_animation_prompt" }
  }
end

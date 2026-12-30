-- animate text pro: v2-route text animation (POST /v2/animate-with-text-v2) —
-- answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local ref, rerr = shared.read_image(ctx, a.reference_image, "reference_image")
  if ref == nil then return {success = false, error = rerr} end
  if a.action == nil or a.action == "" then
    return {success = false, error = "action required (what the character does, 1-500 characters)"}
  end
  local action = tostring(a.action)
  if #action < 1 or #action > 500 then
    return {success = false, error = "action must be 1-500 characters"}
  end
  local rw, rh = shared.parse_size(a, "reference_image_size", shared.SIZES.anim_pro)
  if rw == nil then
    return {success = false, error = rh or "reference_image_size required (\"WxH\", 32-256 each)"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.anim_pro)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", 32-256 each)"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    reference_image = ref,
    reference_image_size = { width = rw, height = rh },
    action = action,
    image_size = { width = w, height = h }
  }
  local err = shared.check_enum(a.view, shared.VIEWS_PRO, "view")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.direction, shared.DIRECTIONS_PRO, "direction")
  if err then return {success = false, error = err} end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/animate-with-text-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected animate text pro response (expected a job receipt)"}
  end
  return shared.receipt(r.json, { note = "submitted — then call 'job get <job id>'", model = "animate-text-pro" })
end

-- animation interpolate: keyframe-to-keyframe frames (POST /v2/interpolation-v2) —
-- answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed. First and last frame in, the
-- frames between out.
--
-- COST QUIRK (spec's own words): the KEYFRAMES decide the cost, not
-- image_size — 10 generations up to 128px, 15 for 129-170, 25 for 171+.
-- image_size is bounded 16-128 while a keyframe's size is not, so a
-- 256x256 keyframe pair reports image_size 128x128 and still costs 25.
-- Charged at completion: a failed job costs nothing.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.action == nil or a.action == "" then
    return {success = false, error = "action required (the transition to generate, 1-500 characters)"}
  end
  local action = tostring(a.action)
  if #action < 1 or #action > 500 then
    return {success = false, error = "action must be 1-500 characters"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.anim_interp)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", 16-128 each)"}
  end
  local kw, kh = shared.parse_size(a, "keyframe_size", shared.SIZES.anim_keyframe_src)
  if kw == nil then
    return {success = false, error = kh or "keyframe_size required (\"WxH\" of the two keyframes — NOT bounded by image_size; cost tier follows it: 10 gens <=128px, 15 to 170, 25 above)"}
  end
  if a.start_image == nil or a.start_image == "" then
    return {success = false, error = "start_image required (filespace path)"}
  end
  if a.end_image == nil or a.end_image == "" then
    return {success = false, error = "end_image required (filespace path)"}
  end
  local start_img, serr2 = shared.read_image(ctx, a.start_image, "start_image")
  if start_img == nil then return {success = false, error = serr2} end
  local end_img, eerr = shared.read_image(ctx, a.end_image, "end_image")
  if end_img == nil then return {success = false, error = eerr} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    start_image = { image = start_img, size = { width = kw, height = kh } },
    end_image = { image = end_img, size = { width = kw, height = kh } },
    action = action,
    image_size = { width = w, height = h }
  }
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/interpolation-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected animation interpolate response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "animation-interpolate",
    cost_warning = "keyframe size decides the cost tier (10/15/25 generations at <=128 / 129-170 / 171+ px), charged at completion; a failed job costs nothing"
  })
end

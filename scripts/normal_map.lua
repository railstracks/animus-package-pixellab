-- normal map: normal maps from art (POST /v2/normal-map, job -> 202)
-- 15-60s upstream; an animation strip goes in and comes back as a strip
-- (multi-frame results are written with _f<n> suffixes by shared.write_images).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path)"}
  end
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end
  local frames, ferr = shared.int_arg(a, "frames")
  if ferr then return {success = false, error = ferr} end
  if frames ~= nil and frames < 1 then
    return {success = false, error = "frames must be >= 1"}
  end
  local err = shared.check_enum(a.convention, shared.NORMAL_CONVENTIONS, "convention")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.mode, shared.NORMAL_MODES, "mode")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.kind, shared.NORMAL_KINDS, "kind")
  if err then return {success = false, error = err} end
  local MAXIMA = { strength = 2, outline_rounding = 3, part_shapes = 2, surface_detail = 2 }
  for k, mx in pairs(MAXIMA) do
    local v, e = shared.num_arg(a, k)
    if e then return {success = false, error = e} end
    if v ~= nil and (v < 0 or v > mx) then
      return {success = false, error = k .. " must be 0-" .. mx}
    end
  end
  local soft, serr = shared.num_arg(a, "detail_softness")
  if serr then return {success = false, error = serr} end
  if soft ~= nil and (soft < 0.6 or soft > 3) then
    return {success = false, error = "detail_softness must be 0.6-3"}
  end

  local body = { image = img }
  if frames ~= nil then body.frames = frames end
  if a.convention ~= nil and a.convention ~= "" then body.convention = a.convention end
  if a.mode ~= nil and a.mode ~= "" then body.mode = a.mode end
  if a.kind ~= nil and a.kind ~= "" then body.kind = a.kind end
  for _, k in ipairs({ "strength", "outline_rounding", "part_shapes", "surface_detail", "detail_softness" }) do
    local v = a[k]
    if v ~= nil and v ~= "" then body[k] = tonumber(v) end
  end

  local r = shared.post(ctx, pkg, "/normal-map", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected normal map response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "normal_map",
    mode = a.mode or "lite",
    cost = "pro 0.5 / lite 0.1 generation, charged on delivery"
  })
end

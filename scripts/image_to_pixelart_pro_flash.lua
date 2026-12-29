-- image to pixelart pro flash: Pro Flash conversion (POST /v2/image-to-pixelart-pro-flash)
-- — answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed. Costs 6 generations per image
-- (pinned spec); run 'pro flash cost' for current pricing.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end

  local body = { image = img }
  if a.description ~= nil and a.description ~= "" then
    local d = tostring(a.description)
    if #d < 1 or #d > 2000 then
      return {success = false, error = "description must be 1-2000 characters"}
    end
    body.description = d
  end
  if a.project_id ~= nil and a.project_id ~= "" then
    body.project_id = tostring(a.project_id)
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil then body.seed = seed end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/image-to-pixelart-pro-flash", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected image to pixelart pro flash response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "image-to-pixelart-pro-flash",
    estimated_generations = type(r.json) == "table" and r.json.estimated_generations or nil,
    pricing_provisional = type(r.json) == "table" and r.json.pricing_provisional or nil
  })
end

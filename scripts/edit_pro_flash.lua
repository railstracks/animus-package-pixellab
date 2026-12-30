-- edit pro flash: one-image native-size edit (POST /v2/edit-image-pro-flash)
-- 202 job receipt: data.job_id, then call 'job get <job id>'.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path at a supported native size)"}
  end
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end
  local err = shared.check_enum(a.method, shared.EDIT_METHODS, "method")
  if err then return {success = false, error = err} end
  local method = a.method
  if method == nil or method == "" then method = "text" end
  if method == "text" and (a.description == nil or a.description == "") then
    return {success = false, error = "description required with method text (1-2000 chars)"}
  end
  if method == "reference" and (a.reference_image == nil or a.reference_image == "") then
    return {success = false, error = "reference_image required with method reference (filespace path; must fit the source canvas)"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = { image = img, method = method }
  if a.description ~= nil and a.description ~= "" then
    if #a.description > 2000 then
      return {success = false, error = "description must be 1-2000 characters"}
    end
    body.description = tostring(a.description)
  end
  if a.reference_image ~= nil and a.reference_image ~= "" then
    local rimg, rerr = shared.read_image(ctx, a.reference_image, "reference_image")
    if rimg == nil then return {success = false, error = rerr} end
    body.reference_image = rimg
  end
  if seed ~= nil then body.seed = seed end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if shared.bool_arg(a, "use_color_palette_correction") then body.use_color_palette_correction = true end
  if a.project_id ~= nil and a.project_id ~= "" then body.project_id = tostring(a.project_id) end

  local r = shared.post(ctx, pkg, "/edit-image-pro-flash", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected edit pro flash response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "edit_pro_flash",
    method = method
  })
end

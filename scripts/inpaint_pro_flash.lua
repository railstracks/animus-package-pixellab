-- inpaint pro flash: mask-pixel replacement (POST /v2/inpaint-image-pro-flash)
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
  if a.mask_image == nil or a.mask_image == "" then
    return {success = false, error = "mask_image required (filespace path; pure black/white, same native dimensions as image)"}
  end
  local mask, merr = shared.read_image(ctx, a.mask_image, "mask_image")
  if mask == nil then return {success = false, error = merr} end
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 chars)"}
  end
  if #a.description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  local crop = true
  if a.crop_to_mask == "false" then
    return {success = false, error = "crop_to_mask is const true upstream (only-crop mode)"}
  end

  local body = {
    image = img,
    mask_image = mask,
    description = tostring(a.description),
    crop_to_mask = true
  }
  local bbox, berr = shared.parse_bounding_box(a.bounding_box, "bounding_box")
  if berr then return {success = false, error = berr} end
  if bbox then body.bounding_box = bbox end
  if a.context_image ~= nil and a.context_image ~= "" then
    local cimg, cerr = shared.read_image(ctx, a.context_image, "context_image")
    if cimg == nil then return {success = false, error = cerr} end
    body.context_image = cimg
    if bbox == nil then
      return {success = false, error = "bounding_box required with context_image (its source rectangle)"}
    end
  end
  if seed ~= nil then body.seed = seed end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  err = shared.check_enum(a.background_removal_task, shared.BACKGROUND_REMOVAL_TASKS, "background_removal_task")
  if err then return {success = false, error = err} end
  if a.background_removal_task ~= nil and a.background_removal_task ~= "" then
    body.background_removal_task = tostring(a.background_removal_task)
  end
  err = shared.check_enum(a.output_method, shared.OUTPUT_METHODS, "output_method")
  if err then return {success = false, error = err} end
  if a.output_method ~= nil and a.output_method ~= "" then
    body.output_method = tostring(a.output_method)
  end
  if a.project_id ~= nil and a.project_id ~= "" then body.project_id = tostring(a.project_id) end

  local r = shared.post(ctx, pkg, "/inpaint-image-pro-flash", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected inpaint pro flash response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "inpaint_pro_flash",
    seed = seed or 0
  })
end

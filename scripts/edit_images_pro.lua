-- edit images pro: batch edit via text or reference (POST /v2/edit-images-v2)
-- 202 job receipt: data.job_id, then call 'job get <job id>'.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local err = shared.check_enum(a.method, shared.EDIT_METHODS_V2, "method")
  if err then return {success = false, error = err} end
  local method = a.method
  if method == nil or method == "" then method = "edit_with_text" end
  if method == "edit_with_text" and (a.description == nil or a.description == "") then
    return {success = false, error = "description required with method edit_with_text (1-2000 chars)"}
  end
  if method == "edit_with_reference" and (a.reference_image == nil or a.reference_image == "") then
    return {success = false, error = "reference_image required with method edit_with_reference (filespace path)"}
  end
  if a.reference_image ~= nil and a.reference_image ~= "" then
    if a.reference_image_size == nil or a.reference_image_size == "" then
      return {success = false, error = 'reference_image_size required with reference_image ("WxH", 1-512 each)'}
    end
  end
  local ow, oh = shared.parse_size(a, "image_size", shared.SIZES.edit_images_out)
  if ow == nil then
    return {success = false, error = oh or 'image_size required ("WxH", 32-512 each)'}
  end
  -- upstream frame grid: how many images the batch may carry at this
  -- output size (one less with a reference image riding along)
  local max_n
  local side = math.max(ow, oh)
  if side <= 64 then max_n = 16 elseif side <= 80 then max_n = 9
  elseif side <= 128 then max_n = 4 else max_n = 1 end
  if a.reference_image ~= nil and a.reference_image ~= "" then max_n = max_n - 1 end
  local imgs, ierr = shared.parse_edit_images(ctx, a.edit_images, "edit_images", max_n)
  if imgs == nil then return {success = false, error = ierr} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    method = method,
    edit_images = imgs,
    image_size = { width = ow, height = oh }
  }
  if a.description ~= nil and a.description ~= "" then
    if #a.description > 2000 then
      return {success = false, error = "description must be 1-2000 characters"}
    end
    body.description = tostring(a.description)
  end
  if a.reference_image ~= nil and a.reference_image ~= "" then
    local rw, rh = shared.parse_size(a, "reference_image_size", shared.SIZES.edit_ref_member)
    if rw == nil then
      return {success = false, error = rh or 'reference_image_size required ("WxH", 1-512 each)'}
    end
    local rimg, rerr = shared.read_image(ctx, a.reference_image, "reference_image")
    if rimg == nil then return {success = false, error = rerr} end
    body.reference_image = { image = rimg, width = rw, height = rh }
  end
  if seed ~= nil then body.seed = seed end
  if a.no_background == "false" then body.no_background = false end
  if shared.bool_arg(a, "no_background") then body.no_background = true end

  local r = shared.post(ctx, pkg, "/edit-images-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected edit images pro response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "edit_images_pro",
    method = method,
    images = #imgs
  })
end

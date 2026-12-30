-- inpaint pro: mask-area inpainting v3 (POST /v2/inpaint-v3)
-- 202 job receipt: data.job_id, then call 'job get <job id>'.
-- Upstream advice: reach for Edit (edit pixen, or edit images pro)
-- unless you need to control the region yourself.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 chars, what to generate in the masked area)"}
  end
  if #a.description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  if a.inpainting_image == nil or a.inpainting_image == "" then
    return {success = false, error = 'inpainting_image required (filespace path) + inpainting_image_size "WxH" (32-512 each)'}
  end
  local iw, ih = shared.parse_size(a, "inpainting_image_size", shared.SIZES.inpaint_v3_img)
  if iw == nil then
    return {success = false, error = ih or 'inpainting_image_size required ("WxH", 32-512 each)'}
  end
  if a.mask_image == nil or a.mask_image == "" then
    return {success = false, error = "mask_image required (filespace path; white = generate, black = preserve)"}
  end
  local mw, mh = shared.parse_size(a, "mask_image_size", shared.SIZES.inpaint_v3_img)
  if mw == nil then
    return {success = false, error = mh or 'mask_image_size required ("WxH", same dimensions as inpainting_image)'}
  end
  if mw ~= iw or mh ~= ih then
    return {success = false, error = "mask must have the same dimensions as the inpainting image (" ..
           iw .. "x" .. ih .. " given for inpainting, " .. mw .. "x" .. mh .. " for mask)"}
  end
  local inp, ierr = shared.read_image(ctx, a.inpainting_image, "inpainting_image")
  if inp == nil then return {success = false, error = ierr} end
  local mask, merr = shared.read_image(ctx, a.mask_image, "mask_image")
  if mask == nil then return {success = false, error = merr} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    description = tostring(a.description),
    inpainting_image = { image = inp, size = { width = iw, height = ih } },
    mask_image = { image = mask, size = { width = mw, height = mh } }
  }
  if a.context_image ~= nil and a.context_image ~= "" then
    local cw, ch = shared.parse_size(a, "context_image_size", shared.SIZES.inpaint_v3_img)
    if cw == nil then
      return {success = false, error = ch or 'context_image_size required with context_image ("WxH", up to 1024 upstream-deprecated)'}
    end
    local cimg, cerr = shared.read_image(ctx, a.context_image, "context_image")
    if cimg == nil then return {success = false, error = cerr} end
    body.context_image = { image = cimg, size = { width = cw, height = ch } }
  end
  local bbox, berr = shared.parse_bounding_box(a.bounding_box, "bounding_box")
  if berr then return {success = false, error = berr} end
  if bbox then body.bounding_box = bbox end
  if seed ~= nil then body.seed = seed end
  if a.no_background == "false" then body.no_background = false end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if a.crop_to_mask == "false" then body.crop_to_mask = false end

  local r = shared.post(ctx, pkg, "/inpaint-v3", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected inpaint pro response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "inpaint_v3",
    size = iw .. "x" .. ih,
    seed = seed or 0
  })
end

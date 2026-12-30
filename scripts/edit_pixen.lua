-- edit pixen: Pixen-model text edit, pose/style preserved (POST /v2/edit-image-pixen)
-- 202 job receipt: data.job_id, then call 'job get <job id>'.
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
  local w, err = shared.int_arg(a, "width")
  if err then return {success = false, error = err} end
  local h, err = shared.int_arg(a, "height")
  if err then return {success = false, error = err} end
  -- target canvas optional upstream (defaults to the source size) but
  -- client-validated when given: %4 sides, <=512/side, area 16x16..256x256
  if w ~= nil or h ~= nil then
    if w == nil or h == nil then
      return {success = false, error = "width and height go together (target canvas)"}
    end
    err = shared.check_size(w, h, shared.SIZES.edit_pixen_tgt)
    if err then return {success = false, error = err} end
  end
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path, PNG)"}
  end
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    image = img,
    description = tostring(a.description)
  }
  if w ~= nil then body.width = w end
  if h ~= nil then body.height = h end
  if seed ~= nil then body.seed = seed end
  if shared.bool_arg(a, "no_background") then body.no_background = true end

  local r = shared.post(ctx, pkg, "/edit-image-pixen", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected edit pixen response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "edit_pixen",
    cost = "1 generation",
    size = (w or 0) .. "x" .. (h or 0),
    seed = seed or 0
  })
end

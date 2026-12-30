-- unzoom: detect and undo an upscale (POST /v2/unzoom, sync)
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
  local q, qerr = shared.int_arg(a, "quantize")
  if qerr then return {success = false, error = qerr} end
  if q ~= nil and (q < -1 or q > 256) then
    return {success = false, error = "quantize must be -1 to 256 (0 = off)"}
  end

  local body = { image = img }
  if q ~= nil then body.quantize = q end

  local r = shared.post(ctx, pkg, "/unzoom", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  local base = shared.out_base(ctx, "unzoom", a.filename)
  local files, werr = shared.write_images(ctx, j.image, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    meta = {
      usage = shared.usage_meta(j),
      model = "unzoom",
      original_size = type(j) == "table" and j.original_size or nil,
      unzoomed_size = type(j) == "table" and j.unzoomed_size or nil,
      zoom_factor_detected = type(j) == "table" and j.zoom_factor_detected or nil
    }
  }
end

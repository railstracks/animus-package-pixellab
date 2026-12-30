-- reduce colors: quantize to a palette (POST /v2/reduce-colors, sync)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local imgs, ierr = shared.read_images(ctx, a.images, "images")
  if imgs == nil then
    return {success = false, error = ierr or "images required (comma-separated filespace paths)"}
  end
  local nc, nerr = shared.int_arg(a, "num_colors")
  if nerr then return {success = false, error = nerr} end
  if nc ~= nil and (nc < 2 or nc > 256) then
    return {success = false, error = "num_colors must be 2-256"}
  end
  local err = shared.check_enum(a.dithering, shared.DITHERING, "dithering")
  if err then return {success = false, error = err} end
  local ds, dserr = shared.num_arg(a, "dithering_strength")
  if dserr then return {success = false, error = dserr} end
  if ds ~= nil and (ds < 0 or ds > 10) then
    return {success = false, error = "dithering_strength must be 0-10"}
  end

  local body = { images = imgs }
  if nc ~= nil then body.num_colors = nc end
  if a.palette_image ~= nil and a.palette_image ~= "" then
    local pimg, perr = shared.read_image(ctx, a.palette_image, "palette_image")
    if pimg == nil then return {success = false, error = perr} end
    body.palette_image = pimg
  end
  if a.dithering ~= nil and a.dithering ~= "" then body.dithering = a.dithering end
  if ds ~= nil then body.dithering_strength = ds end

  local r = shared.post(ctx, pkg, "/reduce-colors", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  local base = shared.out_base(ctx, "reduce_colors", a.filename)
  local files, werr = shared.write_images(ctx, j.images, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    data = {
      palette = type(j) == "table" and j.palette or nil,
      n_colors = type(j) == "table" and j.n_colors or nil
    },
    meta = {
      usage = shared.usage_meta(j),
      model = "reduce_colors",
      images = #imgs
    }
  }
end

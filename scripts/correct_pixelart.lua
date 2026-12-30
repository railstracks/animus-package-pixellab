-- correct pixelart: clean up pixel art (POST /v2/correct-pixelart, sync)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local imgs, ierr = shared.read_images(ctx, a.images, "images")
  if imgs == nil then
    return {success = false, error = ierr or "images required (comma-separated filespace paths, all the same size)"}
  end
  local strength, serr = shared.num_arg(a, "strength")
  if serr then return {success = false, error = serr} end
  if strength ~= nil and (strength < 0 or strength > 1) then
    return {success = false, error = "strength must be 0-1 (how far the model may move from your art)"}
  end

  local body = { images = imgs }
  if strength ~= nil then body.strength = strength end

  local r = shared.post(ctx, pkg, "/correct-pixelart", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  local base = shared.out_base(ctx, "correct_pixelart", a.filename)
  local files, werr = shared.write_images(ctx, j.images, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    meta = {
      usage = shared.usage_meta(j),
      model = "correct_pixelart",
      images = #imgs,
      strength = strength or 0.1
    }
  }
end

-- rotate 8: 8 directional rotations from one frame, the v3 engine
-- (POST /v2/generate-8-rotations-v3) — answers 200 with a job receipt:
-- take data.job_id, then call 'job get <job id>' until completed/failed.
-- Upstream's recommended default ("try v3 first"). Frames up to 256x256;
-- sprites you already drew for other directions ride along in
-- direction_images and come back unchanged; the 8 frames return clockwise
-- from first_frame_direction (south, south-east, east, north-east, north,
-- north-west, west, south-west).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local first, ferr = shared.read_image(ctx, a.first_frame, "first_frame")
  if first == nil then return {success = false, error = ferr} end
  local err = shared.check_enum(a.first_frame_direction, shared.DIRECTIONS, "first_frame_direction")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  local description = nil
  if a.description ~= nil and a.description ~= "" then
    description = tostring(a.description)
    if #description > 2000 then
      return {success = false, error = "description must be at most 2000 characters"}
    end
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil and seed < 0 then
    return {success = false, error = "seed must be >= 0 (0 for random)"}
  end
  local dir_imgs = nil
  if a.direction_images ~= nil and a.direction_images ~= "" then
    local derr
    dir_imgs, derr = shared.parse_direction_images(ctx, a.direction_images, "direction_images")
    if dir_imgs == nil then return {success = false, error = derr} end
    if a.first_frame_direction ~= nil and dir_imgs[a.first_frame_direction] ~= nil then
      return {success = false, error = "direction_images must not carry '" .. tostring(a.first_frame_direction) ..
             "' (that is first_frame_direction itself; pass the OTHER directions you already drew)"}
    end
  end

  local body = { first_frame = first }
  if a.first_frame_direction ~= nil and a.first_frame_direction ~= "" then
    body.first_frame_direction = a.first_frame_direction
  end
  if dir_imgs ~= nil then body.direction_images = dir_imgs end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if description ~= nil then body.description = description end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/generate-8-rotations-v3", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected rotate 8 response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "generate-8-rotations-v3"
  })
end

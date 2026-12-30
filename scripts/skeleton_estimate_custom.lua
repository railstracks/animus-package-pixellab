-- skeleton estimate custom: build/place a rig of any shape
-- (POST /v2/estimate-custom-skeleton) — answers 200 with a job receipt:
-- take data.job_id, then call 'job get <job id>' until completed/failed.
-- The completed job's result is DATA (rig + kind + frames), not files:
-- 'job get' prints it in data.result; nothing lands in the filespace.
-- Cost: 1 generation per 8 frames started (1-8 = 1, 9-16 = 2).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local imgs, ierr = shared.read_images(ctx, a.images, "images")
  if imgs == nil or #imgs == 0 then
    return {success = false, error = "images required (1-16 filespace paths, comma-separated, all the same size, up to 256x256)"}
  end
  if #imgs > 16 then
    return {success = false, error = "images takes 1-16 frames, got " .. #imgs}
  end
  if a.direction == nil or a.direction == "" then
    return {success = false, error = "direction required (north/north-east/east/south-east/south/south-west/west/north-west)"}
  end
  local err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  local description = nil
  if a.description ~= nil and a.description ~= "" then
    description = tostring(a.description)
    if #description > 500 then
      return {success = false, error = "description must be at most 500 characters"}
    end
  end
  local action = nil
  if a.action ~= nil and a.action ~= "" then
    action = tostring(a.action)
    if #action > 200 then
      return {success = false, error = "action must be at most 200 characters"}
    end
  end

  local body = {
    images = imgs,
    direction = a.direction
  }
  if description ~= nil then body.description = description end
  if action ~= nil then body.action = action end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.rig ~= nil and a.rig ~= "" then
    local rig, rerr = shared.parse_rig(a.rig, "rig")
    if rig == nil then return {success = false, error = rerr} end
    body.rig = rig
    -- rig without the frame it is placed on: carried blind is almost never
    -- what you want; require the reference pair together.
    if a.reference_image == nil or a.reference_image == "" then
      return {success = false, error = "reference_image required with rig (the frame the rig is already placed on)"}
    end
  end
  local has_ref_img = a.reference_image ~= nil and a.reference_image ~= ""
  local has_ref_kp = a.reference_keypoints ~= nil and a.reference_keypoints ~= ""
  if has_ref_img or has_ref_kp then
    if not (has_ref_img and has_ref_kp) then
      return {success = false, error = "reference takes reference_image (filespace path) and reference_keypoints (JSON array of points) together"}
    end
    local ref, ferr = shared.read_image(ctx, a.reference_image, "reference_image")
    if ref == nil then return {success = false, error = ferr} end
    local kps, kerr = shared.parse_keypoints_one(a.reference_keypoints, "reference_keypoints")
    if kps == nil then return {success = false, error = kerr} end
    body.reference = { image = ref, keypoints = kps }
  end

  local r = shared.post(ctx, pkg, "/estimate-custom-skeleton", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected skeleton estimate custom response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the completed result is skeleton DATA (rig + frames), printed by job get, no files",
    model = "estimate-custom-skeleton"
  })
end

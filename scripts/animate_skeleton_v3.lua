-- animate skeleton v3: pose-driven animation from one reference frame
-- (POST /v2/animate-with-skeleton-v3) — answers 200 with a job receipt:
-- take data.job_id, then call 'job get <job id>' until completed/failed.
-- 3-15 frames (1-15 with a rig); motion via 'keypoints' (one skeleton per
-- frame) OR 'write_motion_frames' (written for you from 'action') — exactly
-- one of the two; the completed job returns the frames AND (with
-- write_motion_frames) the drawn skeletons, so the motion can be edited.
-- Cost: by generation time on frame count (3=2, 8=3, 15=4 generations).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local first, ferr = shared.read_image(ctx, a.first_frame, "first_frame")
  if first == nil then return {success = false, error = ferr} end
  local ffk, kerr = shared.parse_keypoints_one(a.first_frame_keypoints, "first_frame_keypoints")
  if ffk == nil then return {success = false, error = kerr} end
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (what the character LOOKS like, a noun phrase, 1+ characters)"}
  end
  local description = tostring(a.description)
  if #description < 1 then
    return {success = false, error = "description must be at least 1 character"}
  end
  if a.action == nil or a.action == "" then
    return {success = false, error = "action required (the motion's short label, e.g. 'walk', 1+ characters)"}
  end
  local action = tostring(a.action)
  if #action < 1 then
    return {success = false, error = "action must be at least 1 character"}
  end
  err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end

  -- Motion: keypoints XOR write_motion_frames (upstream reads exactly one).
  local has_kp = a.keypoints ~= nil and a.keypoints ~= ""
  local has_wmf = a.write_motion_frames ~= nil and a.write_motion_frames ~= ""
  if has_kp and has_wmf then
    return {success = false, error = "pass keypoints OR write_motion_frames, not both (the motion comes from one or the other)"}
  end
  local keypoints = nil
  if has_kp then
    keypoints, kerr = shared.parse_keypoints(a.keypoints, nil)
    if keypoints == nil then
      return {success = false, error = (kerr:gsub("skeleton_keypoints", "keypoints"))}
    end
  end
  local wmf, werr = shared.int_arg(a, "write_motion_frames")
  if werr then return {success = false, error = werr} end
  if wmf ~= nil and (wmf < 3 or wmf > 15) then
    return {success = false, error = "write_motion_frames must be 3-15 (1-15 with a rig)"}
  end

  local rig = nil
  local rerr = nil
  if a.rig ~= nil and a.rig ~= "" then
    rig, rerr = shared.parse_rig(a.rig, "rig")
    if rig == nil then return {success = false, error = rerr} end
  end
  local template_id = nil
  if a.template_id ~= nil and a.template_id ~= "" then
    template_id = tostring(a.template_id)
    local ok_t = false
    for _, t in ipairs(shared.TEMPLATES) do
      if t == template_id then ok_t = true break end
    end
    if not ok_t then
      return {success = false, error = "template_id must be one of: " .. table.concat(shared.TEMPLATES, ", ")}
    end
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil and seed < 0 then
    return {success = false, error = "seed must be >= 0 (0 for random)"}
  end

  local body = {
    description = description,
    action = action,
    direction = a.direction,
    first_frame = first,
    first_frame_keypoints = ffk
  }
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if keypoints ~= nil then body.keypoints = keypoints end
  if wmf ~= nil then body.write_motion_frames = wmf end
  if rig ~= nil then body.rig = rig end
  if template_id ~= nil then body.template_id = template_id end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/animate-with-skeleton-v3", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected animate skeleton v3 response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the completed result carries the frames (and, with write_motion_frames, the drawn skeletons) for editing",
    model = "animate-skeleton-v3"
  })
end

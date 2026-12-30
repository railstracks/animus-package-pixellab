-- animate pixminimax: long-clip text animation (POST /v2/animate-pixminimax) —
-- answers 200 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed. Up to 40 frames (multiple of 4)
-- at any size up to 256x256; priced by generation time (64x64 at 4/8/16/40
-- frames = 1/1/2/6 generations). enhance_prompt costs +0.05 generations and
-- returns the expanded caption in the job result.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local first, ferr = shared.read_image(ctx, a.first_frame, "first_frame")
  if first == nil then return {success = false, error = ferr} end
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (the motion to generate, 1-2000 characters)"}
  end
  local desc = tostring(a.description)
  if #desc < 1 or #desc > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  local n_frames, nerr = shared.int_arg(a, "frame_count", 8)
  if nerr then return {success = false, error = nerr} end
  if n_frames ~= nil then
    if n_frames < 4 or n_frames > 40 then
      return {success = false, error = "frame_count must be 4-40"}
    end
    if n_frames % 4 ~= 0 then
      return {success = false, error = "frame_count must be a multiple of 4 (4-40)"}
    end
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  local drift, derr = shared.num_arg(a, "drift_threshold")
  if derr then return {success = false, error = derr} end
  if drift ~= nil and drift < 0 then
    return {success = false, error = "drift_threshold must be >= 0"}
  end
  local err = shared.check_enum(a.direction, shared.DIRECTIONS_PIXMINIMAX, "direction")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS_PIXMINIMAX, "view")
  if err then return {success = false, error = err} end

  local body = {
    first_frame = first,
    description = desc,
    frame_count = n_frames
  }
  if a.last_frame ~= nil and a.last_frame ~= "" then
    local last, lerr = shared.read_image(ctx, a.last_frame, "last_frame")
    if last == nil then return {success = false, error = lerr} end
    body.last_frame = last
  end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if drift ~= nil then body.drift_threshold = drift end
  if shared.bool_arg(a, "enhance_prompt") then body.enhance_prompt = true end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.subject_description ~= nil and a.subject_description ~= "" then
    local sd = tostring(a.subject_description)
    if #sd < 1 or #sd > 1000 then
      return {success = false, error = "subject_description must be 1-1000 characters"}
    end
    body.subject_description = sd
  end
  if a.initial_pose ~= nil and a.initial_pose ~= "" then
    local ip = tostring(a.initial_pose)
    if #ip < 1 or #ip > 1000 then
      return {success = false, error = "initial_pose must be 1-1000 characters"}
    end
    body.initial_pose = ip
  end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/animate-pixminimax", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected animate pixminimax response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "animate-pixminimax",
    enhanced = type(r.json) == "table" and r.json.enhanced_prompt ~= nil or false,
    enhance_usage = type(r.json) == "table" and r.json.enhance_usage or nil
  })
end

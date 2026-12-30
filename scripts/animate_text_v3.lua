-- animate text v3: text-guided animation (POST /v2/animate-with-text-v3) —
-- answers 200 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed. Upstream's recommended default.
-- Frames 4-16 (must be even), first frame up to 256x256; the output frames
-- come back at the first frame's size (w x h x frames <= 524288).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local first, ferr = shared.read_image(ctx, a.first_frame, "first_frame")
  if first == nil then return {success = false, error = ferr} end
  if a.action == nil or a.action == "" then
    return {success = false, error = "action required (what the character does, 1-1000 characters)"}
  end
  local action = tostring(a.action)
  if #action < 1 or #action > 1000 then
    return {success = false, error = "action must be 1-1000 characters"}
  end
  local n_frames, nerr = shared.int_arg(a, "frame_count", 8)
  if nerr then return {success = false, error = nerr} end
  if n_frames ~= nil then
    if n_frames < 4 or n_frames > 16 then
      return {success = false, error = "frame_count must be 4-16"}
    end
    if n_frames % 2 ~= 0 then
      return {success = false, error = "frame_count must be even (4-16)"}
    end
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  local drift, derr = shared.num_arg(a, "drift_threshold")
  if derr then return {success = false, error = derr} end
  if drift ~= nil and drift < 0 then
    return {success = false, error = "drift_threshold must be >= 0"}
  end

  local body = {
    first_frame = first,
    action = action,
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
  if shared.bool_arg(a, "write_out_short_action") then body.write_out_short_action = true end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/animate-with-text-v3", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected animate text v3 response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "animate-text-v3",
    enhanced = type(r.json) == "table" and r.json.enhanced_prompt ~= nil or false,
    enhance_usage = type(r.json) == "table" and r.json.enhance_usage or nil
  })
end

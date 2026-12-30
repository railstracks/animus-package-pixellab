-- transfer outfit: apply an outfit to animation frames (POST /v2/transfer-outfit-v2) —
-- answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed. 2-16 frames in, outfitted frames out.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local ref, rerr = shared.read_image(ctx, a.reference_image, "reference_image")
  if ref == nil then return {success = false, error = rerr} end
  local rw, rh = shared.parse_size(a, "reference_image_size", shared.SIZES.anim_frame_src)
  if rw == nil then
    return {success = false, error = rh or "reference_image_size required (\"WxH\", up to 256)"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.anim_outfit)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", 32-256 each)"}
  end
  if a.frames == nil or a.frames == "" then
    return {success = false, error = "frames required (2-16 filespace paths, comma-separated)"}
  end
  local fw, fh = shared.parse_size(a, "frame_size", { min = 1, max = 256 })
  if fw == nil then
    return {success = false, error = fh or "frame_size required (\"WxH\" of the input frames, up to 256)"}
  end
  local frames, frerr = shared.read_frames(ctx, a.frames, "frames", fw, fh, 2, 16)
  if frames == nil then return {success = false, error = frerr} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    reference_image = { image = ref, size = { width = rw, height = rh } },
    frames = frames,
    image_size = { width = w, height = h }
  }
  if a.additional_instructions ~= nil and a.additional_instructions ~= "" then
    local ai = tostring(a.additional_instructions)
    if #ai > 2000 then
      return {success = false, error = "additional_instructions must be at most 2000 characters"}
    end
    body.additional_instructions = ai
  end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/transfer-outfit-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected transfer outfit response (expected a job receipt)"}
  end
  return shared.receipt(r.json, { note = "submitted — then call 'job get <job id>'", model = "transfer-outfit" })
end

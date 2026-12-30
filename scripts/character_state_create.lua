-- character state create: add a state to an existing character
-- (POST /v2/create-character-state) — answers 200 with a job receipt; the
-- state lands in the account's library when the job completes. character_id
-- comes from your library (0.4.0's 'character list'; ids also ride earlier
-- create results).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (the ID of the source character)"}
  end
  local body = { character_id = tostring(a.character_id) }
  if a.edit_description ~= nil and a.edit_description ~= "" then
    local ed = tostring(a.edit_description)
    if #ed > 2000 then
      return {success = false, error = "edit_description must be at most 2000 characters"}
    end
    body.edit_description = ed
  end
  if a.state_name ~= nil and a.state_name ~= "" then
    local sn = tostring(a.state_name)
    if #sn > 100 then
      return {success = false, error = "state_name must be at most 100 characters"}
    end
    body.state_name = sn
  end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil then
    if seed < 0 then return {success = false, error = "seed must be >= 0 (0 for random)"} end
    body.seed = seed
  end
  if a.override_frame_size ~= nil and a.override_frame_size ~= "" then
    local w, h = shared.parse_size(a, "override_frame_size", shared.SIZES.char_state)
    if w == nil then
      return {success = false, error = h or "override_frame_size must be \"WxH\" (32-256 each, room for big edits)"}
    end
    body.override_frame_size = { width = w, height = h }
  end
  if shared.bool_arg(a, "use_color_palette_from_reference") then
    body.use_color_palette_from_reference = true
  end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end
  if shared.bool_arg(a, "paperdoll_base") then body.paperdoll_base = true end

  local r = shared.post(ctx, pkg, "/create-character-state", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected character state create response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the new state lands in your library when it completes",
    model = "create-character-state"
  })
end

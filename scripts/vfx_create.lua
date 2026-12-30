-- vfx create: effects from a description (POST /vfx, job -> 202)
-- 30-90s upstream; quoted at submit (data.quoted_generations), charged on
-- delivery: the quote, or more only past a 25% overrun, never more than 2x.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-8000 chars: what it is, colours, motion, duration)"}
  end
  if #a.description > 8000 then
    return {success = false, error = "description must be 1-8000 characters"}
  end
  local sf, sferr = shared.int_arg(a, "sprite_frames")
  if sferr then return {success = false, error = sferr} end
  if sf ~= nil and (sf < 1 or sf > 32) then
    return {success = false, error = "sprite_frames must be 1-32"}
  end
  local fps, fpserr = shared.int_arg(a, "sprite_fps")
  if fpserr then return {success = false, error = fpserr} end
  if fps ~= nil and (fps < 1 or fps > 60) then
    return {success = false, error = "sprite_fps must be 1-60"}
  end
  local err = shared.check_enum(a.artist, shared.VFX_ARTISTS, "artist")
  if err then return {success = false, error = err} end

  local body = { description = tostring(a.description) }
  if a.sprite ~= nil and a.sprite ~= "" then
    local simg, serr = shared.read_image(ctx, a.sprite, "sprite")
    if simg == nil then return {success = false, error = serr} end
    local lower = tostring(a.sprite):lower()
    if lower:sub(-4) == ".gif" then simg.format = "gif" end
    body.sprite = simg
    if sf ~= nil then body.sprite_frames = sf end
  elseif sf ~= nil then
    return {success = false, error = "sprite_frames is only valid with sprite"}
  end
  if fps ~= nil then body.sprite_fps = fps end
  if a.artist ~= nil and a.artist ~= "" then body.artist = a.artist end
  if a.effect_id ~= nil and a.effect_id ~= "" then body.effect_id = tostring(a.effect_id) end
  if a.conversation ~= nil and a.conversation ~= "" then body.conversation = tostring(a.conversation) end
  if a.name ~= nil and a.name ~= "" then
    if #a.name > 80 then
      return {success = false, error = "name must be 1-80 characters"}
    end
    body.name = tostring(a.name)
  end
  if shared.bool_arg(a, "game_pack") then body.game_pack = true end

  local r = shared.post(ctx, pkg, "/vfx", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected vfx create response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "vfx",
    artist = a.artist or "lite",
    quoted_generations = type(r.json) == "table" and r.json.quoted_generations or nil
  })
end

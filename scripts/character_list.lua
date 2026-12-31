-- character list: GET /characters (sync, free) - paginated library read.
-- Package defaults limit=50, offset=0 (issue #10). The page's response JSON
-- is written to a flat file named in data.file.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local limit = tonumber(a.limit)
  if limit == nil then limit = 50 end
  if math.floor(limit) ~= limit or limit < 1 or limit > 100 then
    return {success = false, error = "limit must be an integer 1-100"}
  end
  local offset = tonumber(a.offset)
  if offset == nil then offset = 0 end
  if math.floor(offset) ~= offset or offset < 0 then
    return {success = false, error = "offset must be an integer >= 0"}
  end
  local r = shared.get(ctx, pkg, shared.with_query("/characters", { limit = limit, offset = offset }))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  if type(j) ~= "table" or type(j.characters) ~= "table" then
    return {success = false, error = "unexpected response shape (no characters array)"}
  end
  -- same stamp recipe as shared.out_base: kernel os.date only honors two
  -- exact formats; normalize the result so the filename stays legal
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local fname = "characters-" .. stamp .. ".json"
  local ok, werr = ctx.fs.write(fname, json.encode(j))
  if ok == nil or ok == false then
    return {success = false, error = "could not write " .. fname .. ": " .. tostring(werr)}
  end
  return {
    success = true,
    data = { rows = j.characters, count = j.total, file = fname },
    meta = { usage = shared.usage_meta(j), model = "character_list", offset = offset, limit = limit }
  }
end

-- test_commands.lua — integration tests for every command script (plain lua5.4).
-- Stubs: ctx.http (captures requests, returns fixtures), ctx.fs (real files in a
-- temp dir), b64 (roundtrip marker scheme), json (compact serializer).
-- Run: lua tests/test_commands.lua

package.path = "scripts/?.lua;" .. package.path
shared = dofile("scripts/_shared.lua")   -- global: command scripts reference it

local TMP = "/tmp/pixellab-pkg-test"
os.execute("rm -rf " .. TMP .. " && mkdir -p " .. TMP)

-- ---- stubs ---------------------------------------------------------------
b64 = {
  encode = function(s) return "\001PNG" .. s end,
  decode = function(s)
    if s:sub(1, 4) ~= "\001PNG" then return nil end
    return s:sub(5)
  end
}

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" then return false end
    n = n + 1
  end
  return n == #t
end

local function esc(s)
  -- escape only quotes and backslashes; keep raw bytes (incl. the \001 b64
  -- marker) so assertions can match them literally
  return (s:gsub('["\\]', function(c) return "\\" .. c end))
end

local function ser(t)
  if type(t) == "table" then
    if is_array(t) then
      local parts = {}
      for _, v in ipairs(t) do parts[#parts + 1] = ser(v) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = '"' .. tostring(k) .. '":' .. ser(t[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
  elseif type(t) == "string" then
    return '"' .. esc(t) .. '"'
  elseif type(t) == "boolean" then
    return tostring(t)
  else
    return string.format("%.17g", t)
  end
end

-- decode_safe: real minimal JSON parser (the #4 commands parse
-- style_options/target_palette object strings client-side; a nil stub would
-- make every such arg "invalid" in tests)
local function decode_safe(s)
  if type(s) ~= "string" or s == "" then return nil end
  local ok, val = pcall(function()
    -- json -> lua via python is unavailable here; use a tiny recursive-descent
    -- parser sufficient for flat/nested test payloads (objects, arrays,
    -- strings, numbers, booleans, null)
    local pos = 1
    local function skip() pos = s:match("^%s*()", pos) end
    local parse_val
    local function parse_string()
      pos = pos + 1  -- opening quote
      local out = {}
      while true do
        local c = s:sub(pos, pos)
        if c == '"' then pos = pos + 1 break end
        if c == "\\" then
          local n = s:sub(pos + 1, pos + 1)
          local map = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
          if n == "u" then
            local hex = s:sub(pos + 2, pos + 5)
            out[#out + 1] = utf8 and utf8.char(tonumber(hex, 16)) or string.char(tonumber(hex, 16) % 256)
            pos = pos + 6
          else
            out[#out + 1] = map[n] or n
            pos = pos + 2
          end
        else
          out[#out + 1] = c
          pos = pos + 1
        end
      end
      return table.concat(out)
    end
    parse_val = function()
      skip()
      local c = s:sub(pos, pos)
      if c == "{" then
        pos = pos + 1
        local obj = {}
        skip()
        if s:sub(pos, pos) == "}" then pos = pos + 1 return obj end
        while true do
          skip()
          local k = parse_string()
          skip()
          pos = pos + 1  -- colon
          obj[k] = parse_val()
          skip()
          local d = s:sub(pos, pos)
          pos = pos + 1
          if d == "}" then break end
        end
        return obj
      elseif c == "[" then
        pos = pos + 1
        local arr = {}
        skip()
        if s:sub(pos, pos) == "]" then pos = pos + 1 return arr end
        while true do
          arr[#arr + 1] = parse_val()
          skip()
          local d = s:sub(pos, pos)
          pos = pos + 1
          if d == "]" then break end
        end
        return arr
      elseif c == '"' then
        return parse_string()
      elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
      elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
      elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil
      else
        local num = s:match("^%-?%d+%.?%d*[eE]?[+-]?%d*", pos)
        pos = pos + #num
        return tonumber(num)
      end
    end
    local v = parse_val()
    return v
  end)
  if ok then return val end
  return nil
end

json = { encode = ser, decode_safe = decode_safe }

local captured = {}
local fixture = nil
local http_calls = 0

local function mkctx(args, state, req)
  return {
    now = 1758900000000,
    package = {
      name = "pixellab",
      get_state = function(k)
        local s = state or { api_token = "T0K", base_url = "https://api.pixellab.ai/v1/" }
        return s[k]
      end
    },
    args = args,
    request = req,
    http = {
      post = function(url, opts)
        http_calls = http_calls + 1
        captured = { url = url, body = opts.body, headers = opts.headers, method = "POST" }
        return fixture
      end,
      get = function(url, opts)
        http_calls = http_calls + 1
        captured = { url = url, headers = opts.headers, method = "GET" }
        return fixture
      end,
      delete = function(url, opts)
        http_calls = http_calls + 1
        captured = { url = url, headers = opts.headers, method = "DELETE" }
        return fixture
      end,
      upload = function(url, opts)
        http_calls = http_calls + 1
        captured = { url = url, opts = opts, method = "UPLOAD" }
        return fixture
      end
    },
    fs = {
      read = function(p)
        local f = io.open(TMP .. "/" .. p, "rb")
        if not f then return nil, "not found" end
        local d = f:read("*a")
        f:close()
        return d
      end,
      write = function(p, d)
        local f = io.open(TMP .. "/" .. p, "wb")
        if not f then return nil, "open failed" end
        f:write(d)
        f:close()
        return p
      end
    }
  }
end

local function load_cmd(name)
  local chunk = assert(loadfile("scripts/" .. name .. ".lua"))
  chunk()                      -- executes: defines the global run(ctx)
  return run                   -- capture it before the next script overwrites
end

local failures = 0
local function check(label, cond, extra)
  if not cond then
    print("FAIL  " .. label .. (extra and (" — " .. tostring(extra)) or ""))
    failures = failures + 1
  else
    print("ok    " .. label)
  end
end

local function file_exists(p)
  local f = io.open(TMP .. "/" .. p, "rb")
  if not f then return false end
  f:close()
  return true
end

local function file_content(p)
  local f = io.open(TMP .. "/" .. p, "rb")
  local d = f:read("*a")
  f:close()
  return d
end

-- seed a reference/init image into the filespace
local function seed_file(p, data)
  local f = io.open(TMP .. "/" .. p, "wb")
  f:write(data or "SRC")
  f:close()
end

-- ---- generate pixflux ----------------------------------------------------
local run = load_cmd("generate_pixflux")

fixture = { status = 200, json = { usage = { type = "usd", usd = 0.01 }, image = { type = "base64", base64 = b64.encode("PNG1") } } }
seed_file("init.png", "INITDATA")
local r = run(mkctx({ description = "cute dragon", width = 64, height = 64, init_image = "init.png", init_image_strength = 250, seed = 42, filename = "hero.png" }))
check("pixflux success", r.success == true, r.error)
check("pixflux file written", file_exists("hero.png"))
check("pixflux content roundtrip", file_content("hero.png") == "PNG1")
check("pixflux files array", r.files and r.files[1] and r.files[1].path == "hero.png")
check("pixflux usage surfaced", r.meta and r.meta.usage and r.meta.usage.usd == 0.01)
check("pixflux url", captured.url == "https://api.pixellab.ai/v2/create-image-pixflux", captured.url)
check("pixflux bearer", captured.headers["Authorization"] == "Bearer T0K")
check("pixflux body has description", captured.body:find('"description":"cute dragon"', 1, true) ~= nil, captured.body)
check("pixflux body image_size", captured.body:find('"image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
check("pixflux body init image b64", captured.body:find('"base64":"\001PNGINITDATA"', 1, true) ~= nil, captured.body)
check("pixflux body strength", captured.body:find('"init_image_strength":250', 1, true) ~= nil)
check("pixflux body seed", captured.body:find('"seed":42', 1, true) ~= nil)

-- background_removal_task (v2): sent when provided, omitted when absent,
-- enum-checked client-side before any HTTP
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.01 }, image = { type = "base64", base64 = b64.encode("PNG1") } } }
r = run(mkctx({ description = "c", width = 32, height = 32, background_removal_task = "remove_complex_background" }))
check("pixflux background_removal_task sent", captured.body:find('"background_removal_task":"remove_complex_background"', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "c", width = 32, height = 32 }))
check("pixflux background_removal_task omitted", captured.body:find("background_removal_task", 1, true) == nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "c", width = 32, height = 32, background_removal_task = "bogus_mode" }))
check("pixflux background_removal_task enum guard", r.success == false and r.error:find("background_removal_task must be one of") ~= nil, r.error)
check("no http on background_removal_task enum fail", http_calls == 0)

-- auto name: flat, no slash
r = run(mkctx({ description = "x", width = 32, height = 32 }))
check("pixflux auto name flat", r.files[1].path:find("/") == nil, r.files[1].path)
check("pixflux auto name prefix", r.files[1].path:match("^pixflux%-") ~= nil, r.files[1].path)
check("pixflux auto name has seed", r.files[1].path:match("_s0%.png$") ~= nil, r.files[1].path)

-- kernel os.date simulation (field-tested Sept 26): only the exact ISO format
-- is honored, anything else silently falls back to ISO, time arg ignored.
-- Generated names must stay slug-safe (no colons) under that behavior.
do
  local real_date = os.date
  os.date = function(fmt, t)
    -- exact kernel behavior: unknown formats rewritten; '!' passes through
    -- strftime as a literal; t ignored — wall clock always
    if fmt ~= "%Y-%m-%dT%H:%M:%SZ" and fmt ~= "!%Y-%m-%dT%H:%M:%SZ" then
      fmt = "!%Y-%m-%dT%H:%M:%SZ"
    end
    return "!" .. real_date("%Y-%m-%dT%H:%M:%SZ")
  end
  local r2 = run(mkctx({ description = "x", width = 32, height = 32 }))
  os.date = real_date
  check("auto name slug-safe under kernel os.date",
        r2.files[1].path:find(":") == nil and r2.files[1].path:match("^[%w%.%-_]+$") ~= nil, r2.files[1].path)
end

-- validation fails before http
http_calls = 0
r = run(mkctx({ description = "x", width = 16, height = 16 }))  -- area too small
check("pixflux area guard", r.success == false and r.error:find("area too small") ~= nil, r.error)
r = run(mkctx({ description = "x", width = 64, height = 64, view = "diagonal" }))
check("pixflux enum guard", r.success == false and r.error:find("view must be one of") ~= nil, r.error)
r = run(mkctx({ width = 64, height = 64 }))
check("pixflux description required", r.success == false)
r = run(mkctx({ description = "x", width = 64, height = 64, init_image = "missing.png" }))
check("pixflux missing init file", r.success == false and r.error:find("init_image could not be read") ~= nil, r.error)
check("no http on validation fail", http_calls == 0)

-- error mapping
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "x", width = 32, height = 32 }))
check("402 maps to balance hint", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)
fixture = { status = 529, body = "overloaded" }
r = run(mkctx({ description = "x", width = 32, height = 32 }))
check("529 maps to overloaded", r.success == false and r.error:find("overloaded") ~= nil, r.error)

-- ---- generate bitforge ---------------------------------------------------
run = load_cmd("generate_bitforge")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.02 }, image = { type = "base64", base64 = b64.encode("PNG2") } } }
seed_file("style.png", "STYLEDATA")
r = run(mkctx({ description = "knight", width = 96, height = 96, style_image = "style.png", style_strength = 50, no_background = true }))
check("bitforge success", r.success == true, r.error)
check("bitforge style b64 in body", captured.body:find('"base64":"\001PNGSTYLEDATA"', 1, true) ~= nil)
check("bitforge style_strength", captured.body:find('"style_strength":50', 1, true) ~= nil)
check("bitforge no_background", captured.body:find('"no_background":true', 1, true) ~= nil)

r = run(mkctx({ description = "k", width = 150, height = 200, inpainting_image = "init.png" }))
check("bitforge mask required with inpaint", r.success == false and r.error:find("mask_image is required") ~= nil, r.error)
r = run(mkctx({ description = "k", width = 200, height = 200, style_strength = 150 }))
check("bitforge style_strength range", r.success == false and r.error:find("0%-100") ~= nil, r.error)

-- ---- animate skeleton ----------------------------------------------------
run = load_cmd("animate_skeleton")
local imgb64 = { type = "base64", base64 = b64.encode("ANIM") }
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.04 }, images = { imgb64, imgb64, imgb64, imgb64 } } }
seed_file("char.png", "CHARDATA")
seed_file("i1.png", "F1"); seed_file("i2.png", "F2"); seed_file("i3.png", "F3")

-- keypoints fixture: valid JSON-ish via stubbed decode? parse_keypoints uses
-- json.decode_safe — override locally for this command's happy path.
local kp_json = {
  { { x = 1, y = 2, label = "NECK", z_index = 0 } },
  { { x = 3, y = 4, label = "NECK", z_index = 0 } },
  { { x = 5, y = 6, label = "NECK", z_index = 0 } }
}
local real_decode = json.decode_safe
json.decode_safe = function(s)
  if s == "KP3" then return kp_json end
  return real_decode(s)
end
r = run(mkctx({ width = 128, height = 64, reference_image = "char.png", skeleton_keypoints = "KP3", init_images = "i1.png,i2.png,i3.png", filename = "walk.png", seed = 7 }))
check("animate sk success", r.success == true, r.error)
check("animate sk 4 frames", r.files and #r.files == 4)
check("animate sk frame names", r.files[1].path == "walk_f1.png" and r.files[4].path == "walk_f4.png", r.files[1].path)
check("animate sk frames on disk", file_exists("walk_f4.png"))
check("animate sk kp in body (frames are arrays)", captured.body:find('"skeleton_keypoints":[[{"', 1, true) ~= nil, captured.body:sub(1,120))
check("animate sk 3 init images", captured.body:find('"init_images":[', 1, true) ~= nil and select(2, captured.body:gsub("\001PNGF%d", "")) == 3, captured.body)

r = run(mkctx({ width = 128, height = 64, reference_image = "char.png", skeleton_keypoints = "KP3", init_images = "i1.png,i2.png" }))
check("animate sk init count guard", r.success == false and r.error:find("exactly 3") ~= nil, r.error)
json.decode_safe = real_decode

json.decode_safe = function() return nil end
r = run(mkctx({ width = 128, height = 64, reference_image = "char.png", skeleton_keypoints = "BAD" }))
check("animate sk bad keypoints json", r.success == false and r.error:find("not valid JSON") ~= nil, r.error)
json.decode_safe = real_decode  -- restore the real parser (the #4 sections parse object strings)
r = run(mkctx({ width = 100, height = 64, reference_image = "char.png", skeleton_keypoints = "KP3" }))
check("animate sk size set guard", r.success == false and r.error:find("16/32/64/128/256") ~= nil, r.error)

-- ---- animate text --------------------------------------------------------
run = load_cmd("animate_text")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.03 }, images = { imgb64, imgb64, imgb64, imgb64 } } }
r = run(mkctx({ description = "human mage", action = "walking", reference_image = "char.png" }))
check("animate tx success", r.success == true, r.error)
check("animate tx default 64", captured.body:find('"image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "mage", action = "walk", reference_image = "char.png", width = 32, height = 64 }))
check("animate tx size guard", r.success == false and r.error:find("only supports 64x64") ~= nil, r.error)
r = run(mkctx({ description = "mage", reference_image = "char.png" }))
check("animate tx action required", r.success == false)

-- ---- rotate --------------------------------------------------------------
run = load_cmd("rotate")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.01 }, image = { type = "base64", base64 = b64.encode("ROT") } } }
r = run(mkctx({ from_image = "char.png", width = 64, height = 64, from_direction = "south", to_direction = "east", filename = "side.png" }))
check("rotate success", r.success == true, r.error)
check("rotate file", file_exists("side.png"))
check("rotate from/to in body", captured.body:find('"from_direction":"south"') ~= nil and captured.body:find('"to_direction":"east"') ~= nil)
r = run(mkctx({ from_image = "char.png", width = 64, height = 64, mask_image = "i1.png" }))
check("rotate mask requires init", r.success == false and r.error:find("mask_image requires init_image") ~= nil, r.error)
r = run(mkctx({ from_image = "char.png", width = 256, height = 128 }))
check("rotate size set guard", r.success == false)

-- ---- inpaint -------------------------------------------------------------
run = load_cmd("inpaint")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.01 }, image = { type = "base64", base64 = b64.encode("INP") } } }
seed_file("mask.png", "MASKDATA")
r = run(mkctx({ description = "add a hat", inpainting_image = "char.png", mask_image = "mask.png", width = 64, height = 64 }))
check("inpaint success", r.success == true, r.error)
check("inpaint mask b64", captured.body:find('"base64":"\001PNGMASKDATA"', 1, true) ~= nil)
http_calls = 0
r = run(mkctx({ description = "add a hat", inpainting_image = "char.png", width = 64, height = 64 }))
check("inpaint mask required", r.success == false and r.error:find("mask_image required") ~= nil, r.error)
check("inpaint no http on missing mask", http_calls == 0)

-- ---- skeleton estimate ---------------------------------------------------
run = load_cmd("skeleton_estimate")
fixture = { status = 200, json = { usage = { type = "generations", generations = 1 }, keypoints = { { x = 1, y = 2, label = "NOSE", z_index = 0 }, { x = 2, y = 3, label = "NECK", z_index = 0 } } } }
r = run(mkctx({ image = "char.png" }))
check("estimate success", r.success == true, r.error)
check("estimate keypoints in data", r.data and #r.data.keypoints == 2)
check("estimate no files", r.files == nil)
check("estimate usage generations", r.meta.usage.generations == 1)
r = run(mkctx({}))
check("estimate image required", r.success == false and r.error:find("image required") ~= nil, r.error)

-- ---- balance -------------------------------------------------------------
run = load_cmd("balance_get")
fixture = { status = 200, json = { credits = { type = "usd", usd = 12.5 }, subscription = { type = "generations", status = "active", plan = "Tier 2: Pixel Artisan", generations = 450, total = 2000 } } }
r = run(mkctx({}))
check("balance success", r.success == true, r.error)
check("balance value", r.data.balance_usd == 12.5)
check("balance credits passthrough", r.data.credits and r.data.credits.usd == 12.5)
check("balance subscription passthrough", r.data.subscription and r.data.subscription.status == "active")
check("balance v2 url", captured.url == "https://api.pixellab.ai/v2/balance", captured.url)

-- no auth -> nothing leaves
http_calls = 0
r = run(mkctx({}, { api_token = "" }))
check("balance no-auth guard", r.success == false and http_calls == 0, http_calls)

-- 200 without credits is an error, never balance_usd = nil
http_calls = 0
fixture = { status = 200, json = { something = "else" } }
r = run(mkctx({}))
check("balance missing credits rejected", r.success == false and r.error == "unexpected balance response", r.error)

-- ---- job get ---------------------------------------------------------------
run = load_cmd("job_get")

-- processing: data passthrough + note, no files, single GET
fixture = { status = 200, json = { id = "J1", status = "processing", created_at = "2026-12-29T10:30:00Z",
  last_response = { queue_position = 2, estimated_wait_seconds = 45 } } }
r = run(mkctx({ job_id = "J1" }))
check("job get processing success", r.success == true, r.error)
check("job get processing status", r.data.status == "processing")
check("job get passes last_response through", r.data.last_response.queue_position == 2)
check("job get still-running note", r.meta.note ~= nil and r.meta.note:find("still running") ~= nil, r.meta.note)
check("job get no files while processing", r.files == nil)
check("job get url", captured.url == "https://api.pixellab.ai/v2/background-jobs/J1", captured.url)
check("job get method", captured.method == "GET", captured.method)

-- completed with images: images written to filespace, files returned
seed_file("out.png", "PIXELS")
fixture = { status = 200, json = { id = "J2", status = "completed", created_at = "2026-12-29T11:00:00Z",
  last_response = { character_id = "C1", image = { type = "base64", base64 = b64.encode("DONEIMG") } },
  usage = { type = "usd", usd = 0.02 } } }
r = run(mkctx({ job_id = "J2" }))
check("job get completed success", r.success == true, r.error)
check("job get completed files", r.files ~= nil and #r.files == 1 and r.files[1].path:find("^job%-.+%.png$") ~= nil, tostring(r.files and r.files[1] and r.files[1].path))
check("job get completed meta usage", r.meta.usage ~= nil and r.meta.usage.usd == 0.02)
check("job get completed note", r.meta.note ~= nil and r.meta.note:find("completed") ~= nil)

-- completed without images: honest passthrough, no bogus files
fixture = { status = 200, json = { id = "J3", status = "completed", created_at = "2026-12-29T11:00:00Z", last_response = { directions_count = 4 } } }
r = run(mkctx({ job_id = "J3" }))
check("job get completed no-images ok", r.success == true, r.error)
check("job get completed no-images no files", r.files == nil)

-- failed: error text surfaces in meta.error
fixture = { status = 200, json = { id = "J4", status = "failed", created_at = "2026-12-29T11:00:00Z",
  last_response = { error = "prompt rejected by provider" } } }
r = run(mkctx({ job_id = "J4" }))
check("job get failed success-shape", r.success == true, r.error)
check("job get failed meta.error", r.meta.error == "prompt rejected by provider", tostring(r.meta.error))

-- upstream error mapping rides shared.interpret
fixture = { status = 404, json = { detail = "nope" } }
r = run(mkctx({ job_id = "GONE" }))
check("job get 404 mapped", r.success == false and r.error:find("not found") ~= nil and r.http_status == 404, r.error)

-- client-side validation, nothing leaves
http_calls = 0
r = run(mkctx({}))
check("job get job_id required", r.success == false and r.error:find("job_id required") ~= nil, r.error)
check("job get no http on missing id", http_calls == 0)

-- ---- job cancel ------------------------------------------------------------
run = load_cmd("job_cancel")
fixture = { status = 200, json = { id = "J5", status = "failed", message = "Cancelled while waiting in queue" } }
r = run(mkctx({ job_id = "J5" }))
check("job cancel success", r.success == true, r.error)
check("job cancel data", r.data.job_id == "J5" and r.data.message == "Cancelled while waiting in queue")
check("job cancel DELETE url", captured.url == "https://api.pixellab.ai/v2/background-jobs/J5", captured.url)
fixture = { status = 400, json = { detail = "already terminal" } }
r = run(mkctx({ job_id = "J5" }))
check("job cancel 400 mapped", r.success == false and r.http_status == 400 and r.error:find("already completed or failed") ~= nil, r.error)
http_calls = 0
r = run(mkctx({}))
check("job cancel job_id required", r.success == false and http_calls == 0, r.error)

-- ---- upload ----------------------------------------------------------------
run = load_cmd("upload")
seed_file("spr.png", "UPLOADBYTES")
fixture = { status = 200, json = { ref = "upload:3f2a9c1e-5b7d-4e81-9a44-1c0de6f8b2aa",
  upload_id = "3f2a9c1e-5b7d-4e81-9a44-1c0de6f8b2aa", width = 32, height = 32, n_frames = 1,
  expires_in_days = 3 } }
r = run(mkctx({ image = "spr.png", filename = "My Sprite!" }))
check("upload success", r.success == true, r.error)
check("upload ref", r.data.ref == "upload:3f2a9c1e-5b7d-4e81-9a44-1c0de6f8b2aa")
check("upload passthrough fields", r.data.upload_id ~= nil and r.data.width == 32 and r.data.expires_in_days == 3)
check("upload used_on note", r.data.used_on ~= nil and r.data.used_on:find("3 days") ~= nil)
-- upload route has NO /v2 doubling; ticket route carries /uploads/<ticket>
check("upload url no /v2", captured.url == "https://api.pixellab.ai/v2/uploads", captured.url)
check("upload goes via ctx.http.upload", captured.opts ~= nil and captured.opts.files ~= nil)
check("upload part field/file", captured.opts.files[1].field == "file" and captured.opts.files[1].name == "spr.png", tostring(captured.opts.files[1]))
check("upload part filename sanitized", captured.opts.files[1].filename == "My_Sprite_.png", tostring(captured.opts.files[1].filename))
check("upload part mime png", captured.opts.files[1].mime == "image/png")

-- ticket route
r = run(mkctx({ image = "spr.png", ticket = "TICKET-1" }))
check("upload ticket url", captured.url == "https://api.pixellab.ai/v2/uploads/TICKET-1", captured.url)
check("upload ticket success", r.success == true, r.error)

-- pngs are fine but .txt is not
r = run(mkctx({ image = "notes.txt" }))
check("upload disallowed ext rejected", r.success == false and r.error:find("not accepted") ~= nil, r.error)

-- upstream error mapping
fixture = { status = 422, json = { detail = "file too large" } }
r = run(mkctx({ image = "spr.png" }))
check("upload 422 mapped", r.success == false and r.http_status == 422 and r.error:find("validation") ~= nil, r.error)

-- client-side validation: nothing leaves
http_calls = 0
r = run(mkctx({}, { api_token = "" }))
check("upload no-auth guard", r.success == false and http_calls == 0, http_calls)
r = run(mkctx({}))
check("upload image required", r.success == false and r.error:find("image required") ~= nil, r.error)

-- ==== #4: still-image generation ===========================================
-- ---- create pixen ----------------------------------------------------------
run = load_cmd("create_pixen")
seed_file("in.png", "PIX")
fixture = { status = 200, json = { usage = { type = "generations", generations = 1 },
  image = { type = "base64", base64 = b64.encode("PIXENIMG") },
  enhanced_prompt = "a richer prompt", enhance_usage = { generations = 0.1 } } }
r = run(mkctx({ description = "a tree", image_size = "64x64" }))
check("pixen success", r.success == true, r.error)
check("pixen url", captured.url == "https://api.pixellab.ai/v2/create-image-pixen", captured.url)
check("pixen body size", captured.body:find('"image_size":{"height":64,"width":64}') ~= nil, captured.body)
check("pixen files", r.files ~= nil and #r.files == 1 and r.files[1].path:find("^pixen%-") ~= nil)
check("pixen enhanced meta", r.meta.enhanced == true and r.meta.enhance_usage ~= nil)
check("pixen model", r.meta.model == "pixen")
-- enum passthrough + no_background + enhance_prompt in body
r = run(mkctx({ description = "a tree", image_size = "64x64", outline = "lineless", detail = "highly detailed",
  view = "side", direction = "south", no_background = true, enhance_prompt = true, seed = 7 }))
check("pixen body enums", captured.body:find('"outline":"lineless"') ~= nil and captured.body:find('"detail":"highly detailed"') ~= nil
  and captured.body:find('"view":"side"') ~= nil and captured.body:find('"direction":"south"') ~= nil, captured.body)
check("pixen body flags", captured.body:find('"no_background":true') ~= nil and captured.body:find('"enhance_prompt":true') ~= nil)
check("pixen body seed", captured.body:find('"seed":7') ~= nil)
-- size validation client-side: not divisible by 4
http_calls = 0
r = run(mkctx({ description = "x", image_size = "66x64" }))
check("pixen step-4 rejected", r.success == false and r.error:find("divisible") ~= nil, r.error)
check("pixen no http on bad size", http_calls == 0)
r = run(mkctx({ description = "x", image_size = "16x32" }))
check("pixen non-square below 32 rejected", r.success == false and r.error:find("equal") ~= nil, r.error)
r = run(mkctx({ description = "x", image_size = "8x8" }))
check("pixen below min rejected", r.success == false, r.error)
r = run(mkctx({ image_size = "64x64" }))
check("pixen description required", r.success == false and r.error:find("description required") ~= nil, r.error)
-- upstream error mapping
fixture = { status = 422, json = { detail = "bad" } }
r = run(mkctx({ description = "x", image_size = "64x64" }))
check("pixen 422 mapped", r.success == false and r.http_status == 422, r.error)

-- ---- pro flash capabilities -------------------------------------------------
run = load_cmd("pro_flash_capabilities")
fixture = { status = 200, json = { max_size = 400, features = { palette = true } } }
r = run(mkctx({}))
check("capabilities success", r.success == true, r.error)
check("capabilities passthrough", r.data.max_size == 400 and r.data.features.palette == true)
check("capabilities url", captured.url == "https://api.pixellab.ai/v2/pro-flash/capabilities", captured.url)
fixture = { status = 401, json = { detail = "nope" } }
r = run(mkctx({}))
check("capabilities 401 mapped", r.success == false and r.error:find("authentication") ~= nil, r.error)
r = run(mkctx({}, { api_token = "" }))
check("capabilities no-auth guard", r.success == false, r.error)

-- ---- pro flash cost ---------------------------------------------------------
run = load_cmd("pro_flash_cost")
fixture = { status = 200, json = { first_image = 5, rotations = 1, type = "generations" } }
r = run(mkctx({ operation = "create", width = 64, height = 64 }))
check("cost success", r.success == true, r.error)
check("cost url + query", captured.url == "https://api.pixellab.ai/v2/pro-flash/cost?height=64&operation=create&width=64", captured.url)
check("cost query sorted", captured.url:find("height=64&operation=create&width=64") ~= nil, captured.url)
r = run(mkctx({ operation = "object", width = 64, height = 64, n_directions = 4 }))
check("cost n_directions", captured.url:find("n_directions=4") ~= nil, captured.url)
http_calls = 0
r = run(mkctx({ width = 64, height = 64 }))
check("cost operation required", r.success == false and r.error:find("operation required") ~= nil, r.error)
r = run(mkctx({ operation = "teleport", width = 64, height = 64 }))
check("cost operation enum", r.success == false and r.error:find("must be one of") ~= nil, r.error)
check("cost no http on bad op", http_calls == 0)
r = run(mkctx({ operation = "create", height = 64 }))
check("cost width required", r.success == false and r.error:find("width required") ~= nil, r.error)
fixture = { status = 422, json = { detail = "missing" } }
r = run(mkctx({ operation = "create", width = 64, height = 64 }))
check("cost 422 mapped", r.success == false and r.http_status == 422, r.error)

-- ---- image to pixelart ------------------------------------------------------
run = load_cmd("image_to_pixelart")
seed_file("photo.png", "PHOTODATA")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.01 },
  image = { type = "base64", base64 = b64.encode("PIXART") } } }
r = run(mkctx({ image = "photo.png", image_size = "64x64", output_size = "32x32" }))
check("pixelart success", r.success == true, r.error)
check("pixelart url", captured.url == "https://api.pixellab.ai/v2/image-to-pixelart", captured.url)
check("pixelart body sizes", captured.body:find('"image_size":{"height":64,"width":64}') ~= nil
  and captured.body:find('"output_size":{"height":32,"width":32}') ~= nil, captured.body)
check("pixelart body image b64", captured.body:find('"base64":"\\u0001PNGPHOTODATA"', 1, true) ~= nil or captured.body:find("PHOTODATA", 1, true) ~= nil)
check("pixelart files", r.files ~= nil and #r.files == 1 and r.files[1].path:find("^pixelart%-") ~= nil)
r = run(mkctx({ image = "photo.png", image_size = "64x64", output_size = "32x32", fixer = true, seed = 3 }))
check("pixelart body fixer+seed", captured.body:find('"fixer":true') ~= nil and captured.body:find('"seed":3') ~= nil)
r = run(mkctx({ image = "photo.png", image_size = "64x64", output_size = "32x32", text_guidance_scale = "12" }))
check("pixelart tgs", captured.body:find('"text_guidance_scale":12') ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ image = "photo.png", image_size = "64x64" }))
check("pixelart output_size required", r.success == false and r.error:find("output_size required") ~= nil, r.error)
check("pixelart no http on missing output_size", http_calls == 0)
r = run(mkctx({ image = "photo.png", image_size = "64x64", output_size = "600x32" }))
check("pixelart output_size max 512", r.success == false and r.error:find("output_size") ~= nil, r.error)
r = run(mkctx({ image_size = "64x64", output_size = "32x32" }))
check("pixelart image required", r.success == false and r.error:find("image required") ~= nil, r.error)

-- ---- create pro flash -------------------------------------------------------
run = load_cmd("create_pro_flash")
fixture = { status = 202, json = { usage = nil, background_job_id = "PF1", image_id = "I1",
  source_image_id = "I1", status = "processing", output_count = 1,
  image_size = { width = 64, height = 64 }, estimated_generations = 5, pricing_provisional = true } }
r = run(mkctx({ description = "a tiny red apple sprite, side view", image_size = "64x64" }))
check("proflash success receipt", r.success == true and r.data.status == "submitted", r.error)
check("proflash job id", r.data.job_id == "PF1", r.data.job_id)
check("proflash poll_with", r.data.poll_with == "job get PF1")
check("proflash meta estimate", r.meta.estimated_generations == 5 and r.meta.pricing_provisional == true)
check("proflash url", captured.url == "https://api.pixellab.ai/v2/create-image-pro-flash", captured.url)
check("proflash body size", captured.body:find('"image_size":{"height":64,"width":64}') ~= nil, captured.body)
-- style image + options + palette all ride in one body
seed_file("style.png", "STYLEB64")
r = run(mkctx({ description = "apple", image_size = "64x64", style_image = "style.png", style_image_size = "32x32",
  style_options = '{"color_palette": true, "outline": false}', target_palette = '{"colors": ["#081820","#e0f8d0"], "name": "Game Boy"}' }))
check("proflash style in body", captured.body:find('"style_image"') ~= nil and captured.body:find('"style_image_size"') == nil, nil)
check("proflash style size shape", captured.body:find('"size":{"height":32,"width":32}') ~= nil, captured.body)
check("proflash style options", captured.body:find('"color_palette":true') ~= nil and captured.body:find('"outline":false') ~= nil, captured.body)
check("proflash palette", captured.body:find('"target_palette":{"colors":["#081820","#e0f8d0"],"name":"Game Boy"}', 1, true) ~= nil, captured.body)
check("proflash no files", r.files == nil)
-- style_options as invalid JSON is rejected client-side
http_calls = 0
r = run(mkctx({ description = "apple", image_size = "64x64", style_image = "style.png", style_image_size = "32x32", style_options = 'not json' }))
check("proflash bad style_options rejected", r.success == false and http_calls == 0, r.error)
-- palette validated client-side
r = run(mkctx({ description = "apple", image_size = "64x64", target_palette = '{"colors": ["red"]}' }))
check("proflash bad palette rejected", r.success == false and r.error:find("hex") ~= nil, r.error)
-- description length guard
r = run(mkctx({ description = string.rep("x", 2001), image_size = "64x64" }))
check("proflash description 2000 cap", r.success == false and r.error:find("2000") ~= nil, r.error)
-- upstream error
fixture = { status = 402, json = { detail = "insufficient" } }
r = run(mkctx({ description = "apple", image_size = "64x64" }))
check("proflash 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- generate pro -----------------------------------------------------------
run = load_cmd("generate_pro")
fixture = { status = 202, json = { background_job_id = "GP1", status = "processing" } }
r = run(mkctx({ description = "a castle", image_size = "792x688" }))
check("genpro success receipt", r.success == true and r.data.status == "submitted", r.error)
check("genpro job id", r.data.job_id == "GP1")
check("genpro url", captured.url == "https://api.pixellab.ai/v2/generate-image-v2", captured.url)
check("genpro body size", captured.body:find('"image_size":{"height":688,"width":792}') ~= nil, captured.body)
-- references + style + palette
seed_file("ref.png", "REF")
r = run(mkctx({ description = "a castle", image_size = "256x256", reference_images = "ref.png,style.png",
  reference_image_size = "64x64", style_image = "style.png", style_image_size = "64x64",
  style_usage_description = "match this look", target_palette = '{"max_colors": 12}' }))
check("genpro refs array", captured.body:find('"reference_images":[{"image":{"base64":', 1, true) ~= nil, captured.body)
check("genpro ref size", captured.body:find('"size":{"height":64,"width":64}') ~= nil, captured.body)
check("genpro style usage desc", captured.body:find('"usage_description":"match this look"') ~= nil, captured.body)
check("genpro palette max_colors", captured.body:find('"target_palette":{"max_colors":12}') ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "a castle", image_size = "256x256", reference_images = "ref.png,style.png" }))
check("genpro ref size required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "a castle", image_size = "800x100" }))
check("genpro width max 792", r.success == false and r.error:find("792") ~= nil, r.error)
r = run(mkctx({ description = "a castle", image_size = "256x256", reference_images = "ref.png,ref.png,ref.png,ref.png,ref.png",
  reference_image_size = "64x64" }))
check("genpro refs max 4", r.success == false and r.error:find("up to 4") ~= nil, r.error)

-- ---- generate style ---------------------------------------------------------
run = load_cmd("generate_style")
fixture = { status = 202, json = { background_job_id = "GS1", status = "processing" } }
r = run(mkctx({ description = "a forest scene", style_images = "style.png", style_image_size = "32x32" }))
check("genstyle success receipt", r.success == true and r.data.status == "submitted", r.error)
check("genstyle job id", r.data.job_id == "GS1")
check("genstyle url", captured.url == "https://api.pixellab.ai/v2/generate-with-style-v2", captured.url)
check("genstyle style_images body", captured.body:find('"style_images":[{"height":32,"image":{"base64":', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "scene", style_images = "style.png,in.png", style_image_size = "32x32", style_description = "GB palette look" }))
check("genstyle style_description", captured.body:find('"style_description":"GB palette look"') ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "scene" }))
check("genstyle style_images required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "scene", style_images = "style.png", style_image_size = "600x32" }))
check("genstyle size max 512", r.success == false and r.error:find("style_image_size") ~= nil, r.error)
r = run(mkctx({ description = "scene", style_images = "style.png", style_image_size = "32x32", style_description = string.rep("s", 501) }))
check("genstyle style_description 500 cap", r.success == false and r.error:find("500") ~= nil, r.error)

-- ---- generate background ----------------------------------------------------
run = load_cmd("generate_background")
fixture = { status = 202, json = { background_job_id = "GB1", status = "processing" } }
r = run(mkctx({ description = "rolling hills", image_size = "128x128" }))
check("genbg success receipt", r.success == true and r.data.status == "submitted", r.error)
check("genbg job id", r.data.job_id == "GB1")
check("genbg url", captured.url == "https://api.pixellab.ai/v2/create-image-pixflux-background", captured.url)
r = run(mkctx({ description = "hills", image_size = "128x128", outline = "lineless", shading = "flat shading",
  isometric = true, no_background = true, text_guidance_scale = "9" }))
check("genbg body enums", captured.body:find('"outline":"lineless"') ~= nil and captured.body:find('"shading":"flat shading"') ~= nil, captured.body)
check("genbg body flags", captured.body:find('"isometric":true') ~= nil and captured.body:find('"no_background":true') ~= nil)
check("genbg tgs", captured.body:find('"text_guidance_scale":9') ~= nil)
seed_file("bginit.png", "BGDATA")
r = run(mkctx({ description = "hills", image_size = "128x128", init_image = "bginit.png", init_image_strength = 300, color_image = "bginit.png" }))
check("genbg init_image body", captured.body:find('"init_image":{"base64":', 1, true) ~= nil, captured.body)
check("genbg strength", captured.body:find('"init_image_strength":300') ~= nil)
r = run(mkctx({ description = "hills", image_size = "128x128", init_image = "bginit.png" }))
check("genbg strength omitted when init absent", captured.body:find('"init_image_strength"') == nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "hills", image_size = "401x400" }))
check("genbg size max 400", r.success == false and r.error:find("400") ~= nil, r.error)
r = run(mkctx({ description = "hills", image_size = "128x128", text_guidance_scale = "25" }))
check("genbg tgs range", r.success == false and r.error:find("1-20", 1, true) ~= nil, r.error)

-- ---- image to pixelart pro --------------------------------------------------
run = load_cmd("image_to_pixelart_pro")
fixture = { status = 202, json = { background_job_id = "IP1", status = "processing" } }
r = run(mkctx({ image = "photo.png" }))
check("pixelartpro success receipt", r.success == true and r.data.status == "submitted", r.error)
check("pixelartpro job id", r.data.job_id == "IP1")
check("pixelartpro url", captured.url == "https://api.pixellab.ai/v2/image-to-pixelart-pro", captured.url)
check("pixelartpro body image only", captured.body:find('"image":{"base64":', 1, true) ~= nil and captured.body:find('"image_size"') == nil, captured.body)
r = run(mkctx({ image = "photo.png", description = "keep the hills", target_palette = '{"max_colors": 4}', seed = 2 }))
check("pixelartpro description", captured.body:find('"description":"keep the hills"') ~= nil)
check("pixelartpro palette", captured.body:find('"target_palette":{"max_colors":4}') ~= nil)
check("pixelartpro seed", captured.body:find('"seed":2') ~= nil)

-- ---- image to pixelart pro flash --------------------------------------------
run = load_cmd("image_to_pixelart_pro_flash")
fixture = { status = 202, json = { background_job_id = "IPF1", status = "processing",
  estimated_generations = 6, pricing_provisional = false } }
r = run(mkctx({ image = "photo.png", project_id = "proj-uuid" }))
check("pixelartpf success receipt", r.success == true and r.data.status == "submitted", r.error)
check("pixelartpf job id", r.data.job_id == "IPF1")
check("pixelartpf url", captured.url == "https://api.pixellab.ai/v2/image-to-pixelart-pro-flash", captured.url)
check("pixelartpf project_id", captured.body:find('"project_id":"proj%-uuid"') ~= nil, captured.body)
check("pixelartpf meta estimate", r.meta.estimated_generations == 6)
r = run(mkctx({ image = "photo.png" }))
check("pixelartpf project omitted when absent", captured.body:find('"project_id"') == nil, captured.body)
fixture = { status = 202, json = { background_job_id = "IPF2", status = "processing" } }
r = run(mkctx({ image = "photo.png", description = string.rep("x", 2001) }))
check("pixelartpf description cap", r.success == false and r.error:find("2000") ~= nil, r.error)

-- ==== #5: animation on v2 ==================================================
seed_file("a1.png", "F1"); seed_file("a2.png", "F2"); seed_file("a3.png", "F3")
seed_file("kf1.png", "KF1"); seed_file("kf2.png", "KF2")

-- ---- animate text v3 --------------------------------------------------------
run = load_cmd("animate_text_v3")
fixture = { status = 200, json = { background_job_id = "V3J", status = "processing",
  enhanced_prompt = "richer action text", enhance_usage = { generations = 0.05 } } }
r = run(mkctx({ first_frame = "a1.png", action = "walking", frame_count = 8 }))
check("v3 success receipt", r.success == true and r.data.status == "submitted", r.error)
check("v3 job id", r.data.job_id == "V3J")
check("v3 poll_with", r.data.poll_with == "job get V3J")
check("v3 meta enhanced", r.meta.enhanced == true and r.meta.enhance_usage ~= nil)
check("v3 url", captured.url == "https://api.pixellab.ai/v2/animate-with-text-v3", captured.url)
check("v3 body frame_count", captured.body:find('"frame_count":8') ~= nil, captured.body)
check("v3 body first_frame", captured.body:find('"first_frame":{"base64":', 1, true) ~= nil, captured.body)
r = run(mkctx({ first_frame = "a1.png", action = "walking", frame_count = 8, last_frame = "a2.png",
  no_background = true, drift_threshold = "0.5", enhance_prompt = true, write_out_short_action = true, seed = 3 }))
check("v3 last_frame body", captured.body:find('"last_frame":{"base64":', 1, true) ~= nil, captured.body)
check("v3 body flags", captured.body:find('"no_background":true') ~= nil
  and captured.body:find('"enhance_prompt":true') ~= nil
  and captured.body:find('"write_out_short_action":true') ~= nil, captured.body)
check("v3 drift", captured.body:find('"drift_threshold":0.5') ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ first_frame = "a1.png", action = "walking", frame_count = 5 }))
check("v3 odd frame_count rejected", r.success == false and r.error:find("even") ~= nil, r.error)
check("v3 no http on odd frames", http_calls == 0)
r = run(mkctx({ first_frame = "a1.png", action = "walking", frame_count = 2 }))
check("v3 frame_count min 4", r.success == false and r.error:find("4-16", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", action = "walking", frame_count = 18 }))
check("v3 frame_count max 16", r.success == false, r.error)
r = run(mkctx({ action = "walking" }))
check("v3 first_frame required", r.success == false and r.error:find("first_frame required") ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png" }))
check("v3 action required", r.success == false and r.error:find("action required") ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ first_frame = "a1.png", action = "walking" }))
check("v3 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- animate text pro -------------------------------------------------------
run = load_cmd("animate_text_pro")
fixture = { status = 202, json = { background_job_id = "PRJ", status = "processing" } }
r = run(mkctx({ reference_image = "a1.png", reference_image_size = "64x64", action = "walk", image_size = "64x64" }))
check("pro success receipt", r.success == true and r.data.status == "submitted", r.error)
check("pro job id", r.data.job_id == "PRJ")
check("pro url", captured.url == "https://api.pixellab.ai/v2/animate-with-text-v2", captured.url)
check("pro body sizes", captured.body:find('"reference_image_size":{"height":64,"width":64}') ~= nil
  and captured.body:find('"image_size":{"height":64,"width":64}') ~= nil, captured.body)
r = run(mkctx({ reference_image = "a1.png", reference_image_size = "64x64", action = "walk", image_size = "64x64",
  view = "side", direction = "south", target_palette = '{"max_colors": 16}' }))
check("pro enums", captured.body:find('"view":"side"') ~= nil and captured.body:find('"direction":"south"') ~= nil, captured.body)
check("pro palette", captured.body:find('"target_palette":{"max_colors":16}', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ reference_image = "a1.png", action = "walk", image_size = "64x64" }))
check("pro ref size required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ reference_image = "a1.png", reference_image_size = "31x64", action = "walk", image_size = "64x64" }))
check("pro ref size min 32", r.success == false and r.error:find("32-256", 1, true) ~= nil, r.error)
r = run(mkctx({ reference_image = "a1.png", reference_image_size = "64x64", action = "walk", image_size = "64x64", view = "diagonal" }))
check("pro view enum guard", r.success == false and r.error:find("must be one of") ~= nil, r.error)

-- ---- animate pixminimax -----------------------------------------------------
run = load_cmd("animate_pixminimax")
fixture = { status = 200, json = { background_job_id = "PMM", status = "processing",
  enhanced_prompt = "caption", enhance_usage = { generations = 0.05 } } }
r = run(mkctx({ first_frame = "a1.png", description = "walking forward" }))
check("pixmm success receipt", r.success == true and r.data.status == "submitted", r.error)
check("pixmm job id", r.data.job_id == "PMM")
check("pixmm url", captured.url == "https://api.pixellab.ai/v2/animate-pixminimax", captured.url)
check("pixmm default frame_count 8", captured.body:find('"frame_count":8') ~= nil, captured.body)
r = run(mkctx({ first_frame = "a1.png", description = "walk", frame_count = 40, subject_description = "a knight",
  initial_pose = "standing upright", direction = "south", view = "side" }))
check("pixmm 40 frames ok", r.success == true, r.error)
check("pixmm captions", captured.body:find('"subject_description":"a knight"') ~= nil
  and captured.body:find('"initial_pose":"standing upright"') ~= nil, captured.body)
check("pixmm direction/view", captured.body:find('"direction":"south"') ~= nil and captured.body:find('"view":"side"') ~= nil)
http_calls = 0
r = run(mkctx({ first_frame = "a1.png", description = "walk", frame_count = 6 }))
check("pixmm multiple of 4", r.success == false and r.error:find("multiple of 4") ~= nil, r.error)
check("pixmm no http on bad count", http_calls == 0)
r = run(mkctx({ first_frame = "a1.png", description = "walk", frame_count = 44 }))
check("pixmm max 40", r.success == false and r.error:find("4-40", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", description = "walk", direction = "none" }))
check("pixmm direction no-none", r.success == false and r.error:find("must be one of") ~= nil, r.error)
r = run(mkctx({ description = "walk" }))
check("pixmm first_frame required", r.success == false and r.error:find("first_frame required") ~= nil, r.error)

-- ---- animation edit ---------------------------------------------------------
run = load_cmd("animation_edit")
fixture = { status = 202, json = { background_job_id = "EDJ", status = "processing" } }
r = run(mkctx({ description = "add a red cape", frames = "a1.png,a2.png,a3.png", frame_size = "32x32", image_size = "64x64" }))
check("edit success receipt", r.success == true and r.data.status == "submitted", r.error)
check("edit job id", r.data.job_id == "EDJ")
check("edit url", captured.url == "https://api.pixellab.ai/v2/edit-animation-v2", captured.url)
check("edit frames array shape", captured.body:find('"frames":[{"image":{"base64":', 1, true) ~= nil
  and captured.body:find('"size":{"height":32,"width":32}', 1, true) ~= nil, captured.body)
check("edit body image_size", captured.body:find('"image_size":{"height":64,"width":64}') ~= nil)
http_calls = 0
r = run(mkctx({ description = "add a cape", frames = "a1.png", frame_size = "32x32", image_size = "64x64" }))
check("edit min 2 frames", r.success == false and r.error:find("2-16", 1, true) ~= nil, r.error)
check("edit no http on 1 frame", http_calls == 0)
r = run(mkctx({ description = "add a cape", frames = "a1.png,a2.png,a3.png", image_size = "64x64" }))
check("edit frame_size required", r.success == false and r.error:find("frame_size required") ~= nil, r.error)
r = run(mkctx({ description = "add a cape", frames = "a1.png,a2.png", frame_size = "32x32", image_size = "300x64" }))
check("edit image_size max 256", r.success == false and r.error:find("16-256", 1, true) ~= nil, r.error)

-- ---- animation interpolate --------------------------------------------------
run = load_cmd("animation_interpolate")
fixture = { status = 202, json = { background_job_id = "INJ", status = "processing" } }
r = run(mkctx({ start_image = "kf1.png", end_image = "kf2.png", keyframe_size = "128x128",
  action = "morphing", image_size = "64x64" }))
check("interp success receipt", r.success == true and r.data.status == "submitted", r.error)
check("interp job id", r.data.job_id == "INJ")
check("interp url", captured.url == "https://api.pixellab.ai/v2/interpolation-v2", captured.url)
check("interp keyframe shape", captured.body:find('"start_image":{"image":{"base64":', 1, true) ~= nil
  and captured.body:find('"end_image":{"image":{"base64":', 1, true) ~= nil, captured.body)
check("interp keyframe size", captured.body:find('"size":{"height":128,"width":128}', 1, true) ~= nil)
check("interp cost warning", r.meta.cost_warning ~= nil and r.meta.cost_warning:find("keyframe size") ~= nil)
r = run(mkctx({ start_image = "kf1.png", end_image = "kf2.png", keyframe_size = "256x256",
  action = "morphing", image_size = "128x128" }))
check("interp keyframes unbounded ok", r.success == true, r.error)
http_calls = 0
r = run(mkctx({ start_image = "kf1.png", end_image = "kf2.png", keyframe_size = "128x128", action = "morphing", image_size = "129x64" }))
check("interp image_size max 128", r.success == false and r.error:find("16-128", 1, true) ~= nil, r.error)
check("interp no http on bad size", http_calls == 0)
r = run(mkctx({ end_image = "kf2.png", keyframe_size = "128x128", action = "morphing", image_size = "64x64" }))
check("interp start_image required", r.success == false and r.error:find("start_image required") ~= nil, r.error)
r = run(mkctx({ start_image = "kf1.png", end_image = "kf2.png", action = "morphing", image_size = "64x64" }))
check("interp keyframe_size required", r.success == false and r.error:find("keyframe_size required") ~= nil, r.error)

-- ---- transfer outfit --------------------------------------------------------
run = load_cmd("transfer_outfit")
fixture = { status = 202, json = { background_job_id = "TOJ", status = "processing" } }
r = run(mkctx({ reference_image = "kf1.png", reference_image_size = "64x64",
  frames = "a1.png,a2.png", frame_size = "32x32", image_size = "64x64" }))
check("outfit success receipt", r.success == true and r.data.status == "submitted", r.error)
check("outfit job id", r.data.job_id == "TOJ")
check("outfit url", captured.url == "https://api.pixellab.ai/v2/transfer-outfit-v2", captured.url)
check("outfit ref shape", captured.body:find('"reference_image":{"image":{"base64":', 1, true) ~= nil
  and captured.body:find('"reference_image":{"image":{"base64":"PNGKF1","type":"base64"},"size":{"height":64,"width":64}}', 1, true) ~= nil, captured.body)
check("outfit frames", captured.body:find('"frames":[{"image":{"base64":', 1, true) ~= nil)
r = run(mkctx({ reference_image = "kf1.png", reference_image_size = "64x64", frames = "a1.png,a2.png",
  frame_size = "32x32", image_size = "64x64", additional_instructions = "frames show the character from the side" }))
check("outfit instructions", captured.body:find('"additional_instructions":"frames show the character from the side"') ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ reference_image = "kf1.png", frames = "a1.png,a2.png", frame_size = "32x32", image_size = "64x64" }))
check("outfit ref size required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ reference_image = "kf1.png", reference_image_size = "64x64", frames = "a1.png,a2.png", frame_size = "32x32", image_size = "16x64" }))
check("outfit image_size min 32", r.success == false and r.error:find("32-256", 1, true) ~= nil, r.error)
fixture = { status = 422, json = { detail = "bad frames" } }
r = run(mkctx({ reference_image = "kf1.png", reference_image_size = "64x64", frames = "a1.png,a2.png", frame_size = "32x32", image_size = "64x64" }))
check("outfit 422 mapped", r.success == false and r.http_status == 422, r.error)

-- ---- skeleton estimate custom -----------------------------------------------
run = load_cmd("skeleton_estimate_custom")
seed_file("f1.png", "F1"); seed_file("f2.png", "F2")
seed_file("ref.png", "REF"); seed_file("d1.png", "D1"); seed_file("c.png", "C")
fixture = { status = 200, json = { background_job_id = "ECS", status = "processing", usage = { generations = 1 } } }
local RIG_OK = '[{"name":"root","parent":null,"side":"mid"},{"name":"tail","parent":"root","side":"mid"}]'
r = run(mkctx({ images = "f1.png,f2.png", direction = "south" }))
check("estc success receipt", r.success == true and r.data.status == "submitted", r.error)
check("estc job id", r.data.job_id == "ECS")
check("estc poll_with", r.data.poll_with == "job get ECS")
check("estc url", captured.url == "https://api.pixellab.ai/v2/estimate-custom-skeleton", captured.url)
check("estc body images", captured.body:find('"images":[{"base64":', 1, true) ~= nil, captured.body)
check("estc body direction", captured.body:find('"direction":"south"', 1, true) ~= nil, captured.body)
r = run(mkctx({ images = "f1.png,f2.png", direction = "east", view = "low top-down",
  description = "red dragon with bat wings", action = "flap",
  rig = RIG_OK, reference_image = "ref.png", reference_keypoints = '[{"x":0.5,"y":0.5,"label":"root"}]' }))
check("estc opts body", captured.body:find('"view":"low top-down"', 1, true) ~= nil
  and captured.body:find('"description":"red dragon with bat wings"', 1, true) ~= nil
  and captured.body:find('"action":"flap"', 1, true) ~= nil, captured.body)
check("estc rig in body", captured.body:find('"rig":[{"name":"root","side":"mid"},{"name":"tail","parent":"root","side":"mid"}]', 1, true) ~= nil, captured.body)
check("estc reference object", captured.body:find('"reference":{"image":{"base64":', 1, true) ~= nil
  and captured.body:find('"keypoints":[{"label":"root","x":0.5,"y":0.5}]', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ images = "f1.png,f2.png" }))
check("estc direction required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ direction = "south" }))
check("estc images required", r.success == false and r.error:find("images required", 1, true) ~= nil, r.error)
r = run(mkctx({ images = "f1.png,f2.png", direction = "south", view = "diagonal" }))
check("estc view enum guard", r.success == false and r.error:find("must be one of") ~= nil, r.error)
r = run(mkctx({ images = "f1.png,f2.png", direction = "south", rig = RIG_OK }))
check("estc rig needs reference_image", r.success == false and r.error:find("reference_image required with rig", 1, true) ~= nil, r.error)
r = run(mkctx({ images = "f1.png,f2.png", direction = "south", reference_image = "ref.png" }))
check("estc reference needs both", r.success == false and r.error:find("together", 1, true) ~= nil, r.error)
r = run(mkctx({ images = "f1.png,f2.png", direction = "south", rig = '[{"name":"a","parent":null,"side":"mid"}]' }))
check("estc rig min joints", r.success == false and r.error:find("2-64", 1, true) ~= nil, r.error)
r = run(mkctx({ images = "f1.png,f2.png", direction = "south", description = string.rep("x", 501) }))
check("estc description max 500", r.success == false and r.error:find("500", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ images = "f1.png,f2.png", direction = "south" }))
check("estc 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- animate skeleton v3 ----------------------------------------------------
run = load_cmd("animate_skeleton_v3")
fixture = { status = 200, json = { background_job_id = "AS3", status = "processing", usage = { generations = 2 } } }
local FFK = '[{"x":0.5,"y":0.25,"label":"NOSE"},{"x":0.5,"y":0.5,"label":"NECK"}]'
local MOTION = '[{"x":0.5,"y":0.25,"label":"NOSE"},{"x":0.25,"y":0.5,"label":"NECK"}]|[{"x":0.5,"y":0.25,"label":"NOSE"},{"x":0.75,"y":0.5,"label":"NECK"}]'
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "blonde vampire with a red cape", action = "walk", direction = "south",
  write_motion_frames = 4 }))
check("as3 success receipt", r.success == true and r.data.status == "submitted", r.error)
check("as3 job id", r.data.job_id == "AS3")
check("as3 url", captured.url == "https://api.pixellab.ai/v2/animate-with-skeleton-v3", captured.url)
check("as3 body wmf", captured.body:find('"write_motion_frames":4', 1, true) ~= nil, captured.body)
check("as3 body first_frame", captured.body:find('"first_frame":{"base64":', 1, true) ~= nil, captured.body)
check("as3 body ffk", captured.body:find('"first_frame_keypoints":[{"label":"NOSE","x":0.5,"y":0.25}', 1, true) ~= nil, captured.body)
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "vampire", action = "walk", direction = "east", view = "high top-down",
  keypoints = MOTION, template_id = "bear", seed = 7, no_background = true,
  rig = RIG_OK }))
check("as3 keypoints body", captured.body:find('"keypoints":[{"label":"NOSE","x":0.5,"y":0.25}', 1, true) ~= nil, captured.body)
check("as3 template/seed", captured.body:find('"template_id":"bear"', 1, true) ~= nil
  and captured.body:find('"seed":7', 1, true) ~= nil, captured.body)
check("as3 rig in body", captured.body:find('"rig":[{"name":"root"', 1, true) ~= nil, captured.body)
check("as3 no_background", captured.body:find('"no_background":true', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "v", action = "walk", direction = "south",
  keypoints = MOTION, write_motion_frames = 4 }))
check("as3 keypoints xor wmf", r.success == false and http_calls == 0
  and r.error:find("not both", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", description = "v", action = "walk", direction = "south", write_motion_frames = 4 }))
check("as3 ffk required", r.success == false and r.error:find("first_frame_keypoints required", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK, action = "walk", direction = "south", write_motion_frames = 4 }))
check("as3 description required", r.success == false and r.error:find("description required", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "v", action = "walk", direction = "south", write_motion_frames = 2 }))
check("as3 wmf min 3", r.success == false and r.error:find("3-15", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "v", action = "walk", direction = "south", write_motion_frames = 16 }))
check("as3 wmf max 15", r.success == false, r.error)
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "v", action = "walk", direction = "south", template_id = "dragon" }))
check("as3 template enum guard", r.success == false and r.error:find("template_id must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "v", action = "walk", direction = "south", seed = -1 }))
check("as3 seed non-negative", r.success == false and r.error:find(">= 0", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ first_frame = "a1.png", first_frame_keypoints = FFK,
  description = "v", action = "walk", direction = "south", write_motion_frames = 4 }))
check("as3 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- rotate 8 ---------------------------------------------------------------
run = load_cmd("rotate_8")
fixture = { status = 200, json = { background_job_id = "R8", status = "processing", usage = { generations = 1 } } }
r = run(mkctx({ first_frame = "a1.png" }))
check("r8 success receipt", r.success == true and r.data.status == "submitted", r.error)
check("r8 job id", r.data.job_id == "R8")
check("r8 url", captured.url == "https://api.pixellab.ai/v2/generate-8-rotations-v3", captured.url)
check("r8 body first_frame only", captured.body == '{"first_frame":{"base64":"\1PNGF1","type":"base64"}}', captured.body)
r = run(mkctx({ first_frame = "a1.png", first_frame_direction = "north-east", view = "side",
  description = "a knight", seed = 3, no_background = true,
  direction_images = '{"south": "d1.png", "east": {"base64": "Z"}}' }))
check("r8 opts body", captured.body:find('"first_frame_direction":"north-east"', 1, true) ~= nil
  and captured.body:find('"view":"side"', 1, true) ~= nil
  and captured.body:find('"description":"a knight"', 1, true) ~= nil, captured.body)
check("r8 direction_images", captured.body:find('"direction_images":{"east":{"base64":"Z"},"south":{"base64":', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ first_frame = "a1.png", first_frame_direction = "south",
  direction_images = '{"south": "d1.png"}' }))
check("r8 direction_images excludes ffd", r.success == false and http_calls == 0
  and r.error:find("first_frame_direction itself", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", first_frame_direction = "diag" }))
check("r8 ffd enum guard", r.success == false and r.error:find("must be one of") ~= nil, r.error)
r = run(mkctx({ first_frame = "a1.png", direction_images = "notjson" }))
check("r8 direction_images bad json", r.success == false and r.error:find("not valid JSON", 1, true) ~= nil, r.error)
r = run(mkctx({}))
check("r8 first_frame required", r.success == false and r.error:find("first_frame required", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ first_frame = "a1.png" }))
check("r8 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- rotate 8 pro -----------------------------------------------------------
run = load_cmd("rotate_8_pro")
fixture = { status = 202, json = { background_job_id = "R8P", status = "processing" } }
r = run(mkctx({ image_size = "64x64" }))
check("r8p success receipt", r.success == true and r.data.status == "submitted", r.error)
check("r8p job id", r.data.job_id == "R8P")
check("r8p url", captured.url == "https://api.pixellab.ai/v2/generate-8-rotations-v2", captured.url)
check("r8p default method", captured.body:find('"method":"rotate_character"', 1, true) ~= nil, captured.body)
check("r8p image_size", captured.body:find('"image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ image_size = "64x64", method = "rotate_character", reference_image = "ref.png",
  reference_size = "64x64", description = "a knight", style_description = "watercolor",
  view = "low top-down", seed = 0, no_background = true,
  target_palette = '{"max_colors": 16}' }))
check("r8p reference object", captured.body:find('"reference_image":{"height":64,"image":{"base64":', 1, true) ~= nil
  and captured.body:find('"width":64}', 1, true) ~= nil, captured.body)
check("r8p descriptions", captured.body:find('"description":"a knight"', 1, true) ~= nil
  and captured.body:find('"style_description":"watercolor"', 1, true) ~= nil, captured.body)
check("r8p view/seed/palette", captured.body:find('"view":"low top-down"', 1, true) ~= nil
  and captured.body:find('"seed":0', 1, true) ~= nil
  and captured.body:find('"target_palette":{"max_colors":16}', 1, true) ~= nil, captured.body)
r = run(mkctx({ image_size = "32x32", method = "create_from_concept", concept_image = "c.png", concept_size = "1024x1024" }))
check("r8p concept at max", r.success == true
  and captured.body:find('"concept_image":{"height":1024,"image":{"base64":', 1, true) ~= nil, r.error)
http_calls = 0
r = run(mkctx({}))
check("r8p image_size required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ image_size = "168x168", reference_image = "ref.png" }))
check("r8p reference_size required", r.success == false and r.error:find("reference_size required", 1, true) ~= nil, r.error)
r = run(mkctx({ image_size = "31x64" }))
check("r8p image_size min 32", r.success == false and r.error:find("32-168", 1, true) ~= nil, r.error)
r = run(mkctx({ image_size = "169x64" }))
check("r8p image_size max 168", r.success == false, r.error)
r = run(mkctx({ image_size = "64x64", method = "create_with_style" }))
check("r8p cws needs description", r.success == false and r.error:find("description required for method create_with_style", 1, true) ~= nil, r.error)
r = run(mkctx({ image_size = "64x64", concept_image = "c.png", concept_size = "64x64" }))
check("r8p concept only for cfc", r.success == false and r.error:find("only to method create_from_concept", 1, true) ~= nil, r.error)
r = run(mkctx({ image_size = "64x64", method = "create_from_concept", concept_image = "c.png" }))
check("r8p concept_size required", r.success == false and r.error:find("concept_size required", 1, true) ~= nil, r.error)
r = run(mkctx({ image_size = "64x64", method = "bogus" }))
check("r8p method enum guard", r.success == false and r.error:find("method must be", 1, true) ~= nil, r.error)
r = run(mkctx({ image_size = "64x64", style_description = string.rep("x", 501) }))
check("r8p style_description max 500", r.success == false and r.error:find("500", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ image_size = "64x64" }))
check("r8p 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- job get: skeleton-data result branch (#6) -------------------------------
run = load_cmd("job_get")
fixture = { status = 200, json = { id = "J9", status = "completed",
  last_response = { rig = { { name = "root", parent = nil, side = "mid" } },
    kind = "four-legged", frames = { { { x = 0.5, y = 0.5, label = "root" } } },
    images = { { base64 = b64.encode("PNG9") } } } } }
r = run(mkctx({ job_id = "J9" }))
check("job get data branch files win", r.files ~= nil and #r.files >= 1, r.error)
fixture = { status = 200, json = { id = "J9", status = "completed",
  last_response = { rig = { { name = "root", parent = nil, side = "mid" } },
    kind = "person", frames = { { { x = 0.5, y = 0.5, label = "root" } } } } } }
r = run(mkctx({ job_id = "J9" }))
check("job get data branch result", r.success == true and r.data.result ~= nil
  and r.data.result.kind == "person" and r.data.result.frames ~= nil, r.error)
check("job get data branch no files", r.files == nil, tostring(r.files))
check("job get data branch note", r.meta.note ~= nil and r.meta.note:find("data.result", 1, true) ~= nil, r.meta.note)

-- ---- create character (v3) ---------------------------------------------------
run = load_cmd("create_character")
seed_file("cf.png", "CF"); seed_file("ce.png", "CE"); seed_file("cn.png", "CN"); seed_file("cw.png", "CW")
fixture = { status = 200, json = { background_job_id = "CC1", status = "processing", character_id = "char_9", usage = { generations = 1 } } }
r = run(mkctx({ description = "blonde vampire with a red cape" }))
check("cc success receipt", r.success == true and r.data.status == "submitted", r.error)
check("cc job id", r.data.job_id == "CC1")
check("cc character_id carried", r.data.character_id == "char_9")
check("cc url", captured.url == "https://api.pixellab.ai/v2/create-character-v3", captured.url)
check("cc body description", captured.body:find('"description":"blonde vampire with a red cape"', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "v", reference_image = "cf.png", n_directions = 4, view = "side",
  name = "Count", template_id = "mannequin", seed = 2, no_background = true,
  outline = "lineless", detail = "highly detailed", enhance_prompt = true, paperdoll_base = true,
  direction_images = '{"east": "ce.png", "north": "cn.png", "west": "cw.png"}' }))
check("cc reference mode body", captured.body:find('"reference_image":{"base64":', 1, true) ~= nil
  and captured.body:find('"n_directions":4', 1, true) ~= nil
  and captured.body:find('"view":"side"', 1, true) ~= nil, captured.body)
check("cc name/template", captured.body:find('"name":"Count"', 1, true) ~= nil
  and captured.body:find('"template_id":"mannequin"', 1, true) ~= nil, captured.body)
check("cc hints/flags", captured.body:find('"outline":"lineless"', 1, true) ~= nil
  and captured.body:find('"detail":"highly detailed"', 1, true) ~= nil
  and captured.body:find('"enhance_prompt":true', 1, true) ~= nil
  and captured.body:find('"paperdoll_base":true', 1, true) ~= nil, captured.body)
check("cc direction_images", captured.body:find('"direction_images":{"east":{"base64":', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "v", n_directions = 6 }))
check("cc n_directions guard", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "v", direction_images = '{"east": "ce.png"}' }))
check("cc dir_images need ref", r.success == false and r.error:find("reference mode only", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "v", reference_image = "cf.png", n_directions = 4, direction_images = '{"south": "cf.png"}' }))
check("cc dir_images 4dir gate", r.success == false and r.error:find("not allowed", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "v", image_size = "31x64" }))
check("cc image_size min 32", r.success == false and r.error:find("32-256", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "v", seed = -1 }))
check("cc seed guard", r.success == false, r.error)
r = run(mkctx({}))
check("cc description required", r.success == false and r.error:find("description required", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "v" }))
check("cc 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- create character pro ----------------------------------------------------
run = load_cmd("create_character_pro")
fixture = { status = 200, json = { background_job_id = "CCP", status = "processing", character_id = "char_10" } }
r = run(mkctx({ description = "a knight", image_size = "64x64" }))
check("ccp success receipt", r.success == true and r.data.status == "submitted", r.error)
check("ccp url", captured.url == "https://api.pixellab.ai/v2/create-character-pro", captured.url)
check("ccp default method", captured.body:find('"method":"create_with_style"', 1, true) ~= nil, captured.body)
check("ccp image_size", captured.body:find('"image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "k", image_size = "64x64", method = "create_from_concept", concept_image = "cf.png",
  style_character_id = "char_9", style_description = "watercolor", view = "low top-down",
  target_palette = '{"max_colors": 16}', no_background = true, paperdoll_base = true, seed = 1 }))
check("ccp concept", captured.body:find('"concept_image":{"base64":', 1, true) ~= nil, captured.body)
check("ccp style fields", captured.body:find('"style_character_id":"char_9"', 1, true) ~= nil
  and captured.body:find('"style_description":"watercolor"', 1, true) ~= nil, captured.body)
check("ccp palette/flags", captured.body:find('"target_palette":{"max_colors":16}', 1, true) ~= nil
  and captured.body:find('"paperdoll_base":true', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "k" }))
check("ccp image_size required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "k", image_size = "169x64" }))
check("ccp image_size max 168", r.success == false, r.error)
r = run(mkctx({ description = "k", image_size = "64x64", concept_image = "cf.png" }))
check("ccp concept method guard", r.success == false and r.error:find("create_from_concept", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "k", image_size = "64x64", method = "bogus" }))
check("ccp method guard", r.success == false and r.error:find("method must be", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "k", image_size = "64x64" }))
check("ccp 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- create character pro flash ----------------------------------------------
run = load_cmd("create_character_pro_flash")
fixture = { status = 202, json = { background_job_id = "CCF", status = "processing", character_id = "char_11" } }
r = run(mkctx({ description = "a ranger", name = "Ranger", view = "side", seed = 0, image_size = "64x64" }))
check("ccf success receipt", r.success == true and r.data.status == "submitted", r.error)
check("ccf url", captured.url == "https://api.pixellab.ai/v2/create-character-pro-flash", captured.url)
check("ccf name body", captured.body:find('"name":"Ranger"', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "r", first_frame = "cf.png", template_id = "custom", paperdoll_base = true }))
check("ccf first_frame", captured.body:find('"first_frame":{"base64":', 1, true) ~= nil, captured.body)
check("ccf template custom", captured.body:find('"template_id":"custom"', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "r", source_image_id = "img_5" }))
check("ccf source_image_id", captured.body:find('"source_image_id":"img_5"', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "r", first_frame = "cf.png", source_image_id = "img_5" }))
check("ccf xor guard", r.success == false and http_calls == 0 and r.error:find("not both", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "r", first_frame_direction = "north" }))
check("ccf ffd fixed south", r.success == false and r.error:find("south", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "r", template_id = "dragon" }))
check("ccf template guard", r.success == false and r.error:find("template_id must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "r", n_directions = 4 }))
check("ccf n_directions fixed", r.success == false, r.error)
r = run(mkctx({ description = "r", style_image = "ce.png" }))
check("ccf style size required", r.success == false and r.error:find("style_image_size required", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "r" }))
check("ccf 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- create character 4 directions -------------------------------------------
run = load_cmd("create_character_4_directions")
fixture = { status = 200, json = { background_job_id = "C4", status = "processing", character_id = "char_12" } }
r = run(mkctx({ description = "an archer", image_size = "64x64" }))
check("c4 success receipt", r.success == true and r.data.status == "submitted", r.error)
check("c4 url", captured.url == "https://api.pixellab.ai/v2/create-character-with-4-directions", captured.url)
check("c4 async_mode always", captured.body:find('"async_mode":true', 1, true) ~= nil, captured.body)
check("c4 output_type dict", captured.body:find('"output_type":"dict"', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "a", image_size = "64x64", view = "oblique", text_guidance_scale = "15",
  shading = "flat shading", isometric = true, template_id = "bear", seed = 4,
  proportions = '{"name": "chibi"}', directions = '{"east": "ce.png", "north": "cn.png"}' }))
check("c4 oblique view", captured.body:find('"view":"oblique"', 1, true) ~= nil, captured.body)
check("c4 tgs/shading", captured.body:find('"text_guidance_scale":15', 1, true) ~= nil
  and captured.body:find('"shading":"flat shading"', 1, true) ~= nil, captured.body)
check("c4 proportions preset", captured.body:find('"proportions":{"name":"chibi","type":"preset"}', 1, true) ~= nil, captured.body)
check("c4 directions map", captured.body:find('"directions":{"east":{"base64":', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "a", image_size = "129x64" }))
check("c4 image_size max 128", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "a", image_size = "15x64" }))
check("c4 image_size min 16", r.success == false, r.error)
r = run(mkctx({ description = "a", image_size = "64x64", view = "sidescroller" }))
check("c4 oblique only valid on 4dir views", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "a", image_size = "64x64", text_guidance_scale = "25" }))
check("c4 tgs guard", r.success == false and r.error:find("1-20", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "a", image_size = "64x64", directions = '{"south": "cf.png"}' }))
check("c4 directions south gate", r.success == false and r.error:find("not allowed", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "a", image_size = "64x64" }))
check("c4 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- character state create --------------------------------------------------
run = load_cmd("character_state_create")
fixture = { status = 200, json = { background_job_id = "CS1", status = "processing", character_id = "char_9" } }
r = run(mkctx({ character_id = "char_9", edit_description = "now wearing armor", state_name = "armored" }))
check("cst success receipt", r.success == true and r.data.status == "submitted", r.error)
check("cst url", captured.url == "https://api.pixellab.ai/v2/create-character-state", captured.url)
check("cst body", captured.body:find('"character_id":"char_9"', 1, true) ~= nil
  and captured.body:find('"edit_description":"now wearing armor"', 1, true) ~= nil
  and captured.body:find('"state_name":"armored"', 1, true) ~= nil, captured.body)
r = run(mkctx({ character_id = "c", override_frame_size = "128x128", use_color_palette_from_reference = true, paperdoll_base = true }))
check("cst override_frame_size", captured.body:find('"override_frame_size":{"height":128,"width":128}', 1, true) ~= nil, captured.body)
check("cst palette flag", captured.body:find('"use_color_palette_from_reference":true', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({}))
check("cst character_id required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ character_id = "c", override_frame_size = "300x64" }))
check("cst override max 256", r.success == false, r.error)
r = run(mkctx({ character_id = "c", state_name = string.rep("x", 101) }))
check("cst state_name max 100", r.success == false and r.error:find("100", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ character_id = "c" }))
check("cst 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- character animate + character animation create ---------------------------
run = load_cmd("character_animate")
seed_file("cs.png", "CSF")
fixture = { status = 200, json = { background_job_ids = { "AD_s", "AD_n" }, directions = { "south", "north" },
  animation_group_id = "grp_1", status = "processing" } }
r = run(mkctx({ character_id = "char_9", action_description = "walking", frame_count = 8, directions = "south,north" }))
check("ca success receipt", r.success == true and r.data.status == "submitted", r.error)
check("ca multi job ids", r.data.job_ids ~= nil and #r.data.job_ids == 2, tostring(r.data.job_ids and table.concat(r.data.job_ids, ",")))
check("ca directions carried", r.data.directions ~= nil and r.data.directions.south == "AD_s", tostring(r.data.directions))
check("ca poll_with first id", r.data.poll_with == "job get AD_s", tostring(r.data.poll_with))
check("ca url", captured.url == "https://api.pixellab.ai/v2/animate-character", captured.url)
check("ca body character_id", captured.body:find('"character_id":"char_9"', 1, true) ~= nil, captured.body)
check("ca body dirs", captured.body:find('"directions":["south","north"]', 1, true) ~= nil, captured.body)
r = run(mkctx({ character_id = "c", mode = "skeleton-v3", template_animation_id = "ta_1",
  motion_adjustments = '{"stride": 0.5}', subject_description = "a knight", initial_pose = "standing" }))
check("ca mode/template", captured.body:find('"mode":"skeleton-v3"', 1, true) ~= nil
  and captured.body:find('"template_animation_id":"ta_1"', 1, true) ~= nil, captured.body)
check("ca motion sliders", captured.body:find('"arm_swing":0,"leg_extension":0,"posture":0,"stride":0.5', 1, true) ~= nil, captured.body)
r = run(mkctx({ character_id = "c", mode = "pixminimax", template_action = "punch",
  direction_prompts = '{"south": "punch facing south"}', keep_first_frame = true }))
check("ca template_action", captured.body:find('"template_action":"punch"', 1, true) ~= nil, captured.body)
check("ca direction_prompts", captured.body:find('"direction_prompts":{"south":"punch facing south"}', 1, true) ~= nil, captured.body)
check("ca keep_first_frame", captured.body:find('"keep_first_frame":true', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({}))
check("ca character_id required", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ character_id = "c", mode = "warp" }))
check("ca mode guard", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "c", template_action = "moonwalk" }))
check("ca template_action guard", r.success == false, r.error)
r = run(mkctx({ character_id = "c", frame_count = 2 }))
check("ca frame_count min 3", r.success == false, r.error)
r = run(mkctx({ character_id = "c", frame_count = 41 }))
check("ca frame_count max 40", r.success == false, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ character_id = "c" }))
check("ca 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

run = load_cmd("character_animation_create")
fixture = { status = 200, json = { background_job_ids = { "AN_e" }, directions = { "east" }, animation_group_id = "grp_2" } }
r = run(mkctx({ character_id = "char_9", animation_group_id = "grp_1", action_description = "running", directions = "east" }))
check("cac success receipt", r.success == true and r.data.status == "submitted", r.error)
check("cac url", captured.url == "https://api.pixellab.ai/v2/characters/animations", captured.url)
check("cac group carry", captured.body:find('"animation_group_id":"grp_1"', 1, true) ~= nil, captured.body)
check("cac group in data", r.data.animation_group_id == "grp_2", tostring(r.data.animation_group_id))
http_calls = 0
r = run(mkctx({}))
check("cac character_id required", r.success == false and http_calls == 0, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ character_id = "c" }))
check("cac 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- create object (1 direction) ----------------------------------------------
run = load_cmd("create_object")
fixture = { status = 200, json = { background_job_id = "CO1", status = "processing", object_id = "obj_1", n_frames = 1 } }
r = run(mkctx({ description = "a rusty key" }))
check("co success receipt", r.success == true and r.data.status == "submitted", r.error)
check("co object_id carried", r.data.object_id == "obj_1")
check("co url", captured.url == "https://api.pixellab.ai/v2/create-1-direction-object", captured.url)
r = run(mkctx({ description = "k", size = 64, view = "top-down", style_images = "ce.png,cn.png",
  item_descriptions = '["key head", "key shaft"]' }))
check("co body", captured.body:find('"size":64', 1, true) ~= nil
  and captured.body:find('"view":"top-down"', 1, true) ~= nil, captured.body)
check("co style_images array", captured.body:find('"style_images":[{"base64":', 1, true) ~= nil, captured.body)
check("co item_descriptions", captured.body:find('"item_descriptions":["key head","key shaft"]', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "k", size = 15 }))
check("co size min 16", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "k", size = 257 }))
check("co size max 256", r.success == false, r.error)
r = run(mkctx({ description = "k", view = "isometric" }))
check("co view enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "k", item_descriptions = '{"x": 1}' }))
check("co item_descriptions guard", r.success == false and r.error:find("JSON array of strings", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "k" }))
check("co 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- create object 8 directions -----------------------------------------------
run = load_cmd("create_object_8_directions")
fixture = { status = 200, json = { background_job_id = "CO8", status = "processing", object_id = "obj_2" } }
r = run(mkctx({ description = "a treasure chest", size = 64, view = "low top-down" }))
check("co8 success receipt", r.success == true and r.data.status == "submitted", r.error)
check("co8 url", captured.url == "https://api.pixellab.ai/v2/create-8-direction-object", captured.url)
r = run(mkctx({ description = "c", reference_image = "cf.png" }))
check("co8 reference", captured.body:find('"reference_image":{"base64":', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "c", style_object_id = "obj_1" }))
check("co8 style_object_id", captured.body:find('"style_object_id":"obj_1"', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "c", size = 23 }))
check("co8 size min 24", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "c", size = 169 }))
check("co8 size max 168", r.success == false, r.error)
r = run(mkctx({ description = "c", reference_image = "cf.png", style_image = "ce.png" }))
check("co8 ref xor style", r.success == false and r.error:find("not both", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "c", style_object_id = "o", style_image = "ce.png" }))
check("co8 style xor", r.success == false, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "c" }))
check("co8 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- create object pro flash --------------------------------------------------
run = load_cmd("create_object_pro_flash")
fixture = { status = 202, json = { background_job_id = "COF", status = "processing", object_id = "obj_3" } }
r = run(mkctx({ description = "a lantern", name = "Lantern", n_directions = 1 }))
check("cof success receipt", r.success == true and r.data.status == "submitted", r.error)
check("cof url", captured.url == "https://api.pixellab.ai/v2/create-object-pro-flash", captured.url)
check("cof n_directions 1", captured.body:find('"n_directions":1', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "l", first_frame = "cf.png" }))
check("cof first_frame", captured.body:find('"first_frame":{"base64":', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "l", source_image_id = "img_7" }))
check("cof source_image_id", captured.body:find('"source_image_id":"img_7"', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "l", first_frame = "cf.png", source_image_id = "img_7" }))
check("cof xor guard", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "l", n_directions = 4 }))
check("cof n_directions guard", r.success == false and r.error:find("1 or 8", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "l" }))
check("cof 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

print("")
-- ==== #9: image utilities ====================================================
seed_file("u1.png", PNG)

run = load_cmd("unzoom")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, image = { base64 = b64.encode("PNG9") },
  original_size = "256x256", unzoomed_size = "64x64", zoom_factor_detected = 4 } }
r = run(mkctx({ image = "u1.png" }))
check("uz sync", r.success == true and r.files ~= nil, r.error)
check("uz url", captured.url == "https://api.pixellab.ai/v2/unzoom", captured.url)
check("uz meta", r.meta.original_size == "256x256" and r.meta.zoom_factor_detected == 4, r.error)
r = run(mkctx({ image = "u1.png", quantize = 300 }))
check("uz quantize 256 max", r.success == false, r.error)
r = run(mkctx({ image = "u1.png", quantize = -5 }))
check("uz quantize -1 min", r.success == false, r.error)
r = run(mkctx({ image = "u1.png", quantize = 16 }))
check("uz quantize sent", captured.body:find('"quantize":16', 1, true) ~= nil, captured.body)
r = run(mkctx({}))
check("uz image required", r.success == false, r.error)

run = load_cmd("correct_pixelart")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, images = { { base64 = b64.encode("PNG9") } } } }
r = run(mkctx({ images = "u1.png" }))
check("cp sync", r.success == true and r.files ~= nil, r.error)
check("cp url", captured.url == "https://api.pixellab.ai/v2/correct-pixelart", captured.url)
r = run(mkctx({ images = "u1.png", strength = "0.5" }))
check("cp strength sent", captured.body:find('"strength":0.5', 1, true) ~= nil, captured.body)
r = run(mkctx({ images = "u1.png", strength = "1.5" }))
check("cp strength 0-1", r.success == false, r.error)
r = run(mkctx({}))
check("cp images required", r.success == false, r.error)

run = load_cmd("reduce_colors")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, images = { { base64 = b64.encode("PNG9") } },
  palette = { "#000000", "#ffffff" }, n_colors = 2 } }
r = run(mkctx({ images = "u1.png", num_colors = 16 }))
check("rc sync + palette data", r.success == true and r.data.n_colors == 2 and r.data.palette[1] == "#000000", r.error)
check("rc url", captured.url == "https://api.pixellab.ai/v2/reduce-colors", captured.url)
r = run(mkctx({ images = "u1.png", dithering = "4x4", dithering_strength = "7" }))
check("rc dithering body", captured.body:find('"dithering":"4x4"', 1, true) ~= nil
  and captured.body:find('"dithering_strength":7', 1, true) ~= nil, captured.body)
r = run(mkctx({ images = "u1.png", num_colors = 300 }))
check("rc num_colors 2-256", r.success == false, r.error)
r = run(mkctx({ images = "u1.png", dithering = "9x9" }))
check("rc dithering enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)

run = load_cmd("remove_background")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, image = { base64 = b64.encode("PNG9") } } }
r = run(mkctx({ image = "u1.png", image_size = "64x64" }))
check("rb sync", r.success == true and r.files ~= nil, r.error)
check("rb url", captured.url == "https://api.pixellab.ai/v2/remove-background", captured.url)
r = run(mkctx({ image = "u1.png", image_size = "64x64", text = "the dragon" }))
check("rb text body", captured.body:find('"text":"the dragon"', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "u1.png", image_size = "64x64", background_removal_task = "remove_complex_background" }))
check("rb brt body", captured.body:find('"background_removal_task":"remove_complex_background"', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "u1.png" }))
check("rb image_size required", r.success == false, r.error)
r = run(mkctx({ image = "u1.png", image_size = "64x64", text = string.rep("x", 501) }))
check("rb text 500 max", r.success == false, r.error)

run = load_cmd("resize")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, image = { base64 = b64.encode("PNG9") } } }
r = run(mkctx({ description = "a dragon", reference_image = "u1.png", reference_image_size = "64x64", target_size = "128x128" }))
check("rs sync", r.success == true and r.files ~= nil, r.error)
check("rs url", captured.url == "https://api.pixellab.ai/v2/resize", captured.url)
check("rs body", captured.body:find('"target_size":{"height":128,"width":128}', 1, true) ~= nil
  and captured.body:find('"reference_image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "d", reference_image = "u1.png", reference_image_size = "64x64", target_size = "128x128",
  view = "low top-down", direction = "north", init_image = "u1.png", init_image_strength = "120" }))
check("rs optional body", captured.body:find('"view":"low top-down"', 1, true) ~= nil
  and captured.body:find('"init_image_strength":120', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "d", reference_image = "u1.png", reference_image_size = "64x64", target_size = "128x128",
  init_image = "u1.png" }))
check("rs init strength optional", captured.body:find('"init_image_strength"', 1, true) == nil, captured.body)
r = run(mkctx({ description = "d", reference_image = "u1.png", target_size = "128x128" }))
check("rs ref size required", r.success == false and r.error:find("reference_image_size", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "d", reference_image = "u1.png", reference_image_size = "64x64", target_size = "300x128" }))
check("rs target 16-200", r.success == false, r.error)
r = run(mkctx({ description = "d", reference_image = "u1.png", reference_image_size = "64x64", target_size = "128x128",
  view = "isometric" }))
check("rs view enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "d", reference_image = "u1.png", reference_image_size = "64x64", target_size = "128x128" }))
check("rs 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

run = load_cmd("normal_map")
fixture = { status = 202, json = { background_job_id = "NM1", status = "processing" } }
r = run(mkctx({ image = "u1.png" }))
check("nm receipt", r.success == true and r.data.status == "submitted", r.error)
check("nm url", captured.url == "https://api.pixellab.ai/v2/normal-map", captured.url)
r = run(mkctx({ image = "u1.png", mode = "pro", convention = "directx", kind = "iso", frames = 8 }))
check("nm body", captured.body:find('"mode":"pro"', 1, true) ~= nil
  and captured.body:find('"frames":8', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "u1.png", strength = "2.5" }))
check("nm strength 0-2", r.success == false, r.error)
r = run(mkctx({ image = "u1.png", detail_softness = "5" }))
check("nm softness 0.6-3", r.success == false, r.error)
r = run(mkctx({ image = "u1.png", kind = "isometric" }))
check("nm kind enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ image = "u1.png" }))
check("nm 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

run = load_cmd("image_to_text")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.09 }, text = "a red apple sprite" } }
r = run(mkctx({ image = "u1.png" }))
check("it text", r.success == true and r.data.text == "a red apple sprite", r.error)
check("it url", captured.url == "https://api.pixellab.ai/v2/image-to-text", captured.url)
r = run(mkctx({ image = "u1.png", prompt = "what palette?" }))
check("it prompt body", captured.body:find('"prompt":"what palette?"', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "u1.png", prompt = string.rep("x", 2001) }))
check("it prompt 2000 max", r.success == false, r.error)
r = run(mkctx({}))
check("it image required", r.success == false, r.error)

run = load_cmd("enhance_animation_prompt")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, enhanced_prompt = "a dragon walking left, 4 frames" } }
r = run(mkctx({ first_frame = "u1.png", action = "walking" }))
check("ea prompt", r.success == true and r.data.prompt == "a dragon walking left, 4 frames", r.error)
check("ea url", captured.url == "https://api.pixellab.ai/v2/enhance-animation-v3-prompt", captured.url)
r = run(mkctx({ first_frame = "u1.png", action = "walk", last_frame = "u1.png", engine = "skeleton-v3", frame_count = 12 }))
check("ea body", captured.body:find('"last_frame":{"base64"', 1, true) ~= nil
  and captured.body:find('"engine":"skeleton-v3"', 1, true) ~= nil, captured.body)
r = run(mkctx({ first_frame = "u1.png", action = string.rep("x", 501) }))
check("ea action 500 max", r.success == false, r.error)
r = run(mkctx({ first_frame = "u1.png", action = "walk", engine = "v2" }))
check("ea engine enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ first_frame = "u1.png" }))
check("ea action required", r.success == false, r.error)
r = run(mkctx({ action = "walk" }))
check("ea first_frame required", r.success == false, r.error)

run = load_cmd("enhance_character_prompt")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, enhanced_prompt = "a tiny red apple sprite, side view" } }
r = run(mkctx({ description = "a tiny red apple", image_size = "64x64" }))
check("ec prompt", r.success == true and r.data.prompt ~= nil, r.error)
check("ec url", captured.url == "https://api.pixellab.ai/v2/enhance-character-v3-prompt", captured.url)
r = run(mkctx({ description = "d", image_size = "64x64", view = "isometric" }))
check("ec view enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "d" }))
check("ec image_size required", r.success == false, r.error)
r = run(mkctx({ image_size = "64x64" }))
check("ec description required", r.success == false, r.error)

run = load_cmd("enhance_pixen_prompt")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, enhanced_prompt = "a tiny red apple sprite on a plain background" } }
r = run(mkctx({ description = "a tiny red apple", image_size = "64x64" }))
check("epx prompt", r.success == true and r.data.prompt ~= nil, r.error)
check("epx url", captured.url == "https://api.pixellab.ai/v2/enhance-pixen-prompt", captured.url)
r = run(mkctx({ description = "a tiny red apple", image_size = "64x64", no_background = "true" }))
check("epx no_background", captured.body:find('"no_background":true', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "d", image_size = "64x64", outline = "lineless", detail = "low detail" }))
check("epx enums body", captured.body:find('"outline":"lineless"', 1, true) ~= nil
  and captured.body:find('"detail":"low detail"', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "d", image_size = "63x64" }))
check("epx %4", r.success == false, r.error)
r = run(mkctx({}))
check("epx description required", r.success == false, r.error)

-- ---- vfx ---------------------------------------------------------------
run = load_cmd("vfx_create")
fixture = { status = 202, json = { background_job_id = "VFX1", status = "processing", quoted_generations = 1 } }
r = run(mkctx({ description = "a fire trail, orange, 0.5s" }))
check("vfx receipt", r.success == true and r.data.status == "submitted", r.error)
check("vfx url", captured.url == "https://api.pixellab.ai/v2/vfx", captured.url)
check("vfx quoted", r.data.quoted_generations == 1, r.error)
r = run(mkctx({ description = "fx", sprite = "u1.png", sprite_frames = 4, sprite_fps = 12 }))
check("vfx sprite body", captured.body:find('"sprite":{"base64"', 1, true) ~= nil
  and captured.body:find('"sprite_frames":4', 1, true) ~= nil, captured.body)
r = run(mkctx({ description = "fx", effect_id = "e1", conversation = "c1", name = "Trail", game_pack = "true" }))
check("vfx change body", captured.body:find('"effect_id":"e1"', 1, true) ~= nil
  and captured.body:find('"game_pack":true', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ description = "fx", sprite_frames = 4 }))
check("vfx sprite_frames needs sprite", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ description = "fx", artist = "ultra" }))
check("vfx artist enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
r = run(mkctx({ description = "fx", name = string.rep("x", 81) }))
check("vfx name 80 max", r.success == false, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ description = "fx" }))
check("vfx 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

run = load_cmd("vfx_list")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, effects = { { id = "e1", name = "Trail" } } } }
r = run(mkctx({ limit = 5 }))
check("vl effects", r.success == true and r.data.effects[1].id == "e1", r.error)
check("vl query", captured.url:find("limit=5", 1, true) ~= nil, captured.url)
r = run(mkctx({ limit = 5, cursor_updated_at = "2026-12-30T00:00:00Z", cursor_id = "e1" }))
check("vl cursors", captured.url:find("cursor_updated_at=2026-12-30T00%3A00%3A00Z", 1, true) ~= nil
  and captured.url:find("cursor_id=e1", 1, true) ~= nil, captured.url)
r = run(mkctx({ limit = 101 }))
check("vl limit 1-100", r.success == false, r.error)

run = load_cmd("vfx_delete")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, success = true } }
r = run(mkctx({ effect_id = "e1" }))
check("vd ok", r.success == true and r.data.success == true, r.error)
check("vd url", captured.url == "https://api.pixellab.ai/v2/vfx/effects/e1", captured.url)
r = run(mkctx({}))
check("vd effect_id required", r.success == false, r.error)
-- ==== #8: editing + inpainting ==============================================
-- seeded filespace: the mkctx fs.read reads from TMP; seed_file writes there
seed_file("ei.png", PNG)
seed_file("ei2.png", PNG)
seed_file("ce.png", PNG)
seed_file("mask.png", PNG)

run = load_cmd("edit_image")
fixture = { status = 202, json = { background_job_id = "EI1", status = "processing" } }
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "give him a red cape", width = 64, height = 64 }))
check("ei receipt", r.success == true and r.data.status == "submitted", r.error)
check("ei url", captured.url == "https://api.pixellab.ai/v2/edit-image", captured.url)
check("ei body required five", captured.body:find('"description":"give him a red cape"', 1, true) ~= nil
  and captured.body:find('"width":64', 1, true) ~= nil
  and captured.body:find('"image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape", width = 64, height = 64, no_background = "false" }))
check("ei no_background explicit false", captured.body:find('"no_background":false', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape", width = 64, height = 64, text_guidance_scale = "3.5" }))
check("ei tgs", captured.body:find('"text_guidance_scale":3.5', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape", width = 64, height = 500 }))
check("ei canvas max 400", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape" }))
check("ei canvas required", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape", width = 64, height = 64, text_guidance_scale = "12" }))
check("ei tgs 1-10", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape", width = 64, height = 64, color_image = "ce.png" }))
check("ei color_image", captured.body:find('"color_image":{"base64"', 1, true) ~= nil, captured.body)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ image = "ei.png", image_size = "64x64", description = "cape", width = 64, height = 64 }))
check("ei 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- edit pixen --------------------------------------------------------------
run = load_cmd("edit_pixen")
fixture = { status = 202, json = { background_job_id = "EP1", status = "processing" } }
r = run(mkctx({ image = "ei.png", description = "make the armor gold" }))
check("ep receipt", r.success == true and r.data.status == "submitted", r.error)
check("ep url", captured.url == "https://api.pixellab.ai/v2/edit-image-pixen", captured.url)
check("ep minimal body", captured.body:find('"description":"make the armor gold"', 1, true) ~= nil
  and captured.body:find('"width"', 1, true) == nil, captured.body)
r = run(mkctx({ image = "ei.png", description = "cape", width = 128, height = 512 }))
check("ep target canvas", captured.body:find('"width":128', 1, true) ~= nil
  and captured.body:find('"height":512', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ image = "ei.png", description = "cape", width = 63 }))
check("ep %4", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ image = "ei.png", description = "cape", width = 128, height = 513 }))
check("ep side max 512", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", description = "cape", width = 12, height = 12 }))
check("ep area min 16x16", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", description = "cape", width = 512, height = 256 }))
check("ep area max 256x256", r.success == false, r.error)
r = run(mkctx({ image = "ei.png" }))
check("ep description required", r.success == false, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ image = "ei.png", description = "cape" }))
check("ep 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- edit pro flash ------------------------------------------------------------
run = load_cmd("edit_pro_flash")
fixture = { status = 202, json = { background_job_id = "EPF", status = "processing" } }
r = run(mkctx({ image = "ei.png", description = "add a hat" }))
check("epf receipt", r.success == true and r.data.status == "submitted", r.error)
check("epf url", captured.url == "https://api.pixellab.ai/v2/edit-image-pro-flash", captured.url)
check("epf method default text", captured.body:find('"method":"text"', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "ei.png", method = "reference", reference_image = "ce.png" }))
check("epf reference body", captured.body:find('"method":"reference"', 1, true) ~= nil
  and captured.body:find('"reference_image":{"base64"', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ image = "ei.png", method = "text" }))
check("epf text needs description", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ image = "ei.png", method = "reference" }))
check("epf reference needs image", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", method = "brush" }))
check("epf method enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ image = "ei.png", description = "hat" }))
check("epf 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- edit images pro -----------------------------------------------------------
run = load_cmd("edit_images_pro")
fixture = { status = 202, json = { background_job_id = "EIP", status = "processing" } }
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64},{"path":"ei2.png","width":32,"height":32}]',
  image_size = "64x64", description = "gold trim" }))
check("eip receipt", r.success == true and r.data.status == "submitted", r.error)
check("eip url", captured.url == "https://api.pixellab.ai/v2/edit-images-v2", captured.url)
check("eip members", captured.body:find('"edit_images":[{"height":64,"image":{"base64"', 1, true) ~= nil
  and captured.body:find('"width":64},{"height":32,"image":{"base64"', 1, true) ~= nil, captured.body)
check("eip output size", captured.body:find('"image_size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64}]', image_size = "128x128",
  method = "edit_with_reference", reference_image = "ce.png", reference_image_size = "64x64" }))
check("eip reference shape", captured.body:find('"reference_image":{"height":64,"image":{"base64"', 1, true) ~= nil
  and captured.body:find('"width":64}', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64}]', image_size = "256x256", description = "x" }))
check("eip tier 256 = 1 image", r.success == true and captured.body:find('"edit_images":[{', 1, true) ~= nil, r.error)
http_calls = 0
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64},{"path":"ei2.png","width":32,"height":32}]', image_size = "256x256", description = "x" }))
check("eip tier 256 rejects 2", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64}]', image_size = "100x100", description = "x",
  method = "edit_with_reference", reference_image = "ce.png", reference_image_size = "64x64" }))
check("eip tier 100 allows 3", r.success == true, r.error)
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64},{"path":"ei2.png","width":32,"height":32},{"path":"ei.png","width":64,"height":64},{"path":"ei2.png","width":32,"height":32},{"path":"ei.png","width":64,"height":64}]',
  image_size = "100x100", method = "edit_with_reference", reference_image = "ce.png", reference_image_size = "64x64" }))
check("eip tier 100 rejects 5", r.success == false, r.error)
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64}]', image_size = "64x64", description = "x" }))
check("eip member w+h", r.success == false, r.error)
r = run(mkctx({ edit_images = '[{"path":"missing.png","width":64,"height":64}]', image_size = "64x64", description = "x" }))
check("eip member path read", r.success == false and r.error:find("could not be read", 1, true) ~= nil, r.error)
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64}]', image_size = "64x64" }))
check("eip text needs description", r.success == false, r.error)
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64}]', image_size = "64x64",
  method = "edit_with_reference", reference_image = "ce.png" }))
check("eip reference needs size", r.success == false and r.error:find("reference_image_size", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ edit_images = '[{"path":"ei.png","width":64,"height":64}]', image_size = "64x64", description = "x" }))
check("eip 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- asset save -----------------------------------------------------------------
run = load_cmd("asset_save")
fixture = { status = 200, json = { usage = { cost_if_paid = 0.0 }, action = "replaced", target = "character:7:south",
  kind = "rotation", width = 64, height = 64, frame_count = 1, changed_pixels = 42 } }
r = run(mkctx({ target = "character:7:south", image = "ei.png" }))
check("as sync success", r.success == true and r.data.action == "replaced", r.error)
check("as url", captured.url == "https://api.pixellab.ai/v2/save-to-asset", captured.url)
check("as data passthrough", r.data.changed_pixels == 42 and r.data.frame_count == 1, r.error)
r = run(mkctx({ target = "character:7:south", frames = '["ei.png","ei2.png"]' }))
check("as frames array", captured.body:find('"frames":[{"base64"', 1, true) ~= nil, captured.body)
r = run(mkctx({ target = "gallery:new", image = "ei.png", name = "Hero", description = "the hero" }))
check("as gallery:new", captured.body:find('"name":"Hero"', 1, true) ~= nil
  and captured.body:find('"description":"the hero"', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ target = "character:7:south" }))
check("as image xor frames", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ target = "character:7:south", image = "ei.png", frames = '["ei.png"]' }))
check("as xor guard", r.success == false, r.error)
r = run(mkctx({ target = "character:7:south", image = "ei.png", name = "X" }))
check("as name gallery-only", r.success == false and r.error:find("gallery:new", 1, true) ~= nil, r.error)
r = run(mkctx({ target = "gallery:new", image = "ei.png", frames = nil, description = "" , name = "" }))
check("as empty strings ok", r.success == true, r.error)
fixture = { status = 400, json = { detail = "bad target" } }
r = run(mkctx({ target = "nope", image = "ei.png" }))
check("as 400 mapped", r.success == false, r.error)

-- ---- inpaint pro ------------------------------------------------------------------
run = load_cmd("inpaint_pro")
fixture = { status = 202, json = { background_job_id = "IP1", status = "processing" } }
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "64x64", description = "a glowing sword" }))
check("ip receipt", r.success == true and r.data.status == "submitted", r.error)
check("ip url", captured.url == "https://api.pixellab.ai/v2/inpaint-v3", captured.url)
check("ip InpaintImage shape", captured.body:find('"inpainting_image":{"image":{"base64"', 1, true) ~= nil
  and captured.body:find('"size":{"height":64,"width":64}', 1, true) ~= nil, captured.body)
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "64x64", description = "sword", crop_to_mask = "false" }))
check("ip crop false sendable", captured.body:find('"crop_to_mask":false', 1, true) ~= nil, captured.body)
http_calls = 0
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "96x96", description = "sword" }))
check("ip mask dims mismatch", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "64x64" }))
check("ip description required", r.success == false, r.error)
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "20x20",
  mask_image = "mask.png", mask_image_size = "20x20", description = "sword" }))
check("ip 32 min", r.success == false, r.error)
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "64x64", description = "sword", bounding_box = '{"x":-1,"y":0,"width":10,"height":10}' }))
check("ip bbox x >= 0", r.success == false, r.error)
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "64x64", description = "sword", bounding_box = '{"x":1,"y":2,"width":10,"height":10}' }))
check("ip bbox ok", r.success == true and captured.body:find('"bounding_box":{"height":10,"width":10,"x":1,"y":2}', 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ inpainting_image = "ei.png", inpainting_image_size = "64x64",
  mask_image = "mask.png", mask_image_size = "64x64", description = "sword" }))
check("ip 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ---- inpaint pro flash ------------------------------------------------------------
run = load_cmd("inpaint_pro_flash")
fixture = { status = 202, json = { background_job_id = "IPF", status = "processing" } }
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "a glowing sword" }))
check("ipf receipt", r.success == true and r.data.status == "submitted", r.error)
check("ipf url", captured.url == "https://api.pixellab.ai/v2/inpaint-image-pro-flash", captured.url)
check("ipf crop true always", captured.body:find('"crop_to_mask":true', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "sword",
  output_method = "New layer with changes", background_removal_task = "remove_complex_background" }))
check("ipf enums body", captured.body:find('"output_method":"New layer with changes"', 1, true) ~= nil
  and captured.body:find('"background_removal_task":"remove_complex_background"', 1, true) ~= nil, captured.body)
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "sword",
  context_image = "ce.png", bounding_box = '{"x":0,"y":0,"width":16,"height":16}' }))
check("ipf context needs bbox", r.success == true
  and captured.body:find('"context_image":{"base64"', 1, true) ~= nil, r.error)
http_calls = 0
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "sword", context_image = "ce.png" }))
check("ipf context without bbox", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "sword", crop_to_mask = "false" }))
check("ipf crop const true", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", mask_image = "mask.png" }))
check("ipf description required", r.success == false, r.error)
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "sword", output_method = "scrap it" }))
check("ipf output_method enum", r.success == false and r.error:find("must be one of", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "no funds" } }
r = run(mkctx({ image = "ei.png", mask_image = "mask.png", description = "sword" }))
check("ipf 402 mapped", r.success == false and r.error:find("insufficient balance") ~= nil, r.error)

-- ==== #10: character library ===================================================
local function readback(p)
  local f = io.open(TMP .. "/" .. p, "rb")
  if not f then return nil end
  local d = f:read("*a")
  f:close()
  return d
end
seed_file("u1.png", PNG)

-- character list: defaults + URL + page file
run = load_cmd("character_list")
fixture = { status = 200, json = { characters = { { id = "c1", name = "Hero" } }, total = 7 } }
r = run(mkctx({}))
check("cl url defaults", captured.method == "GET" and captured.url:find("/v2/characters?", 1, true) ~= nil and captured.url:find("limit=50", 1, true) ~= nil and captured.url:find("offset=0", 1, true) ~= nil, captured.url)
check("cl data", r.success == true and #r.data.rows == 1 and r.data.count == 7, r.error)
check("cl file", type(r.data.file) == "string" and readback(r.data.file) ~= nil, r.error)
r = run(mkctx({ limit = "2", offset = "3" }))
check("cl explicit", captured.url:find("/v2/characters?", 1, true) ~= nil and captured.url:find("limit=2", 1, true) ~= nil and captured.url:find("offset=3", 1, true) ~= nil, captured.url)
r = run(mkctx({ limit = "101" }))
check("cl limit range", r.success == false and r.error:find("1-100", 1, true) ~= nil, r.error)
r = run(mkctx({ limit = "2.5" }))
check("cl limit int", r.success == false, r.error)
r = run(mkctx({ offset = "-1" }))
check("cl offset range", r.success == false, r.error)

-- character get
run = load_cmd("character_get")
fixture = { status = 200, json = { id = "abc123", name = "Hero", animation_count = 2 } }
r = run(mkctx({ character_id = "abc123" }))
check("cg url", captured.url == "https://api.pixellab.ai/v2/characters/abc123", captured.url)
check("cg data", r.success == true and r.data.id == "abc123", r.error)
fixture = { status = 404, json = { detail = "nope" } }
r = run(mkctx({ character_id = "zz" }))
check("cg 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)

-- declared-request commands: the kernel performs the PATCH; the script reads ctx.request
local reqok = { status = 200, json = { id = "abc123", name = "Hero II" } }
run = load_cmd("character_rename")
r = run(mkctx({ character_id = "abc123", name = "Hero II" }, nil, reqok))
check("cr ok", r.success == true and r.data.name == "Hero II", r.error)
r = run(mkctx({ character_id = "abc123", name = "x" }, nil, nil))
check("cr no request", r.success == false and r.error:find("declared", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "abc123", name = "x" }, nil, { error = "timeout" }))
check("cr transport", r.success == false and r.error:find("failed", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "abc123", name = "x" }, nil, { status = 404, json = { detail = "none" } }))
check("cr 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "abc123", name = "x" }, nil, { status = 409 }))
check("cr 409", r.success == false and r.error:find("no state group", 1, true) ~= nil, r.error)
run = load_cmd("character_state_rename")
r = run(mkctx({ character_id = "abc123", state_name = "Idle", prompt = "armored hero" }, nil, reqok))
check("csr ok", r.success == true, r.error)
run = load_cmd("character_tags_set")
r = run(mkctx({ character_id = "abc123", tags_json = '["wizard","magic"]' }, nil, { status = 200, json = { tags = { "wizard", "magic" } } }))
check("cts ok", r.success == true and r.data.tags[1] == "wizard", r.error)
r = run(mkctx({ character_id = "abc123", tags_json = "[]" }, nil, { status = 400 }))
check("cts 400", r.success == false and r.error:find("tag format", 1, true) ~= nil, r.error)

-- delete / duplicate / ungroup
run = load_cmd("character_delete")
fixture = { status = 200, json = { success = true, character_id = "abc123", files_deleted = 3, animations_deleted = 1 } }
r = run(mkctx({ character_id = "abc123" }))
check("cd url", captured.method == "DELETE" and captured.url == "https://api.pixellab.ai/v2/characters/abc123", captured.url)
check("cd fields", r.success == true and r.data.files_deleted == 3, r.error)
fixture = { status = 200, json = { success = true, error = "partial cleanup failure" } }
r = run(mkctx({ character_id = "abc123" }))
check("cd error field surfaced", r.success == true and r.data.error == "partial cleanup failure", r.error)
fixture = { status = 200, json = { id = "new1", group_id = "g1", name = "Hero (copy)", state_name = "Idle" } }
run = load_cmd("character_duplicate")
r = run(mkctx({ character_id = "abc123" }))
check("cdup url", captured.method == "POST" and captured.url == "https://api.pixellab.ai/v2/characters/abc123/duplicate", captured.url)
check("cdup data", r.success == true and r.data.id == "new1" and r.data.name == "Hero (copy)", r.error)
run = load_cmd("character_ungroup")
r = run(mkctx({ character_id = "abc123" }))
check("cung url", captured.url == "https://api.pixellab.ai/v2/characters/abc123/ungroup", captured.url)
check("cung data", r.success == true and r.data.id == "new1", r.error)

-- canvas set
run = load_cmd("character_canvas_set")
r = run(mkctx({ character_id = "abc123", image_size = "64x64" }))
check("ccs url", captured.method == "POST" and captured.url == "https://api.pixellab.ai/v2/characters/abc123/canvas", captured.url)
check("ccs body", captured.body:find('{"image_size":{"height":64,"width":64}}', 1, true) ~= nil, captured.body)
r = run(mkctx({ character_id = "abc123", image_size = "63x64" }))
check("ccs step", r.success == false and r.error:find("divisible by 4", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "abc123", image_size = "8x8" }))
check("ccs min ok", r.success == true, r.error)
r = run(mkctx({ character_id = "abc123", image_size = "4x64" }))
check("ccs min bound", r.success == false, r.error)
r = run(mkctx({ character_id = "abc123", image_size = "300x64" }))
check("ccs max w", r.success == false, r.error)
r = run(mkctx({ character_id = "abc123", image_size = "100x300" }))
check("ccs max h", r.success == false, r.error)
r = run(mkctx({ character_id = "abc123", image_size = "100x64" }))
check("ccs nonsquare ok", r.success == true, r.error)

-- exports (binary 200 -> files)
local zbody = "PK\003\004zipdata"
local gbody = "GIF89a-frame"
local abody = "aseprite-bytes"
fixture = { status = 200, json = nil, body = zbody }
run = load_cmd("character_export_zip")
r = run(mkctx({ character_id = "abc123" }))
check("cez url", captured.url == "https://api.pixellab.ai/v2/characters/abc123/zip", captured.url)
check("cez file", r.success == true and r.files[1] ~= nil and readback(r.files[1].path) == zbody, r.error)
r = run(mkctx({ character_id = "abc123", states = "s1,s2" }))
check("cez states query", captured.url:find("states=", 1, true) ~= nil and captured.url:find("s1", 1, true) ~= nil, captured.url)
fixture = { status = 200, json = nil, body = zbody }
run = load_cmd("character_export_spritesheet")
r = run(mkctx({ character_id = "abc123", outfit = "worn" }))
check("ces url", captured.url:find("/spritesheet?outfit=worn", 1, true) ~= nil, captured.url)
check("ces file", r.success == true and r.files[1].path:find("spritesheet", 1, true) ~= nil, r.error)
fixture = { status = 200, json = nil, body = gbody }
run = load_cmd("character_export_gif")
r = run(mkctx({ character_id = "abc123" }))
check("ceg url bare", captured.url == "https://api.pixellab.ai/v2/characters/abc123/gif", captured.url)
check("ceg file", r.success == true and readback(r.files[1].path) == gbody, r.error)
r = run(mkctx({ character_id = "abc123", animation_group_id = "ag1", direction = "south", outfit = "worn" }))
check("ceg three query", captured.url:find("animation_group_id=ag1", 1, true) ~= nil and captured.url:find("direction=south", 1, true) ~= nil and captured.url:find("outfit=worn", 1, true) ~= nil, captured.url)
fixture = { status = 200, json = nil, body = abody }
run = load_cmd("character_export_aseprite")
r = run(mkctx({ character_id = "abc123" }))
check("cea url", captured.url == "https://api.pixellab.ai/v2/characters/abc123/aseprite", captured.url)
check("cea file", r.success == true and readback(r.files[1].path) == abody, r.error)
fixture = { status = 423, json = { detail = "busy" } }
run = load_cmd("character_export_zip")
r = run(mkctx({ character_id = "abc123" }))
check("cez 423", r.success == false and r.error:find("still being generated", 1, true) ~= nil, r.error)
fixture = { status = 409, json = { detail = "nothing worn" } }
run = load_cmd("character_export_spritesheet")
r = run(mkctx({ character_id = "abc123", outfit = "worn" }))
check("ces 409", r.success == false and r.error:find("outfit", 1, true) ~= nil, r.error)

-- ==== #14: object library =====================================================
-- object list: defaults + URL + page file
run = load_cmd("object_list")
fixture = { status = 200, json = { objects = { { id = "o1", name = "Chest" } }, total = 3 } }
r = run(mkctx({}))
check("ol url defaults", captured.method == "GET" and captured.url:find("/v2/objects?", 1, true) ~= nil and captured.url:find("limit=50", 1, true) ~= nil and captured.url:find("offset=0", 1, true) ~= nil, captured.url)
check("ol data", r.success == true and #r.data.rows == 1 and r.data.count == 3, r.error)
check("ol file", type(r.data.file) == "string" and readback(r.data.file) ~= nil, r.error)
r = run(mkctx({ limit = "101" }))
check("ol limit range", r.success == false, r.error)
r = run(mkctx({ offset = "-1" }))
check("ol offset range", r.success == false, r.error)

-- object get
run = load_cmd("object_get")
fixture = { status = 200, json = { id = "o1", name = "Chest", animation_count = 1 } }
r = run(mkctx({ object_id = "o1" }))
check("og url", captured.url == "https://api.pixellab.ai/v2/objects/o1", captured.url)
check("og data", r.success == true and r.data.id == "o1", r.error)
fixture = { status = 404, json = { detail = "gone" } }
r = run(mkctx({ object_id = "zz" }))
check("og 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)

-- declared-request commands read ctx.request
local oreq = { status = 200, json = { id = "o1", name = "Chest II" } }
run = load_cmd("object_rename")
r = run(mkctx({ object_id = "o1", name = "Chest II" }, nil, oreq))
check("or ok", r.success == true and r.data.name == "Chest II", r.error)
r = run(mkctx({ object_id = "o1", name = "x" }, nil, nil))
check("or no request", r.success == false and r.error:find("declared", 1, true) ~= nil, r.error)
r = run(mkctx({ object_id = "o1", name = "x" }, nil, { status = 409 }))
check("or 409", r.success == false and r.error:find("no state group", 1, true) ~= nil, r.error)
run = load_cmd("object_state_rename")
r = run(mkctx({ object_id = "o1", state_name = "lid open" }, nil, oreq))
check("osr ok", r.success == true, r.error)
run = load_cmd("object_tags_set")
r = run(mkctx({ object_id = "o1", tags_json = '["chest","wooden"]' }, nil, { status = 200, json = { tags = { "chest", "wooden" } } }))
check("ots ok", r.success == true and r.data.tags[1] == "chest", r.error)
r = run(mkctx({ object_id = "o1", tags_json = "[]" }, nil, { status = 400 }))
check("ots 400", r.success == false and r.error:find("tag format", 1, true) ~= nil, r.error)
run = load_cmd("object_animation_rename")
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", display_name = "open" }, nil, { status = 200, json = { animation_group_id = "ag1", display_name = "open" } }))
check("oar ok", r.success == true and r.data.display_name == "open", r.error)
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", display_name = "x" }, nil, { status = 404 }))
check("oar 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)

-- delete / duplicate / ungroup
run = load_cmd("object_delete")
fixture = { status = 200, json = { success = true, object_id = "o1" } }
r = run(mkctx({ object_id = "o1" }))
check("od url", captured.method == "DELETE" and captured.url == "https://api.pixellab.ai/v2/objects/o1", captured.url)
check("od data", r.success == true and r.data.success == true, r.error)
fixture = { status = 200, json = { success = true, error = "orphan frames left" } }
r = run(mkctx({ object_id = "o1" }))
check("od error surfaced", r.success == true and r.data.error == "orphan frames left", r.error)
run = load_cmd("object_duplicate")
fixture = { status = 200, json = { id = "o9", group_id = "g1", name = "Chest (copy)", state_name = "closed" } }
r = run(mkctx({ object_id = "o1" }))
check("odup url", captured.method == "POST" and captured.url == "https://api.pixellab.ai/v2/objects/o1/duplicate", captured.url)
check("odup data", r.success == true and r.data.id == "o9", r.error)
run = load_cmd("object_ungroup")
r = run(mkctx({ object_id = "o1" }))
check("oung url", captured.url == "https://api.pixellab.ai/v2/objects/o1/ungroup", captured.url)
check("oung data", r.success == true and r.data.id == "o9", r.error)

-- canvas set: 8-400 %4 grammar
run = load_cmd("object_canvas_set")
fixture = { status = 200, json = { id = "o1", canvas = "96x400" } }
r = run(mkctx({ object_id = "o1", image_size = "96x400" }))
check("ocs url", captured.method == "POST" and captured.url == "https://api.pixellab.ai/v2/objects/o1/canvas", captured.url)
check("ocs body", captured.body:find('{"image_size":{"height":400,"width":96}}', 1, true) ~= nil, captured.body)
check("ocs max ok", r.success == true, r.error)
r = run(mkctx({ object_id = "o1", image_size = "404x64" }))
check("ocs max w bound", r.success == false, r.error)
r = run(mkctx({ object_id = "o1", image_size = "8x8" }))
check("ocs min ok", r.success == true, r.error)
r = run(mkctx({ object_id = "o1", image_size = "50x64" }))
check("ocs step", r.success == false and r.error:find("divisible by 4", 1, true) ~= nil, r.error)

-- animation delete: guard + query
run = load_cmd("object_animation_delete")
fixture = { status = 200, json = { success = true, deleted_count = 2 } }
http_calls = 0
r = run(mkctx({ object_id = "o1" }))
check("oad no target", r.success == false and http_calls == 0, r.error)
r = run(mkctx({ object_id = "o1", animation_type = "open" }))
check("oad type url", captured.method == "DELETE" and captured.url:find("/animations?animation_type=open", 1, true) ~= nil, captured.url)
check("oad data", r.success == true and r.data.deleted_count == 2, r.error)
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", direction = "south" }))
check("oad group+dir", captured.url:find("animation_group_id=ag1", 1, true) ~= nil and captured.url:find("direction=south", 1, true) ~= nil, captured.url)
fixture = { status = 409, json = { detail = "ambiguous" } }
r = run(mkctx({ object_id = "o1", animation_type = "open" }))
check("oad 409", r.success == false, r.error)

-- animation mirror: enum + body
run = load_cmd("object_animation_mirror")
fixture = { status = 200, json = { animation_group_id = "ag1", source_direction = "east", target_direction = "west", frames_created = 4 } }
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", source_direction = "east" }))
check("oam url", captured.method == "POST" and captured.url == "https://api.pixellab.ai/v2/objects/o1/animations/ag1/mirror", captured.url)
check("oam body", captured.body:find('{"source_direction":"east"}', 1, true) ~= nil, captured.body)
check("oam data", r.success == true and r.data.target_direction == "west", r.error)
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", source_direction = "north" }))
check("oam north refused", r.success == false and r.error:find("north-west", 1, true) ~= nil, r.error)
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", source_direction = "bogus" }))
check("oam enum", r.success == false, r.error)

-- exports (binary 200 -> files)
local zbody = "PK\003\004zipdata"
local gbody = "GIF89a-frame"
local abody = "aseprite-bytes"
fixture = { status = 200, json = nil, body = zbody }
run = load_cmd("object_export_zip")
r = run(mkctx({ object_id = "o1" }))
check("oez url", captured.url == "https://api.pixellab.ai/v2/objects/o1/zip", captured.url)
check("oez file", r.success == true and readback(r.files[1].path) == zbody, r.error)
run = load_cmd("object_export_spritesheet")
fixture = { status = 200, json = nil, body = zbody }
r = run(mkctx({ object_id = "o1" }))
check("oes url", captured.url == "https://api.pixellab.ai/v2/objects/o1/spritesheet", captured.url)
check("oes file", r.success == true and r.files[1].path:find("spritesheet", 1, true) ~= nil, r.error)
run = load_cmd("object_export_gif")
fixture = { status = 200, json = nil, body = gbody }
r = run(mkctx({ object_id = "o1" }))
check("oeg url bare", captured.url == "https://api.pixellab.ai/v2/objects/o1/gif", captured.url)
check("oeg file", r.success == true and readback(r.files[1].path) == gbody, r.error)
r = run(mkctx({ object_id = "o1", animation_group_id = "ag1", direction = "south" }))
check("oeg query", captured.url:find("animation_group_id=ag1", 1, true) ~= nil and captured.url:find("direction=south", 1, true) ~= nil, captured.url)
run = load_cmd("object_export_aseprite")
fixture = { status = 200, json = nil, body = abody }
r = run(mkctx({ object_id = "o1" }))
check("oea url", captured.url == "https://api.pixellab.ai/v2/objects/o1/aseprite", captured.url)
check("oea file", r.success == true and readback(r.files[1].path) == abody, r.error)
fixture = { status = 400, json = { detail = "no rotations" } }
run = load_cmd("object_export_spritesheet")
r = run(mkctx({ object_id = "o1" }))
check("oes 400", r.success == false and r.error:find("export refused", 1, true) ~= nil, r.error)

-- ==== #11: character animations + equipment ====
run = load_cmd("character_animation_delete")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, success = true, deleted_count = 3, label = "x" } }
r = run(mkctx({ character_id = "c1", animation_type = "walk" }))
check("cad url", captured.url == "https://api.pixellab.ai/v2/characters/c1/animations?animation_type=walk", captured.url)
check("cad ok", r.success == true and r.data.deleted_count == 3, r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", direction = "south" }))
check("cad query", captured.url:find("animation_group_id=g1", 1, true) ~= nil and captured.url:find("direction=south", 1, true) ~= nil, captured.url)
r = run(mkctx({ character_id = "c1" }))
check("cad bare wipe allowed", r.success == true, r.error)
fixture = { status = 404, json = { detail = "none" } }
r = run(mkctx({ character_id = "zz" }))
check("cad 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)

run = load_cmd("character_animation_delete_group")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, animation_group_id = "g1", deleted_directions = 4, label = "x" } }
r = run(mkctx({ character_id = "c1", animation_group_id = "g1" }))
check("cag url", captured.url == "https://api.pixellab.ai/v2/characters/c1/animations/g1", captured.url)
check("cag ok", r.success == true and r.data.deleted_directions == 4, r.error)
r = run(mkctx({ character_id = "c1" }))
check("cag needs group", r.success == false and r.error:find("animation_group_id required", 1, true) ~= nil, r.error)

run = load_cmd("character_animation_delete_direction")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, animation_group_id = "g1", deleted_directions = 1, label = "x" } }
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", direction = "south" }))
check("cadd url", captured.url == "https://api.pixellab.ai/v2/characters/c1/animations/g1/directions/south", captured.url)
check("cadd ok", r.success == true, r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1" }))
check("cadd needs direction", r.success == false and r.error:find("direction required", 1, true) ~= nil, r.error)

run = load_cmd("character_animation_mirror")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, animation_group_id = "g1", source_direction = "east", target_direction = "west", frames_created = 6 } }
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", source_direction = "east" }))
check("cam url", captured.url == "https://api.pixellab.ai/v2/characters/c1/animations/g1/mirror", captured.url)
check("cam body", captured.body == '{"source_direction":"east"}', captured.body)
check("cam ok", r.success == true and r.data.frames_created == 6, r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", source_direction = "north" }))
check("cam north refused", r.success == false and r.error:find("no horizontal mirror", 1, true) ~= nil, r.error)

-- declared-request: character animation rename
local reqok = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, animation_group_id = "g1", display_name = "Walk II", directions_renamed = 4 } }
run = load_cmd("character_animation_rename")
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", display_name = "Walk II" }, nil, reqok))
check("car ok", r.success == true and r.data.display_name == "Walk II", r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", display_name = "Walk II" }, nil, nil))
check("car no request", r.success == false and r.error:find("declared", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", display_name = "x" }, nil, { status = 404, json = { detail = "none" } }))
check("car 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)

run = load_cmd("character_equipment_get")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, items = { { id = "it1", slot = "hand", name = "sword" } } } }
r = run(mkctx({ character_id = "c1" }))
check("ceg url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment", captured.url)
check("ceg ok", r.success == true and r.data.items[1].name == "sword", r.error)

run = load_cmd("character_equipment_export")
fixture = { status = 200, json = nil, body = "ZIPEQUIP" }
r = run(mkctx({ character_id = "c1" }))
check("cex url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/export", captured.url)
check("cex file", r.success == true and readback(r.files[1].path) == "ZIPEQUIP", r.error)

run = load_cmd("equipment_item_create")
fixture = { status = 200, json = { job_id = "J9", usage = { type = "usd", usd = 0.2 }, status = "queued" } }
r = run(mkctx({ character_id = "c1", slot = "hands", description = "a plain iron sword" }))
check("eic url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/items", captured.url)
check("eic body", captured.body == '{"description":"a plain iron sword","slot":"hands"}', captured.body)
check("eic receipt", r.success == true and r.data.status == "submitted" and r.data.job_id == "J9" and r.data.poll_with == "job get J9", r.error)
r = run(mkctx({ character_id = "c1", slot = "hands", description = "sword", name = "Ice", use_palette = false, estimate = true }))
check("eic body2", captured.body == '{"description":"sword","estimate":true,"name":"Ice","slot":"hands","use_palette":false}', captured.body)
r = run(mkctx({ character_id = "c1", slot = "hips", description = "x" }))
check("eic bad slot", r.success == false and r.error:find("slot", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "c1", slot = "hands" }))
check("eic needs desc", r.success == false and r.error:find("description required", 1, true) ~= nil, r.error)
fixture = { status = 402, json = { detail = "payment required" } }
r = run(mkctx({ character_id = "c1", slot = "hands", description = "x" }))
check("eic 402 passthrough", r.success == false and r.error:find("payment required", 1, true) ~= nil, r.error)

run = load_cmd("equipment_item_delete")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, deleted_count = 1, label = "x" } }
r = run(mkctx({ character_id = "c1", item_id = "it1" }))
check("eid url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/items/it1", captured.url)
check("eid ok", r.success == true and r.data.deleted_count == 1, r.error)
r = run(mkctx({ character_id = "c1" }))
check("eid needs item", r.success == false and r.error:find("item_id required", 1, true) ~= nil, r.error)

run = load_cmd("equipment_item_recolour")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, item_id = "it1" } }
r = run(mkctx({ character_id = "c1", item_id = "it1", colour = "steel" }))
check("eir url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/items/it1/recolour", captured.url)
check("eir body", captured.body == '{"colour":"steel"}', captured.body)
check("eir ok", r.success == true, r.error)
r = run(mkctx({ character_id = "c1", item_id = "it1" }))
check("eir needs colour", r.success == false and r.error:find("colour required", 1, true) ~= nil, r.error)

run = load_cmd("equipment_item_wear")
fixture = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, item_id = "it1", worn = true } }
r = run(mkctx({ character_id = "c1", item_id = "it1", worn = true }))
check("eiw url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/items/it1/wear", captured.url)
check("eiw body true", captured.body == '{"worn":true}', captured.body)
check("eiw ok", r.success == true, r.error)
r = run(mkctx({ character_id = "c1", item_id = "it1", worn = false }))
check("eiw body false", captured.body == '{"worn":false}', captured.body)
r = run(mkctx({ character_id = "c1", item_id = "it1" }))
check("eiw needs worn", r.success == false and r.error:find("worn required", 1, true) ~= nil, r.error)

run = load_cmd("equipment_wear_on_animation")
fixture = { status = 200, json = { job_id = "JW", usage = { type = "usd", usd = 0.5 }, status = "queued" } }
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", item_ids = "i1,i2", directions = "south,east", estimate = true }))
check("eoa url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/animations/g1", captured.url)
check("eoa body", captured.body == '{"directions":["south","east"],"estimate":true,"item_ids":["i1","i2"]}', captured.body)
check("eoa receipt", r.success == true and r.data.status == "submitted" and r.data.poll_with == "job get JW", r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", directions = "south,up" }))
check("eoa bad direction", r.success == false and r.error:find("not a direction", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1", item_ids = " , ," }))
check("eoa empty ids", r.success == false and r.error:find("no usable ids", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "c1", animation_group_id = "g1" }))
check("eoa default empty body", captured.body == "[]", captured.body)

run = load_cmd("equipment_fit_hair")
fixture = { status = 200, json = { job_id = "JH", usage = { type = "usd", usd = 0.3 } } }
r = run(mkctx({ character_id = "c1" }))
check("efh url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/fit-hair", captured.url)
check("efh receipt", r.success == true and r.data.poll_with == "job get JH", r.error)
r = run(mkctx({ character_id = "c1", estimate = true }))
check("efh estimate", captured.body == '{"estimate":true}', captured.body)

run = load_cmd("equipment_take_apart")
fixture = { status = 200, json = { job_id = "JT", usage = { type = "usd", usd = 0.4 } } }
r = run(mkctx({ character_id = "c1", from_character_id = "c2" }))
check("eta url", captured.url == "https://api.pixellab.ai/v2/characters/c1/equipment/take-apart", captured.url)
check("eta body", captured.body == '{"from_character_id":"c2"}', captured.body)
check("eta receipt", r.success == true and r.data.poll_with == "job get JT", r.error)
r = run(mkctx({ character_id = "c1" }))
check("eta needs from", r.success == false and r.error:find("from_character_id required", 1, true) ~= nil, r.error)

-- declared-request: equipment item rename
local reqok2 = { status = 200, json = { usage = { type = "usd", usd = 0.1 }, item_id = "it1", name = "Ice" } }
run = load_cmd("equipment_item_rename")
r = run(mkctx({ character_id = "c1", item_id = "it1", name = "Ice" }, nil, reqok2))
check("eirename ok", r.success == true and r.data.name == "Ice", r.error)
r = run(mkctx({ character_id = "c1", item_id = "it1", name = "Ice" }, nil, nil))
check("eirename no request", r.success == false and r.error:find("declared", 1, true) ~= nil, r.error)
r = run(mkctx({ character_id = "c1", item_id = "it1", name = "Ice" }, nil, { status = 404, json = { detail = "none" } }))
check("eirename 404", r.success == false and r.error:find("not found", 1, true) ~= nil, r.error)




if failures == 0 then
  print("test_commands: ALL OK")
else
  print("test_commands: " .. failures .. " FAILURES")
  os.exit(1)
end

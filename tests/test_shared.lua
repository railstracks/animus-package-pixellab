-- test_shared.lua — unit tests for _shared helpers (plain lua5.4, no sandbox)
-- Run: lua tests/test_shared.lua

local shared = dofile("scripts/_shared.lua")

-- Sandbox-global stubs (kernel provides these; shape per SANDBOX.md)
local function b64_encode(s)
  local B = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  return (s:gsub(".", function(c)
    local n = c:byte()
    local b1, rem = math.floor(n / 16), n % 16
    local enc = B:sub(b1 + 1, b1 + 1) .. B:sub(rem + 1, rem + 1)
    return enc
  end))
end

local failures = 0
local function check(label, got, want)
  if got ~= want then
    print("FAIL  " .. label .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    failures = failures + 1
  else
    print("ok    " .. label)
  end
end

-- normalize_base (alpaca-proven pattern)
check("doubled /v1 stripped", shared.normalize_base("https://api.pixellab.ai/v1"), "https://api.pixellab.ai")
check("doubled /v2 stripped", shared.normalize_base("https://api.pixellab.ai/v2"), "https://api.pixellab.ai")
check("trailing slash stripped", shared.normalize_base("https://api.pixellab.ai/"), "https://api.pixellab.ai")
check("trailing slash after /v2 stripped", shared.normalize_base("https://api.pixellab.ai/v2/"), "https://api.pixellab.ai")
check("only one version segment stripped", shared.normalize_base("https://api.pixellab.ai/v1/v2"), "https://api.pixellab.ai/v1")
check("clean base untouched", shared.normalize_base("https://api.pixellab.ai"), "https://api.pixellab.ai")
check("custom host untouched", shared.normalize_base("http://localhost:3000"), "http://localhost:3000")

-- base_url defaulting
local pkg_default = { get_state = function(_) return nil end }
check("base_url default", shared.base_url(pkg_default), "https://api.pixellab.ai")
local pkg_override = { get_state = function(k) return k == "base_url" and "https://api.pixellab.ai/v2/" or "tok" end }
check("base_url override + normalize", shared.base_url(pkg_override), "https://api.pixellab.ai")
local pkg_v1 = { get_state = function(k) return k == "base_url" and "https://api.pixellab.ai/v1" or "tok" end }
check("base_url v1 tolerated", shared.base_url(pkg_v1), "https://api.pixellab.ai")

-- require_auth
check("auth missing", shared.require_auth({ get_state = function() return nil end }), false)
check("auth empty", shared.require_auth({ get_state = function() return "" end }), false)
check("auth masked", shared.require_auth({ get_state = function() return "***" end }), false)
check("auth present", shared.require_auth({ get_state = function() return "tok" end }), true)

-- headers
local h = shared.headers({ get_state = function(k) return k == "api_token" and "T0K" or nil end })
check("bearer header", h["Authorization"], "Bearer T0K")
check("content-type", h["Content-Type"], "application/json")

-- enums
check("enum ok", shared.check_enum("side", shared.VIEWS, "view"), nil)
check("enum empty ok", shared.check_enum("", shared.VIEWS, "view"), nil)
check("enum nil ok", shared.check_enum(nil, shared.VIEWS, "view"), nil)
check("enum bad", shared.check_enum("diagonal", shared.VIEWS, "view") ~= nil, true)

-- sizes: pixflux
check("pixflux 64x64 ok", shared.check_size(64, 64, shared.SIZES.pixflux), nil)
check("pixflux 400x400 ok", shared.check_size(400, 400, shared.SIZES.pixflux), nil)
check("pixflux 401 wide", shared.check_size(401, 64, shared.SIZES.pixflux) ~= nil, true)
check("pixflux area too small", shared.check_size(16, 16, shared.SIZES.pixflux) ~= nil, true)
check("pixflux area min 32x32", shared.check_size(32, 32, shared.SIZES.pixflux), nil)
check("pixflux area too large", shared.check_size(400, 401, shared.SIZES.pixflux) ~= nil, true)
-- bitforge / inpaint
check("bitforge 200x200 ok", shared.check_size(200, 200, shared.SIZES.bitforge), nil)
check("bitforge area too large", shared.check_size(200, 201, shared.SIZES.bitforge) ~= nil, true)
check("bitforge wide-thin within area ok", shared.check_size(100, 200, shared.SIZES.bitforge), nil)
-- animate text: only 64
check("animate text 64 ok", shared.check_size(64, 64, shared.SIZES.animate_text), nil)
check("animate text 32 bad", shared.check_size(32, 64, shared.SIZES.animate_text) ~= nil, true)
-- animate skeleton set
check("skeleton 128x64 ok", shared.check_size(128, 64, shared.SIZES.animate_skeleton), nil)
check("skeleton 100 bad", shared.check_size(100, 64, shared.SIZES.animate_skeleton) ~= nil, true)
-- rotate set
check("rotate 128 ok", shared.check_size(128, 128, shared.SIZES.rotate), nil)
check("rotate 256 bad", shared.check_size(256, 128, shared.SIZES.rotate) ~= nil, true)

-- sanitize_filename
check("sanitize keeps clean name", shared.sanitize_filename("hero.png"), "hero.png")
check("sanitize strips dirs", shared.sanitize_filename("../../etc/evil.png"), "evil.png")
check("sanitize windows path", shared.sanitize_filename("C:\\temp\\hero 2.png"), "hero_2.png")
check("sanitize forces png", shared.sanitize_filename("hero"), "hero.png")
check("sanitize empty fallback", shared.sanitize_filename(""), "out.png")
check("sanitize dots only", shared.sanitize_filename(".png"), "out.png")

-- arg coercion
check("int_arg number", shared.int_arg({ width = 64 }, "width"), 64)
check("int_arg string", shared.int_arg({ width = "64" }, "width"), 64)
check("int_arg default", shared.int_arg({}, "width", 300), 300)
check("int_arg float rejected", select(2, shared.int_arg({ width = 4.5 }, "width")) ~= nil, true)
check("int_arg bad string", select(2, shared.int_arg({ width = "big" }, "width")) ~= nil, true)
check("num_arg float ok", shared.num_arg({ g = "1.4" }, "g"), 1.4)
check("bool_arg true", shared.bool_arg({ x = true }, "x"), true)
check("bool_arg string true", shared.bool_arg({ x = "true" }, "x"), true)
check("bool_arg absent", shared.bool_arg({}, "x"), false)
check("bool_arg string false", shared.bool_arg({ x = "false" }, "x"), false)

-- parse_keypoints (with a json stub injected below the dofile? json is a
-- global lookup at call time — inject now)
json = {
  encode = function(t) return "{}" end,
  decode_safe = function(s)
    if s == "BAD{" then return nil, "parse error" end
    local frames = {}
    local i = 0
    for chunk in s:gmatch("[^|]+") do
      i = i + 1
      frames[i] = {}
      local j = 0
      for pt in chunk:gmatch("[;]+") do
        j = j + 1
        frames[i][j] = { x = 1, y = 2, label = "NOSE" }
      end
    end
    return frames
  end
}

local kp3 = "a;b|a;b|a;b"
check("keypoints 3 frames ok", select(1, shared.parse_keypoints(kp3, 3)) ~= nil, true)
check("keypoints wrong count", select(1, shared.parse_keypoints(kp3, 4)) == nil, true)
check("keypoints any count ok", select(1, shared.parse_keypoints(kp3, nil)) ~= nil, true)
check("keypoints bad json", select(1, shared.parse_keypoints("BAD{", 3)) == nil, true)
check("keypoints empty", select(1, shared.parse_keypoints("", 3)) == nil, true)

-- a frame with a bad point (label missing) must fail
json.decode_safe = function(s)
  return { { { x = 1, y = 2, label = "NOSE" } }, { { x = 1, y = 2 } }, { { x = 1, y = 2, label = "NOSE" } } }
end
check("keypoints bad point rejected", select(1, shared.parse_keypoints("x", 3)) == nil, true)

-- z_index rounding (live API quirk, Sept 26: estimate returns fractional, animate demands int)
do
  local real_dec = json.decode_safe
  json.decode_safe = function()
    return { { { x = 0.1, y = 0.2, label = "NOSE", z_index = -3.5 },
               { x = 0.2, y = 0.3, label = "NECK", z_index = 2 } } }
  end
  local kpz = shared.parse_keypoints("ANY")
  json.decode_safe = real_dec
  check("keypoints fractional z_index rounded", kpz ~= nil and kpz[1][1].z_index == -3 and kpz[1][2].z_index == 2, true)
end

-- ---------------------------------------------------------------------------
-- #3 helpers: receipt detection
-- ---------------------------------------------------------------------------

check("receipt 202 is a receipt", shared.receipt_status({ status = 202, json = {} }), true)
check("receipt 200+job_id", shared.receipt_status(
  { status = 200, json = { background_job_id = "A" } }), true)
check("receipt 200+job_ids array", shared.receipt_status(
  { status = 200, json = { background_job_ids = { "A", "B" } } }), true)
check("receipt 200+job_ids object", shared.receipt_status(
  { status = 200, json = { background_job_ids = { south = "A" } } }), true)
check("result 200 no job id -> not receipt", shared.receipt_status(
  { status = 200, json = { image = { base64 = "x" } } }), false)
check("result payload beats job id (image)", shared.receipt_status(
  { status = 200, json = { background_job_id = "A", image = { base64 = "x" } } }), false)
check("result payload beats job id (keypoints)", shared.receipt_status(
  { status = 200, json = { background_job_id = "A", keypoints = {} } }), false)
check("plain 200 without json -> not receipt", shared.receipt_status(
  { status = 200, json = nil }), false)
check("non-200 non-202 -> not receipt", shared.receipt_status(
  { status = 404, json = {} }), false)

-- job_ids
do
  local ids = shared.job_ids({ background_job_id = "A" })
  check("job_ids single", ids ~= nil and #ids.ids == 1 and ids.ids[1] == "A", true)
  check("job_ids single no directions", ids.directions and next(ids.directions) == nil, true)
end
do
  local ids = shared.job_ids({ background_job_ids = { "A", "B" } })
  check("job_ids array collect", ids ~= nil and #ids.ids == 2, true)
end
do
  local ids = shared.job_ids({ background_job_ids = { south = "A", north = "B" } })
  check("job_ids object collect", ids ~= nil and #ids.ids == 2, true)
  check("job_ids object directions kept", ids.directions.south == "A" and ids.directions.north == "B", true)
end
do
  local ids, err = shared.job_ids({ background_job_ids = { 1, 2 } })
  check("job_ids non-string ids unusable", ids == nil and err ~= nil, true)
end
check("job_ids absent -> nil", shared.job_ids({ foo = 1 }), nil)

-- job_id pickup (#11 equipment job routes)
do
  local ids = shared.job_ids({ job_id = "J9" })
  check("job_ids plain job_id", ids ~= nil and #ids.ids == 1 and ids.ids[1] == "J9", true)
  check("receipt plain job_id", shared.receipt_status({ status = 200, json = { job_id = "J9" } }), true)
  check("receipt both ids", shared.receipt_status({ status = 200, json = { job_id = "J9", background_job_id = "A" } }), true)
end

-- receipt() submit result
do
  local r = shared.receipt({ background_job_id = "J1", status = "processing" })
  check("receipt success shape", r.success == true and r.data.status == "submitted", true)
  check("receipt job_id", r.data.job_id == "J1", true)
  check("receipt poll_with", r.data.poll_with == "job get J1", true)
  check("receipt scalar passthrough", r.data["background_job_id"] == nil and r.data.status == "submitted", true)
end
do
  local r = shared.receipt({ background_job_ids = { south = "S", east = "E" } })
  check("receipt multi direction ids", r.data.job_ids ~= nil and #r.data.job_ids == 2, true)
  check("receipt directions map", r.data.directions ~= nil and r.data.directions.south == "S", true)
end
do
  local r = shared.receipt({ background_job_ids = { "A", "B" } })
  check("receipt array passthrough", r.data.job_ids ~= nil and #r.data.job_ids == 2, true)
end
do
  local r = shared.receipt({})
  check("receipt without ids fails", r.success == false, true)
end
do
  local r = shared.receipt({ background_job_id = "J2" }, { usage = { type = "usd", usd = 0.02 } })
  check("receipt meta passthrough", r.meta ~= nil and r.meta.usage ~= nil, true)
end

-- ---------------------------------------------------------------------------
-- #4 helpers: parse_size, check_palette, extended check_size
-- ---------------------------------------------------------------------------

-- check_size extensions
check("pixen 64x64 ok", shared.check_size(64, 64, shared.SIZES.pixen), nil)
check("pixen 768x64 within caps ok", shared.check_size(768, 64, shared.SIZES.pixen), nil)
check("pixen 776x64 over schema max", shared.check_size(776, 64, shared.SIZES.pixen) ~= nil, true)
check("pixen 512x512 area ok", shared.check_size(512, 512, shared.SIZES.pixen), nil)
check("pixen area over 512x512", shared.check_size(512, 516, shared.SIZES.pixen) ~= nil, true)
check("pixen not divisible by 4", shared.check_size(66, 64, shared.SIZES.pixen) ~= nil, true)
check("pixen 16x16 square-below-32 ok", shared.check_size(16, 16, shared.SIZES.pixen), nil)
check("pixen 16x32 non-square below 32", shared.check_size(16, 32, shared.SIZES.pixen) ~= nil, true)
check("pixen 32x48 non-square at 32 ok", shared.check_size(32, 48, shared.SIZES.pixen), nil)
check("gen_pro 792x688 ok", shared.check_size(792, 688, shared.SIZES.gen_pro), nil)
check("gen_pro 793 wide", shared.check_size(793, 100, shared.SIZES.gen_pro) ~= nil, true)
check("gen_pro 689 high", shared.check_size(100, 689, shared.SIZES.gen_pro) ~= nil, true)
check("gen_pro wide-tall mix ok", shared.check_size(792, 16, shared.SIZES.gen_pro), nil)
check("pro_flash 1x1 ok (native upstream)", shared.check_size(1, 1, shared.SIZES.pro_flash), nil)
check("pro_flash 0 rejected", shared.check_size(0, 10, shared.SIZES.pro_flash) ~= nil, true)
check("output_size 512 ok", shared.check_size(512, 512, shared.SIZES.output_size), nil)
check("output_size 513 rejected", shared.check_size(513, 16, shared.SIZES.output_size) ~= nil, true)

-- parse_size
do
  local a = { image_size = "64x64" }
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size string", tostring(w) .. "x" .. tostring(h), "64x64")
end
do
  local a = { image_size = "96X64" }
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size capital X", tostring(w) .. "x" .. tostring(h), "96x64")
end
do
  local a = { image_size = " 64 x 64 " }
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size whitespace tolerated", tostring(w) .. "x" .. tostring(h), "64x64")
end
do
  local a = { image_size = { width = 64, height = 64 } }
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size object form", tostring(w) .. "x" .. tostring(h), "64x64")
end
do
  local a = { image_size = "66x64" }
  local w, err = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size invalid rejected", w == nil and err ~= nil and err:find("divisible") ~= nil, true)
end
do
  local a = { image_size = "64" }
  local w, err = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size missing x rejected", w == nil and err ~= nil, true)
end
do
  local a = {}
  local w, err = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  check("parse_size absent nil", w == nil and err == nil, true)
end

-- check_palette
do
  local p, err = shared.check_palette({ colors = { "#081820", "#346856", "#88c070", "#e0f8d0" }, name = "Game Boy" })
  check("palette gb ok", p ~= nil and #p.colors == 4 and p.name == "Game Boy", true)
end
do
  local p, err = shared.check_palette({ max_colors = 8 })
  check("palette max_colors only ok", p ~= nil and p.max_colors == 8, true)
end
do
  local _, err = shared.check_palette({ colors = { "#081820" } })
  check("palette single color rejected", err ~= nil and err:find("2-256", 1, true) ~= nil, true)
end
do
  local _, err = shared.check_palette({ colors = { "081820", "#346856" } })
  check("palette missing hash rejected", err ~= nil and err:find("hex") ~= nil, true)
end
do
  local _, err = shared.check_palette({ colors = { "#081820", "#346856" }, max_colors = 100 })
  check("palette max_colors 100 rejected", err ~= nil and err:find("2-64", 1, true) ~= nil, true)
end
do
  local _, err = shared.check_palette({ colors = { "#081820", "#346856" }, name = string.rep("x", 101) })
  check("palette name too long rejected", err ~= nil and err:find("100") ~= nil, true)
end
do
  local _, err = shared.check_palette({ colors = { "#081820", "#346856" }, smart = "yes" })
  check("palette smart non-bool rejected", err ~= nil and err:find("boolean") ~= nil, true)
end
do
  local _, err = shared.check_palette({ name = "empty" })
  check("palette needs colors or cap", err ~= nil and err:find("colors") ~= nil, true)
end
do
  local _, err = shared.check_palette("64x64")
  check("palette non-table rejected", err ~= nil, true)
end

-- read_frames (2-16 FrameImage array, one size for all)
do
  b64 = { encode = function(s) return "B64" .. s end, decode = function(s) return s end }
  local TMPF = "/tmp/pixellab-shared-test-frames"
  os.execute("rm -rf " .. TMPF .. " && mkdir -p " .. TMPF)
  for i = 1, 3 do
    local f = io.open(TMPF .. "/f" .. i .. ".png", "wb")
    f:write("FRAME" .. i) f:close()
  end
  local ctxT = { fs = { read = function(p)
    local f = io.open(TMPF .. "/" .. p, "rb")
    if not f then return nil, "not found" end
    return f:read("*a")
  end } }
  local frames, err = shared.read_frames(ctxT, "f1.png,f2.png,f3.png", "frames", 64, 64, 2, 16)
  check("read_frames count", frames ~= nil and #frames == 3, true)
  check("read_frames shape", frames[1].image ~= nil and frames[1].image.base64 ~= nil
    and frames[1].size.width == 64 and frames[3].size.height == 64, true)
  frames, err = shared.read_frames(ctxT, "f1.png", "frames", 64, 64, 2, 16)
  check("read_frames min 2", frames == nil and err ~= nil and err:find("2-16", 1, true) ~= nil, true)
  local many = {}
  for i = 1, 17 do many[#many + 1] = "f1.png" end
  frames, err = shared.read_frames(ctxT, table.concat(many, ","), "frames", 64, 64, 2, 16)
  check("read_frames max 16", frames == nil and err ~= nil and err:find("got 17") ~= nil, true)
  frames, err = shared.read_frames(ctxT, "", "frames", 64, 64, 2, 16)
  check("read_frames empty required-msg", frames == nil and err ~= nil and err:find("required") ~= nil, true)
  os.execute("rm -rf " .. TMPF)
end

-- #5 size tables
check("anim_pro 256 ok", shared.check_size(256, 256, shared.SIZES.anim_pro), nil)
check("anim_pro 32 min ok", shared.check_size(32, 32, shared.SIZES.anim_pro), nil)
check("anim_pro 31 rejected", shared.check_size(31, 64, shared.SIZES.anim_pro) ~= nil, true)
check("anim_edit 16 ok", shared.check_size(16, 16, shared.SIZES.anim_edit), nil)
check("anim_edit 257 rejected", shared.check_size(257, 16, shared.SIZES.anim_edit) ~= nil, true)
check("anim_interp 128 ok", shared.check_size(128, 128, shared.SIZES.anim_interp), nil)
check("anim_interp 129 rejected", shared.check_size(129, 16, shared.SIZES.anim_interp) ~= nil, true)
check("anim_keyframe_src unbounded", shared.check_size(1024, 1024, shared.SIZES.anim_keyframe_src), nil)
check("anim_keyframe_src 0 rejected", shared.check_size(0, 64, shared.SIZES.anim_keyframe_src) ~= nil, true)

-- timeout plumbing (0.1.4): slow_timeout_s resolution + opts passthrough
-- timeout plumbing (0.1.4): slow_timeout_s resolution + opts passthrough
local saved_state = _G.pkg_state or {}
do
  local st = { api_token = "tok", base_url = "" }
  _G.pkg_state = st
  local pkgT = {
    get_state = function(_, k) return st[k] end,
  }
  pkgT.get_state = function(k) return st[k] end
  check("timeout default 240", shared.slow_timeout_s(pkgT) == 240, true)
  st.timeout_s = "120"
  check("timeout state override 120", shared.slow_timeout_s(pkgT) == 120, true)
  st.timeout_s = "999"
  check("timeout clamped 300", shared.slow_timeout_s(pkgT) == 300, true)
  st.timeout_s = "0"
  check("timeout garbage->default", shared.slow_timeout_s(pkgT) == 240, true)
  -- opts passthrough: stub ctx.http.post captures opts
  local captured
  local ctxT = { http = { post = function(_, url, opts)
      captured = { url = url, opts = opts }
      return { status = 200, json = {} }
    end } }
  ctxT.http.post = function(url, opts)
    captured = { url = url, opts = opts }
    return { status = 200, json = {} }
  end
  local jsonEnc = json.encode
  json.encode = function(x) return "{}" end
  shared.post(ctxT, pkgT, "/generate-image-pixflux", {}, 240)
  json.encode = jsonEnc
  check("post passes timeout_s", captured ~= nil and captured.opts.timeout_s == 240, true)
  shared.post(ctxT, pkgT, "/status", {})
  check("post without timeout omits field", captured.opts.timeout_s == nil, true)
end
_G.pkg_state = saved_state

-- ---------------------------------------------------------------------------
-- check_keypoint / parse_keypoints_one / parse_rig / parse_direction_images (#6)
-- ---------------------------------------------------------------------------
do
  -- Real minimal JSON decoder for this block (the #6 parsers decode real JSON
  -- needles; the legacy pipe-format stub above cannot). Restore after — a
  -- stub left behind poisons every downstream section (the #4 lesson).
  local saved_ds = json.decode_safe
  json.decode_safe = function(s)
    if type(s) ~= "string" or s == "" then return nil end
    local ok, val = pcall(function()
      local pos = 1
      local function skip() pos = s:match("^%s*()", pos) end
      local parse_val
      local function parse_string()
        pos = pos + 1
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
            pos = pos + 1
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
      return parse_val()
    end)
    if ok then return val end
    return nil
  end

  check("check_keypoint ok", shared.check_keypoint({x = 1, y = 2, label = "NOSE"}, "kp") == true, true)
  check("check_keypoint missing label", shared.check_keypoint({x = 1, y = 2}, "kp") == nil, true)
  check("check_keypoint z_index rounded", (function()
    local pt = { x = 1, y = 2, label = "NOSE", z_index = -3.5 }
    shared.check_keypoint(pt, "kp")
    return pt.z_index == -3  -- floor(-3.5 + 0.5) = floor(-3.0)
  end)(), true)

  check("kp_one ok", select(1, shared.parse_keypoints_one('[{"x":1,"y":2,"label":"NOSE"}]', "ffk")) ~= nil, true)
  check("kp_one required", select(1, shared.parse_keypoints_one(nil, "ffk")) == nil, true)
  check("kp_one bad json", select(1, shared.parse_keypoints_one("BAD{", "ffk")) == nil, true)
  check("kp_one object rejected", select(1, shared.parse_keypoints_one('{"x":1}', "ffk")) == nil, true)
  check("kp_one empty rejected", select(1, shared.parse_keypoints_one('[{}]', "ffk")) == nil, true)
  check("kp_one bad point", select(1, shared.parse_keypoints_one('[{"x":1,"y":2}]', "ffk")) == nil, true)
  check("kp_one custom labels pass", select(1, shared.parse_keypoints_one('[{"x":0.1,"y":0.2,"label":"left wing tip"}]', "ffk")) ~= nil, true)

  local rig_ok = shared.parse_rig(
    '[{"name":"root","parent":null,"side":"mid"},' ..
    '{"name":"left wing tip","parent":"root","side":"far","estimate":"LEFT ARM"}]', "rig")
  check("rig ok", rig_ok ~= nil, true)
  check("rig required", select(1, shared.parse_rig(nil, "rig")) == nil, true)
  check("rig bad json", select(1, shared.parse_rig("BAD{", "rig")) == nil, true)
  check("rig single joint rejected", select(1, shared.parse_rig('[{"name":"root","parent":null,"side":"mid"}]', "rig")) == nil, true)
  local joints65 = {}
  for i = 1, 65 do
    joints65[i] = string.format('{"name":"j%d","parent":%s,"side":"mid"}', i,
      i == 1 and "null" or '"j' .. (i - 1) .. '"')
  end
  check("rig 65 joints rejected", select(1, shared.parse_rig("[" .. table.concat(joints65, ",") .. "]", "rig")) == nil, true)
  local joints64 = {}
  for i = 1, 64 do
    joints64[i] = string.format('{"name":"j%d","parent":%s,"side":"mid"}', i,
      i == 1 and "null" or '"j' .. (i - 1) .. '"')
  end
  check("rig 64 joints ok", select(1, shared.parse_rig("[" .. table.concat(joints64, ",") .. "]", "rig")) ~= nil, true)
  check("rig one root only", select(1, shared.parse_rig(
    '[{"name":"a","parent":null,"side":"mid"},{"name":"b","parent":null,"side":"near"}]', "rig")) == nil, true)
  check("rig parent-before-child", select(1, shared.parse_rig(
    '[{"name":"a","parent":"b","side":"mid"},{"name":"b","parent":null,"side":"mid"}]', "rig")) == nil, true)
  check("rig bad side", select(1, shared.parse_rig(
    '[{"name":"a","parent":null,"side":"top"},{"name":"b","parent":"a","side":"mid"}]', "rig")) == nil, true)
  check("rig dup name", select(1, shared.parse_rig(
    '[{"name":"a","parent":null,"side":"mid"},{"name":"a","parent":"a","side":"mid"}]', "rig")) == nil, true)
  check("rig missing name", select(1, shared.parse_rig(
    '[{"name":"a","parent":null,"side":"mid"},{"parent":"a","side":"mid"}]', "rig")) == nil, true)
  -- Non-string parent/estimate normalization: only reachable with a host json
  -- module that decodes null to a sentinel value. Stub the decoder to return
  -- such a table and confirm both fields normalize to nil (parent = root).
  local saved_ds2 = json.decode_safe
  json.decode_safe = function()
    local null_sentinel = {}  -- e.g. dkjson's json.null: a table, not a string
    return {
      { name = "root", parent = null_sentinel, side = "mid" },
      { name = "j", parent = "root", side = "far", estimate = null_sentinel }
    }
  end
  local rig3 = shared.parse_rig("whatever", "rig")
  json.decode_safe = saved_ds2
  check("rig non-string parent treated as root", rig3 ~= nil and rig3[1].parent == nil and rig3[2].estimate == nil, true)

  local ctxT = { fs = { read = function(p)
    if p == "s1.png" then return "PNGDATA" end
    return nil, "not found"
  end } }
  local di, die = shared.parse_direction_images(ctxT,
    '{"south-east": "s1.png", "north": {"base64": "X"}}', "direction_images")
  check("direction_images ok", di ~= nil and di["south-east"] ~= nil and di["north"] ~= nil, true)
  check("direction_images path read", di ~= nil and di["south-east"].base64 == "B64PNGDATA", true)
  check("direction_images empty", select(1, shared.parse_direction_images(ctxT, "{}", "direction_images")) == nil, true)
  check("direction_images bad json", select(1, shared.parse_direction_images(ctxT, "BAD{", "direction_images")) == nil, true)
  check("direction_images non-direction", select(1, shared.parse_direction_images(ctxT, '{"up": "s1.png"}', "direction_images")) == nil, true)
  check("direction_images missing file", select(1, shared.parse_direction_images(ctxT, '{"east": "nope.png"}', "direction_images")) == nil, true)
  check("direction_images bad value", select(1, shared.parse_direction_images(ctxT, '{"east": 5}', "direction_images")) == nil, true)

  -- #7 helpers: parse_direction_map / parse_direction_list /
  -- parse_direction_prompts / build_animate_body / apply_pro_flash_style /
  -- parse_proportions
  local ctx7 = { fs = { read = function(p)
    if p == "d.png" then return "DD" end
    return nil, "not found"
  end } }
  local dm, dmerr = shared.parse_direction_map(ctx7,
    '{"north": "d.png"}', "direction_images", { north = true, west = true })
  check("direction_map ok", dm ~= nil and dm.north ~= nil, true)
  check("direction_map path read", dm ~= nil and dm.north.base64 == "B64DD", true)
  check("direction_map allowed-gate", select(1, shared.parse_direction_map(ctx7, '{"south": "d.png"}', "direction_images", { north = true })) == nil, true)
  check("direction_map nil-allowed = any direction", select(1, shared.parse_direction_map(ctx7, '{"south-west": "d.png"}', "direction_images", nil)) ~= nil, true)
  check("direction_map bad dir key", select(1, shared.parse_direction_map(ctx7, '{"nort": "d.png"}', "direction_images", nil)) == nil, true)
  check("direction_map empty", select(1, shared.parse_direction_map(ctx7, "{}", "direction_images", nil)) == nil, true)

  check("direction_list ok", (function()
    local d, e = shared.parse_direction_list("south, north-east ,west", "directions")
    return d ~= nil and #d == 3 and d[2] == "north-east"
  end)(), true)
  check("direction_list bad member", select(1, shared.parse_direction_list("south,up", "directions")) == nil, true)
  check("direction_list required", select(1, shared.parse_direction_list(nil, "directions")) == nil, true)

  local dp = shared.parse_direction_prompts('{"south": "walk", "north": "run"}', "direction_prompts")
  check("direction_prompts ok", dp ~= nil and dp.south == "walk" and dp.north == "run", true)
  check("direction_prompts bad dir", select(1, shared.parse_direction_prompts('{"down": "x"}', "d")) == nil, true)
  check("direction_prompts empty value", select(1, shared.parse_direction_prompts('{"south": ""}', "d")) == nil, true)

  -- build_animate_body: full pass-through (run inside the real-decoder
  -- stub; the legacy pipe stub cannot decode the JSON needles)
  json.decode_safe = function(s)
    if type(s) ~= "string" or s == "" then return nil end
    local ok, val = pcall(function()
      local pos = 1
      local function skip() pos = s:match("^%s*()", pos) end
      local parse_val
      local function parse_string()
        pos = pos + 1
        local out = {}
        while true do
          local c = s:sub(pos, pos)
          if c == '"' then pos = pos + 1 break end
          if c == "\\" then
            local n = s:sub(pos + 1, pos + 1)
            local map = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
            out[#out + 1] = map[n] or n
            pos = pos + 2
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
            pos = pos + 1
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
      return parse_val()
    end)
    if ok then return val end
    return nil
  end
  local ab, aberr = shared.build_animate_body(ctx7, {
    mode = "skeleton-v3", template_action = "walking",
    motion_adjustments = '{"arm_swing": 0.5, "stride": -1}',
    direction_prompts = '{"south": "walk south"}',
    frame_count = 8, directions = "south,north", seed = 3,
    target_palette = '{"max_colors": 16}',
    text_guidance_scale = "12.5", enhance_prompt = true,
    subject_description = "a knight", initial_pose = "standing"
  })
  check("animate_body ok", ab ~= nil, true)
  check("animate_body mode", ab ~= nil and ab.mode == "skeleton-v3", true)
  check("animate_body motion", ab ~= nil and ab.motion_adjustments.arm_swing == 0.5 and ab.motion_adjustments.stride == -1, true)
  check("animate_body prompts", ab ~= nil and ab.direction_prompts.south == "walk south", true)
  check("animate_body frames", ab ~= nil and ab.frame_count == 8, true)
  check("animate_body dirs", ab ~= nil and ab.directions[1] == "south" and ab.directions[2] == "north", true)
  check("animate_body palette", ab ~= nil and ab.target_palette.max_colors == 16, true)
  check("animate_body tgs", ab ~= nil and ab.text_guidance_scale == 12.5, true)
  check("animate_body flags", ab ~= nil and ab.enhance_prompt == true, true)
  local ab2 = shared.build_animate_body(ctx7, { mode = "bogus", frame_count = 5 })
  check("animate_body mode guard", ab2 == nil, true)
  local ab3 = shared.build_animate_body(ctx7, { frame_count = 2 })
  check("animate_body frame min", ab3 == nil, true)
  local ab4 = shared.build_animate_body(ctx7, { frame_count = 41 })
  check("animate_body frame max", ab4 == nil, true)
  local ab5 = shared.build_animate_body(ctx7, { text_guidance_scale = "21" })
  check("animate_body tgs guard", ab5 == nil, true)
  local ab6 = shared.build_animate_body(ctx7, { directions = "south,diag" })
  check("animate_body dir guard", ab6 == nil, true)
  local ab7 = shared.build_animate_body(ctx7, { template_action = "moonwalk" })
  check("animate_body template_action guard", ab7 == nil, true)

  -- apply_pro_flash_style (shared by both pro-flash commands; #4 shape)
  local fb = {}
  local fs_ok, fs_err = shared.apply_pro_flash_style(ctx7,
    { style_image = "d.png", style_image_size = "64x64", style_options = '{"outline": true}' }, fb)
  check("proflash style ok", fs_ok == true and fb.style_image ~= nil and fb.style_image.size.width == 64, true)
  check("proflash style options", fb.style_options ~= nil and fb.style_options.outline == true and fb.style_options.color_palette == false, true)
  local fb2 = {}
  check("proflash style size required", select(1, shared.apply_pro_flash_style(ctx7, { style_image = "d.png" }, fb2)) == nil, true)
  check("proflash style missing file", select(1, shared.apply_pro_flash_style(ctx7, { style_image = "no.png", style_image_size = "64x64" }, fb2)) == nil, true)

  -- parse_proportions (preset / custom / guards)
  local pp = shared.parse_proportions('{"name": "chibi"}', "proportions")
  check("proportions preset", pp ~= nil and pp.type == "preset" and pp.name == "chibi", true)
  local pc = shared.parse_proportions('{"head_size": 0.25, "legs_length": 0.75}', "proportions")
  check("proportions custom", pc ~= nil and pc.type == "custom" and pc.head_size == 0.25, true)
  check("proportions bad preset", select(1, shared.parse_proportions('{"name": "giant"}', "p")) == nil, true)
  check("proportions empty", select(1, shared.parse_proportions('{"foo": 1}', "p")) == nil, true)
  check("proportions bad json", select(1, shared.parse_proportions("BAD{", "p")) == nil, true)

  json.decode_safe = saved_ds
end

-- ==== #8: editing helpers ====================================================
do
  local saved_ds = json.decode_safe
  json.decode_safe = function(s)
    -- minimal JSON decode for the test: numbers, strings, arrays, objects
    local pos = 1
    local function skip_ws()
      pos = s:find('[^%s]', pos) or #s + 1
    end
    local function val()
      skip_ws()
      local c = s:sub(pos, pos)
      if c == '"' then
        pos = pos + 1
        local e = s:find('"', pos, true)
        local v = s:sub(pos, e - 1)
        pos = e + 1
        return v
      elseif c == '[' then
        pos = pos + 1
        local t = {}
        while true do
          skip_ws()
          if s:sub(pos, pos) == ']' then pos = pos + 1 break end
          t[#t + 1] = val()
          skip_ws()
          if s:sub(pos, pos) == ',' then pos = pos + 1 end
        end
        return t
      elseif c == '{' then
        pos = pos + 1
        local t = {}
        while true do
          skip_ws()
          if s:sub(pos, pos) == '}' then pos = pos + 1 break end
          local k = val()
          skip_ws()
          pos = pos + 1 -- colon
          t[k] = val()
          skip_ws()
          if s:sub(pos, pos) == ',' then pos = pos + 1 end
        end
        return t
      else
        local n = tonumber(s:match('^%-?%d+%.?%d*', pos))
        local tok = s:match('^%-?[%d%.]+', pos)
        pos = pos + #tok
        return tonumber(tok)
      end
    end
    local ok, v = pcall(val)
    if ok then return v end
    return nil
  end

  -- parse_edit_images needs ctx.fs.read + shared.read_image; build a tiny ctx
  local ctx = { fs = { read = function(p)
    if p == "missing.png" then return nil end
    return "IMAGEDATA"
  end } }

  local imgs, err = shared.parse_edit_images(ctx,
    '[{"path":"a.png","width":64,"height":64},{"path":"b.png","width":32,"height":32}]',
    "ei", 16)
  check("pei two members", imgs ~= nil and #imgs == 2, true)
  check("pei member shape", imgs[1].width == 64 and imgs[1].height == 64
    and imgs[1].image.type == "base64" and #imgs[1].image.base64 > 0, true)

  imgs, err = shared.parse_edit_images(ctx, nil, "ei", 16)
  check("pei nil rejected", imgs == nil and err:find("required", 1, true) ~= nil, true)

  imgs, err = shared.parse_edit_images(ctx, '[{"path":"a.png","width":64,"height":64},{"path":"b.png","width":32,"height":32}]', "ei", 1)
  check("pei max_n enforced", imgs == nil and err:find("at most 1", 1, true) ~= nil, true)

  imgs, err = shared.parse_edit_images(ctx, '[{"path":"a.png","width":64}]', "ei", 16)
  check("pei missing height", imgs == nil, true)

  imgs, err = shared.parse_edit_images(ctx, '[{"path":"missing.png","width":64,"height":64}]', "ei", 16)
  check("pei bad path", imgs == nil and err:find("could not be read", 1, true) ~= nil, true)

  imgs, err = shared.parse_edit_images(ctx, '[{"path":"a.png","width":600,"height":64}]', "ei", 16)
  check("pei w>512 rejected", imgs == nil, true)

  local b = shared.parse_bounding_box('{"x":10,"y":20,"width":32,"height":32}', "bb")
  check("pbb ok", b ~= nil and b.x == 10 and b.width == 32, true)

  b = shared.parse_bounding_box('{"x":-1,"y":0,"width":32,"height":32}', "bb")
  check("pbb negative x", b == nil, true)

  b = shared.parse_bounding_box('{"x":1,"y":2,"width":0,"height":4}', "bb")
  check("pbb zero width", b == nil, true)

  b = shared.parse_bounding_box('{"x":1,"y":2,"width":4}', "bb")
  check("pbb missing key", b == nil, true)

  b = shared.parse_bounding_box(nil, "bb")
  check("pbb nil absent ok", b == nil, true)

  json.decode_safe = saved_ds
end

print("")
if failures == 0 then
  print("test_shared: ALL OK")
else
  print("test_shared: " .. failures .. " FAILURES")
  os.exit(1)
end

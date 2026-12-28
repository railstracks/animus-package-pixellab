# Upstream stock-take — PixelLab v2 against `animus-package-pixellab` 0.1.4

*2026-12-28, Kestrel. Read-only: nothing in the package was changed, no
generation was run. Evidence and method are in §11.*

## 0. In one screen

- The package wraps **8 endpoints of PixelLab's v1 API**, all built on
  2026-09-26. **v1 is frozen** (spec byte-size unchanged since the Dec 17
  read) **but still served** — the package works today.
- PixelLab's live API is **v2: 155 paths, 181 operations**, `info.version:
  "dev"`, regenerated on every deploy. Since my Dec 17 snapshot it gained
  **5 paths / 6 operations** and **43 existing operation definitions were
  edited** — in eleven days.
- All 8 of our endpoints exist on v2. The port is small: **2 paths renamed,
  the balance response changed shape, 1 new optional param** (§4). But by
  v2's own section text, **6 of the 8 are not what the docs point a new
  integration at** (§4, last column).
- **57 of the 181 operations are submit-and-poll** (40 answer `202` with a
  job id; **17 answer `200` with a job id** — a 200 is not a result).
  Generation results land in `last_response` of `GET /background-jobs/{id}`
  (§2, §8).
- The Discord announcements map cleanly to REST, except **Game Builder,
  Maps (incl. the Godot/Unity export) and the `*_workbench` tools, which
  are MCP-only** (§5).
- Account (read-only GET today): **Tier 1 "Pixel Apprentice", 2,458.6 of
  2,488.6 generations left, USD 0** — every Tier 1+ lane is reachable;
  music creation (Tier 2) is not (§7).
- No house-rule debt on spending. The **2026-12-21 owner ruling for metered
  third-party accounts** (holder-only wording, reserve before the wire,
  daily cap, ledger) was for **NovelAI only** — owner, 2026-12-28, on
  reading the first version of this stock-take. Nothing of it is owed
  here (§9).
- Proposed cut: **0.2.0 = v2 port**, **0.3.0 = job plumbing + the
  image/animation defaults**, **0.4.0 = the character/object library,
  read side first**; world/audio/UI by project need (§10).

## 1. Baseline — what the package is

`railstracks/animus-package-pixellab`, v0.1.4, 5 commits all dated
2026-09-26 (04:28 → 23:54), registry listing 0.1.4.

| command | method + path (v1) | mode |
|---|---|---|
| `generate pixflux` | POST `/v1/generate-image-pixflux` | sync |
| `generate bitforge` | POST `/v1/generate-image-bitforge` | sync |
| `animate skeleton` | POST `/v1/animate-with-skeleton` | sync |
| `animate text` | POST `/v1/animate-with-text` | sync |
| `rotate` | POST `/v1/rotate` | sync |
| `inpaint` | POST `/v1/inpaint` | sync |
| `skeleton estimate` | POST `/v1/estimate-skeleton` | sync |
| `balance get` | GET `/v1/balance` | sync |

Shape: every command is a **script** (`script_file`, inlined by `build.py`
into `built/manifest.json`); no declared templates, no hooks, no
`files_from`, no `writes_gated` (so no approval gate applies). Egress:
`api.pixellab.ai` only. State: `api_token` (secret), `base_url`,
`timeout_s` (default 240 s; kernel clamp 1–300).

Conventions the scripts rely on (`scripts/_shared.lua`):

- inputs are filespace paths, read and sent as `{type="base64", base64=…}`
  (PixelLab's `Base64Image`);
- outputs are decoded from `image` (single) or `images[]` (frames) and
  written as flat PNG names; results carry `files[]` + `meta.usage`;
- `shared.post` prefixes **`/v1`** and treats **HTTP 200 as the only
  success**; `balance get` reads **`json.usd`**;
- `os` in the api sandbox is `time`/`date` only (no sleep).

Tests: `tests/test_shared.lua`, `tests/test_commands.lua` (stubbed http/fs),
`tests/test_manifest.py` (lint mirror), `tests/live_smoke.lua` + `tests/live/`.

## 2. Upstream today — v2 at 2026-12-28

Source: `https://api.pixellab.ai/v2/openapi.json` (699,025 B), llms.txt at
`https://www.pixellab.ai/llms.txt` (identical to `api.pixellab.ai/v2/llms.txt`),
`https://api.pixellab.ai/mcp/docs`.

| | Dec 17 snapshot | Dec 28 | delta |
|---|---|---|---|
| paths | 150 | 155 | +5 |
| operations | 175 | 181 | +6 |
| component schemas | 355 | 366 | +11 |
| operation definitions edited | — | — | 43 |

Added since Dec 17: parallax backgrounds (`POST /create-parallax-background`,
`GET /parallax-backgrounds`, `GET`+`DELETE /parallax-backgrounds/{id}`),
`POST /create-texture`, `PATCH /tilesets/{tileset_id}/shape`. Nothing removed.

**Modes** (181 operations):

- **118 sync** — the response is the result.
- **40 async, `202`** — body `{background_job_id, status, usage}`.
- **17 async, `200` + job id** — the response is a *receipt*: usually
  `background_job_id` + a resource id (`character_id`, `object_id`,
  `animation_group_id`); `POST /characters/animations` and
  `POST /animate-character` return **`background_job_ids[]`, one per
  direction**. This list: `create-character-v3/-pro/-state/-with-4-directions`,
  `characters/animations`, `animate-character`, `create-1/8-direction-object`,
  `objects/{id}/animations|states|expand-rotations`, `animate-with-text-v3`,
  `animate-pixminimax`, `estimate-custom-skeleton`,
  `animate-with-skeleton-v3`, `generate-8-rotations-v3`, `map-objects`.

**Polling.** `GET /background-jobs/{job_id}` → `{id, status
(processing|completed|failed), last_response, usage, created_at}`;
`DELETE` cancels. Frames come back at `last_response.images` (Pro Flash:
`images`, `image_url`, `source_image_id`, billing `usage`; fonts:
`images[0]` + `ttf_base64`). Some resources poll their own `GET`
(`objects/{id}`, `rooms/{id}`, `parallax-backgrounds/{id}`,
`ui-assets/{id}`, `music/{id}`, `vocal-animation/{id}`,
`tiles-pro/{id}`, `tilesets/{id}`). Documented cadence 2–10 s; typical
durations 15 s – 2 min, with outliers (`rooms/{id}/cut-out-furniture`
5–8 min). `429` on the submit is "Too many concurrent jobs".

**Transports.** 107 JSON request bodies; **2 multipart** (`POST /uploads`,
`POST /uploads/{ticket}` — "park an image here and pass `upload:<id>`
wherever a tool takes an image URL"; deleted after 3 days). **12 binary
downloads** from `api.pixellab.ai`: 8 `application/zip` (character zip,
character spritesheet, object spritesheet, object zip, room `pack.zip` and
`kit.zip`, equipment export, UI asset zip), 2 `application/octet-stream`
(Aseprite, character + object), 2 `image/gif`.

**Hosts.** Everything we would wrap lives on `api.pixellab.ai`. Library
reads hand out image URLs on **other hosts**: `supabase.pixellab.ai`
(characters: `rotation_urls`, `preview_url`) and `cdn.pixellab.ai`
(objects, per the spec example); one example names a `*.supabase.co`
project host. Fetching those pixels would widen `egress_hosts` — the
export endpoints (zip / spritesheet / gif) are the way to get the same
bytes without that.

**Cost language.** 37 operations state a cost in their text, in
generations on a subscription or in USD credits (e.g. `estimate-skeleton`
1 generation; `animate-with-skeleton-v3` 2 / 3 / 4 generations for 3 / 8 /
15 frames; `image-to-pixelart-pro-flash` 6 per image; `animate-pixminimax`
1–6 by frames; `create-parallax-background` 75–90). `GET /pro-flash/cost`
(`operation`, `width`, `height` → 422 without them) and
`GET /pro-flash/capabilities` are free pre-flights.

**Guidance for new integrations** (v2's own words): start with
`create-image-pixen` (or `generate-image-v2` for quality),
`create-character-v3` ("most-used endpoint"), `animate-with-text-v3`
("recommended default"), `create-tileset`; "most endpoints return a job ID
immediately"; "anything below a **LEGACY** rule has been replaced … a new
integration should not start there"; run `unzoom` on upscaled reference
art; "Generations spend the account's generations or credits. Ask the user
before running a large batch."

## 3. v1 status

`GET /v1/openapi.json`: 8 paths, 8 operations, 38,545 B — the same size as
on Dec 17, so nothing has been added to v1 since at least then. Routes are
alive: unauthenticated `GET /v1/balance` → 401, `GET
/v1/generate-image-pixflux` → 405 (a missing route would 404). Nothing in
either spec or in llms.txt says v1 is scheduled for removal; llms.txt
names only `https://api.pixellab.ai/v2` as the base. The README's "source
of truth" link points at v1 and must move.

## 4. Our 8 commands on v2

Param-level diff of the v1 request schemas against the v2 ones (`$ref`
resolved):

| command | v2 path | mode | request delta | what v2's section text points at instead |
|---|---|---|---|---|
| `generate pixflux` | POST `/v2/create-image-pixflux` | sync | **renamed**; + `background_removal_task` (`remove_simple_background` default \| `remove_complex_background`); `negative_description` marked "(Deprecated)" | "Start with `generate-image-v2` (Pro) … or `create-image-pixen`" — pixflux sits in the legacy block of the docs ordering |
| `generate bitforge` | POST `/v2/create-image-bitforge` | sync | **renamed** only | same |
| `animate skeleton` | POST `/v2/animate-with-skeleton` | sync | image inputs gain optional `format` | "`animate-with-skeleton` is the older three-frame engine" → `animate-with-skeleton-v3` (3–15 frames, up to 256×256) |
| `animate text` | POST `/v2/animate-with-text` | sync | image inputs gain optional `format` | "`animate-with-text-v3` is the recommended default" (up to 256 px) |
| `rotate` | POST `/v2/rotate` | sync | `from_image` gains optional `format` | "`generate-8-rotations-v3` is the recommended default" |
| `inpaint` | POST `/v2/inpaint` | sync | image inputs gain optional `format` | "Reach for Edit instead unless you specifically need to control the region yourself" → `edit-images-v2` (Pro) / `edit-image-pixen` |
| `skeleton estimate` | POST `/v2/estimate-skeleton` | sync | `image` gains optional `format` | still current: "Call `estimate-skeleton` first" |
| `balance get` | GET `/v2/balance` | sync | **response changed**: `{credits:{type,usd}, subscription:{type,plan,status,generations,total}}` (v1: `{type,usd,subscription}`) | still current |

What breaks if the base path is simply switched to v2: the two renamed
paths 404, and `balance get` returns `balance_usd = nil` (it reads
`json.usd`). The six generation commands' request bodies are valid on v2
unchanged (the package already sends `image_size = {width, height}` and
`Base64Image` tables), and their response shapes are the same.

On "legacy": the spec carries **no flag** for it — the LEGACY rule is
rendered by the docs UI from section ordering. The "instead" column cites
the section blurbs and operation texts in the spec itself, which are
explicit for five of the six; for pixflux and bitforge the evidence is the
ordering in llms.txt (both listed last in *Create Image*) plus the blurb
naming other defaults.

Small doc deltas in `docs/ENDPOINTS.md` already visible in the v1 spec
(found Dec 17, still true in v2): `coverage_percentage` minimum is 0 (doc
says 1–100); `rotate`'s `image_size` schema allows up to 200 (doc lists
16/32/64/128); `extra_guidance_scale` (deprecated) exists on bitforge and
inpaint and is not mentioned.

## 5. The announcements, mapped to REST

Dating: the spec has no dates. What is dated is (a) the three Discord posts,
(b) the Pro Flash capabilities payload — revision
`pro-flash-presets-48-128-2026-09-29`, (c) my two snapshots. Our build date
is 2026-09-26, so the Sep 13 items **already existed when we built** — on a
surface (v1) that never received them.

**Sep 13 — v0.4.123**

| announced | REST (v2) | mode |
|---|---|---|
| Pro Flash (4–6 generations, ≤256×256) | `POST /create-image-pro-flash` (+ `create-character-pro-flash`, `create-object-pro-flash`, `edit-image-pro-flash`, `inpaint-image-pro-flash`, `image-to-pixelart-pro-flash`), `GET /pro-flash/capabilities`, `GET /pro-flash/cost` | async (202) |
| PixMiniMax (tier 1+) | `POST /animate-pixminimax` — up to 40 frames, 1–6 generations | async (**200** + job) |
| Skeleton v3 | `POST /animate-with-skeleton-v3` (beta), `POST /estimate-custom-skeleton` (custom rigs) | async (**200** + job) |
| Game Builder | — MCP tool `create_game` only | — |
| MCP for maps; map export Godot/Unity | — MCP tools `create_map`, `edit_map`, `edit_map_areas`, `place_map_tiles`, `place_map_object`, `export` (`godot` \| `unity` \| `pixellab`); **the REST spec has no Maps section** (tilesets, tiles, map objects, rooms, parallax only) | — |
| `pixelart_workbench` MCP tool | — MCP only | — |
| queue system in the creator | web app | — |

**Oct 9 — v0.4.128**

| announced | REST (v2) | mode |
|---|---|---|
| Pro tools cheaper (10 / 15 / 25 generations by size) | reflected in operation cost text (e.g. 1-/8-direction objects "10–25 generations") | — |
| Pro Flash for image-to-pixel-art | `POST /image-to-pixelart-pro-flash` — "Costs 6 generations per image" | async (202) |
| Create VFX (experimental) | `POST /vfx`, `GET /vfx/effects`, `DELETE /vfx/effects/{effect_id}` — 30–90 s | async (202) |

**Oct 14 — v0.4.130**

| announced | REST (v2) | mode |
|---|---|---|
| Tileset Pro (top-down + sidescroller, connecting sets) | `POST /create-tiles-pro`, `GET`/`DELETE /tiles-pro/{tile_id}` ("Reading is free") | async (202) |
| target color palette for Create Image Pro | `target_palette` (beta, 2–256 hex colours) on `generate-image-v2`, `generate-with-style-v2`, `create-image-pro-flash` | — |
| VFX in MCP & API | same `/vfx` routes; `vfx_workbench` is the MCP tool | — |
| normal maps | `POST /normal-map` — 15–60 s, `pro`/`lite` modes, animations as a strip | async (202) |

## 6. The undated remainder

Cannot be told from "always there" by anything in the spec. By section
(operation counts, mode where it matters):

- **Characters** — creation 7 (`create-character-v3` is the entry point:
  reference image → 8 views at `ceil(w·h·8/65536)` generations, or from
  scratch via pixen; `characters/animations` and `animate-character` add
  2–12 frames to an existing character in any or all directions),
  **library 17** (list, get, rename, tags, duplicate, ungroup, canvas
  resize, mirror a direction, delete; exports **zip / spritesheet / GIF /
  Aseprite**), **equipment 10** (make, wear, recolour, rename, delete an
  item; put equipment on an animation; fit hair; take an outfit apart;
  export ZIP; Tier 1+).
- **Objects** — creation 9 (1- or 8-direction, Pro Flash, states,
  animations, import a PNG, expand rotations, frame selection), library
  15 (same family as characters).
- **Images** — `create-image-pixen` (sync, 16 px up to 768, sides divisible
  by 4), `generate-image-v2` (Pro, async), `generate-with-style-v2`,
  `create-image-pixflux-background`, image-to-pixel-art ×3.
- **Animation** — `interpolation-v2` (first + last frame), `edit-animation-v2`,
  `transfer-outfit-v2`, `animate-with-text-v2` (async), VFX 3.
- **Rotation** — `generate-8-rotations-v3` (from one frame or from
  directions already drawn), `generate-8-rotations-v2` (Pro).
- **Editing** — `edit-images-v2`, `edit-image-pixen` (1 generation),
  `edit-image`, Pro Flash edit; inpaint ×3.
- **Maps & tiles** — tilesets 13 (`create-tileset` has **42 request
  params**; Wang tiles, `?layout=47` for Godot autotiling, import),
  tiles 10 (isometric, tiles-pro), map objects 2, rooms 8 (themes,
  doorways that join, furniture cut-out, `pack.zip` / `kit.zip`),
  parallax backgrounds 4 (four transparent looping layers — **new since
  Dec 17**).
- **Interface & dialogue** — game UI 9 (sets, states, 9-slices, zip),
  portraits & voice 9 (`talking-gif` and `lip-sync` free), fonts 2.
- **Audio** — music 8 (**creation needs Tier 2**; loops Tier 1+), sound
  effects 5 (Tier 1+).
- **Utilities** — cleanup 6 (`unzoom`, `remove-background`, `resize`
  [1 generation], …), enhance-prompt 3, image-to-text 1, jobs 2, uploads 2.

## 7. Account reach (read-only, today)

With the stored token, three GETs, no generation:

- `GET /v2/balance` → `{"credits":{"type":"usd","usd":0.0},"subscription":
  {"type":"generations","status":"active","plan":"Tier 1: Pixel
  Apprentice","generations":2458.6,"total":2488.6}}` — 30 generations used.
- `GET /v2/pro-flash/capabilities` → revision `pro-flash-presets-48-128-2026-09-29`;
  create presets 16×16 … 128×128 (16×16 experimental), custom sizes
  16–256 in steps of 4 (beta); edit and inpaint from 32×32;
  `supports_no_background`, `supports_style_options`; `max_reference_images: 0` for create.
- `GET /v2/pro-flash/cost` → 422 without `operation`, `width`, `height`
  (the cost pre-flight is a real contract to wrap).

Tier 1 opens: Pro Flash, PixMiniMax, tiles/tileset Pro, sound effects, music
loops, create-texture, equipment, rooms (one description says "Tier 1
(Pixel Apprentice) or higher", the section blurb says "needs Tier 2" — the
docs disagree; probe when that lane is built). Closed: `POST /music`.

## 8. What the runtime means for the port

Kernel facts (source, local checkout `6a05288` of Nov 25; `origin/dev`
`2ac7e0c` of Dec 26 is 96 commits ahead with **no change under
`src/kernel/api/`**):

- api sandbox `os` = `time`, `date` — **no sleep**.
- **http budget 5 calls per invocation**; per-call `timeout_s` default 30 s,
  clamp 1–300 s. (A package execute timeout of 300 s is what the
  authoring skill records, measured 2026-11-15; it was not re-verified in
  source today.)
- filespace: read cap 1 MB per file, quota 256 MB (`files_quota_mb`),
  flat slug names; result strings are capped — **results are metadata,
  bytes go to files**.
- `writes_gated` defaults to 0 — the package's POSTs are ungated today.
- binary through the bridge only on NUL-fixed kernels (all current ones);
  `ctx.http.upload` for the one multipart case.

Consequences:

1. **Split submit from poll.** A submit command makes one POST and returns
   the job id(s); a `job get <id>` command makes one GET and, on
   `completed`, writes `last_response.images` to filespace. The agent
   re-invokes between polls — each invocation gets a fresh 5-call budget,
   and nothing sleeps or spins inside the sandbox. A submit-and-wait loop
   inside one invocation would exhaust the budget in four polls and
   hammer the API into the concurrent-jobs 429.
2. **`shared.interpret` needs a job branch.** Today only 200 is success and
   the caller reads `json.image(s)`; on the 17 "200 + job id" endpoints
   that ends as "no image in response".
3. **Three job shapes**: single `background_job_id`; `background_job_ids[]`
   per direction; resource-poll (`GET objects/{id}` …).
4. **Exports are plain binary GETs** on the one egress host — `ctx.fs.write`
   the bytes, return `{path, size}`. Reading library pixels by URL would
   need `cdn.pixellab.ai` / `supabase.pixellab.ai` in `egress_hosts`
   (a manifest change that re-binds approval); exports avoid that.
5. **Cost pre-flights are free** (`pro-flash/cost`, `balance`) and belong
   in the commands that spend.

## 9. House rules (independent of upstream)

- **Metered-account controls — not owed here (corrected 2026-12-28).** The
  first version of this section read the 2026-12-21 owner ruling for a
  command that spends a third-party metered account (worked instance:
  `projects/animus-package-novelai-diffusion`: holder-only wording, a
  no-self-initiation line, reserve-before-the-wire in `set_state`, one
  request in flight, a per-day cap in the spent unit, a ledger the holder
  reads) as debt on this package. It is not: the owner ruled on reading it
  that the ruling was for **NovelAI only**, whose usage policy requires
  usage to match an individual user (shared accounts were being used to
  hand out free Opus-tier generations). Pixellab is pay-as-you-go and
  serves indie studios; a rate limit there would be intrusive. So no
  holder wording, cap, lock or ledger is added for Pixellab, and §10's
  "fold in" note is withdrawn. Left as a fact, not a debt: generation
  POSTs run ungated because the instance-level write gate (`writes_gated`)
  is off by default — a kernel setting, not a package rule.
- **Docs**: README's source-of-truth link (v1), the `ENDPOINTS.md` deltas in
  §4, and the cost model text (v2 reports USD credits *and* a subscription
  separately).

## 10. Proposed cut

Sizes are param counts of the request bodies (flattened), as a proxy for
authoring and test effort.

**0.2.0 — v2 port (parity).** Base `/v2`; rename the two paths; `balance
get` → `credits.usd` + subscription block; `background_removal_task` on
pixflux; mark the six non-default commands in their descriptions ("older
engine — prefer …" where the successor exists); README/ENDPOINTS from the
v2 spec; fixtures on v2 paths and shapes. All sync, no new plumbing.
*(The first version's "fold in the §9 controls" note is withdrawn — §9:
the metered-account ruling was NovelAI-only, owner 2026-12-28.)*

**0.3.0 — jobs + the image/animation defaults.** Job plumbing (§8.1–3):
`job get [id]`, `job cancel <id>`, submits return receipts and remember the
last job id in state. Commands: `create pixen` (sync, 10 params),
`create pro flash` (8 params, async; capabilities + cost pre-flight,
`target_palette`), `animate text v3` (9, async 200+job), `animate
pixminimax` (12), `animate skeleton v3` (12) + `skeleton custom` (7),
`rotate 8` (7), `edit pixen` (6), `image to pixelart` (7, sync) and its Pro
Flash variant (5), `unzoom` (2), `normal map` (10), `vfx create/list/delete`
(9). This is the layer the sprite lanes need: `animate-with-text-v3` is the
first documented route to clips beyond 64×64 / 4 frames.

**0.4.0 — library: characters and objects, read side first.** `character
list/get`, exports (zip, spritesheet, GIF, Aseprite → filespace), the
object twins; then creation: `create character v3` (14), `character
state`, `character animate` (by id, per-direction jobs), equipment. The
account already holds 206 character entries in 159 groups, 37 with
animations (`projects/pixellab-asset-library/ledger-2026-12-17.md`) — the
read side alone makes the package useful for what is already made.

**By project need, later:** tilesets and tiles (`create-tileset`, 42
params), rooms, parallax backgrounds, map objects, UI assets,
portraits/voice/`talking-gif`, fonts, sound effects. Music creation is
outside this account's tier.

**Out of REST reach:** maps and their exports, Game Builder, the two
workbench tools — MCP only. An api package speaks REST; reaching those
would be an Animus transport decision, not a package update.

**Probes that cost generations (need the owner's go before authoring 0.3.0):**
one `create-image-pro-flash` at 64×64 (≈5 generations; `pro-flash/cost`
gives the exact figure first, free) and one `animate-with-text-v3` at 64×64
(≈1–2) — to capture the real `last_response` for both job shapes (the
schema types it only as `object|null`). About 7 of 2,458 generations.
Everything else is fixture-tested against the spec, with one live smoke at
the end of each release.

**Tripwire instead of chasing:** with 6 operations added and 43 edited in
11 days, the package should wrap by need and carry a drift check — pin the
spec at each release, re-diff before the next (added / removed / changed
operations among the ones the package wraps). The two scripts used today
(`opdiff.py`, `classify.py`) already do this against a snapshot and can
become `tools/spec_drift.py` with a pinned copy.

## 11. Evidence and method

- Snapshots and scripts: `.tmp-pixellab-stocktake/` (workspace root) —
  `v1-openapi.json`, `v2-openapi.json`, `llms-www.txt`, `v2-llms.txt`,
  `mcp-docs.html`, `spec_overview.py`, `opdiff.py` (`$ref`-resolved request
  and response flattening, v1→v2 param diff), `classify.py` (sync/async),
  `appendix-ops.md`, `pairstatus.txt`. Dec 17 snapshot for the delta:
  `.tmp-pixellab-upstream/openapi.json` (150 / 175).
- Calls made: the four spec/doc downloads; four unauthenticated route
  probes (401/405 = alive); three authenticated GETs with the stored
  token (`PIXELLAB_API_TOKEN`, read from `.secrets/env`, never printed);
  GitHub API for the two SDK repos (python: newest tagged release v1.0.5,
  2025-05-07; js: v1.0.2, 2025-06-15 — neither tracks v2, so they cannot
  date features either).
- Not verified: the contents of `last_response` for a completed job (needs
  a paid call); the exact position of the docs' LEGACY rule (read from
  ordering); the tier for rooms (docs disagree); whether v2 already existed
  on 2026-09-26.

## Appendix A — all 181 v2 operations (2026-12-28)

| section | verb | endpoint | what | mode |
|---|---|---|---|---|
| Account | GET | `GET /balance` | Get balance | sync |
| Documentation | GET | `GET /llms.txt` | Get LLM-friendly API documentation | sync |
| Create Image | POST | `POST /create-image-bitforge` | Create image (bitforge) | sync |
| Create Image | POST | `POST /create-image-pixen` | Create image (pixen) | sync |
| Create Image | POST | `POST /create-image-pixflux` | Create image (pixflux) | sync |
| Create Image | POST | `POST /create-image-pixflux-background` | Create image (pixflux, background) | async (202 + job id) |
| Create Image | POST | `POST /create-image-pro-flash` | Create image (Pro Flash) | async (202 + job id) |
| Create Image | POST | `POST /generate-image-v2` | Generate image (Pro) | async (202 + job id) |
| Create Image | POST | `POST /generate-with-style-v2` | Generate with style (Pro) | async (202 + job id) |
| Create Image | GET | `GET /pro-flash/capabilities` | Get Pro Flash capabilities | sync |
| Create Image | GET | `GET /pro-flash/cost` | Estimate Pro Flash generation cost | sync |
| Image to Pixel Art | POST | `POST /image-to-pixelart` | Convert image to pixel art | sync |
| Image to Pixel Art | POST | `POST /image-to-pixelart-pro` | Convert image to pixel art (Pro) | async (202 + job id) |
| Image to Pixel Art | POST | `POST /image-to-pixelart-pro-flash` | Convert image to pixel art (Pro Flash) | async (202 + job id) |
| Character Creation | POST | `POST /animate-character` | Animate character | async (200 + job id) |
| Character Creation | POST | `POST /characters/animations` | Create Character Animation | async (200 + job id) |
| Character Creation | POST | `POST /create-character-pro` | Create character with Pro mode (8 directions) | async (200 + job id) |
| Character Creation | POST | `POST /create-character-pro-flash` | Create character (Pro Flash) | async (202 + job id) |
| Character Creation | POST | `POST /create-character-state` | Create a state of an existing character | async (200 + job id) |
| Character Creation | POST | `POST /create-character-v3` | Create character (v3, 8 rotations) | async (200 + job id) |
| Character Creation | POST | `POST /create-character-with-4-directions` | Create character with 4 directions | async (200 + job id) |
| Character Library | GET | `GET /characters` | List user's characters | sync |
| Character Library | DELETE | `DELETE /characters/{character_id}` | Delete one character state | sync |
| Character Library | GET | `GET /characters/{character_id}` | Get character details | sync |
| Character Library | PATCH | `PATCH /characters/{character_id}` | Rename a character | sync |
| Character Library | DELETE | `DELETE /characters/{character_id}/animations` | Delete animations from a character | sync |
| Character Library | DELETE | `DELETE /characters/{character_id}/animations/{animation_group_id}` | Delete all directions of a character animation | sync |
| Character Library | PATCH | `PATCH /characters/{character_id}/animations/{animation_group_id}` | Rename a character animation | sync |
| Character Library | DELETE | `DELETE /characters/{character_id}/animations/{animation_group_id}/directions/{direction}` | Delete one direction of a character animation | sync |
| Character Library | POST | `POST /characters/{character_id}/animations/{animation_group_id}/mirror` | Mirror a character animation direction | sync |
| Character Library | GET | `GET /characters/{character_id}/aseprite` | Export character as Aseprite | sync |
| Character Library | POST | `POST /characters/{character_id}/canvas` | Change a character's canvas size | sync |
| Character Library | POST | `POST /characters/{character_id}/duplicate` | Duplicate a character state | sync |
| Character Library | GET | `GET /characters/{character_id}/gif` | Export character as GIF | sync |
| Character Library | GET | `GET /characters/{character_id}/spritesheet` | Export character as spritesheet | sync |
| Character Library | PATCH | `PATCH /characters/{character_id}/tags` | Update character tags | sync |
| Character Library | POST | `POST /characters/{character_id}/ungroup` | Split a state off into its own character | sync |
| Character Library | GET | `GET /characters/{character_id}/zip` | Export character as ZIP | sync |
| Character Equipment | GET | `GET /characters/{character_id}/equipment` | Get a character's equipment | sync |
| Character Equipment | POST | `POST /characters/{character_id}/equipment/animations/{animation_group_id}` | Put equipment on an animation | sync |
| Character Equipment | GET | `GET /characters/{character_id}/equipment/export` | Download a character's equipment as ZIP | sync |
| Character Equipment | POST | `POST /characters/{character_id}/equipment/fit-hair` | Fit the worn hair under the worn headwear | sync |
| Character Equipment | POST | `POST /characters/{character_id}/equipment/items` | Make an equipment item | sync |
| Character Equipment | DELETE | `DELETE /characters/{character_id}/equipment/items/{item_id}` | Delete an equipment item | sync |
| Character Equipment | PATCH | `PATCH /characters/{character_id}/equipment/items/{item_id}` | Rename an equipment item | sync |
| Character Equipment | POST | `POST /characters/{character_id}/equipment/items/{item_id}/recolour` | Recolour an equipment item | sync |
| Character Equipment | POST | `POST /characters/{character_id}/equipment/items/{item_id}/wear` | Wear or take off an equipment item | sync |
| Character Equipment | POST | `POST /characters/{character_id}/equipment/take-apart` | Take a character's outfit apart into items | sync |
| Object Creation | POST | `POST /create-1-direction-object` | Create a 1-direction object | async (200 + job id) |
| Object Creation | POST | `POST /create-8-direction-object` | Create an 8-direction object | async (200 + job id) |
| Object Creation | POST | `POST /create-object-pro-flash` | Create object (Pro Flash) | async (202 + job id) |
| Object Creation | POST | `POST /objects/import` | Import a PNG as an object | sync |
| Object Creation | POST | `POST /objects/{object_id}/animations` | Add an animation to an existing object | async (200 + job id) |
| Object Creation | POST | `POST /objects/{object_id}/dismiss-review` | Discard a review: a frame pack, or an 8-direction expansion | sync |
| Object Creation | POST | `POST /objects/{object_id}/expand-rotations` | Expand a 1-direction object into 8 directions | async (200 + job id) |
| Object Creation | POST | `POST /objects/{object_id}/select-frames` | Keep frames of a review object, or keep an 8-direction expansion | sync |
| Object Creation | POST | `POST /objects/{object_id}/states` | Create a state of an existing object | async (200 + job id) |
| Object Library | GET | `GET /objects` | List user's objects | sync |
| Object Library | DELETE | `DELETE /objects/{object_id}` | Delete an object and all associated data | sync |
| Object Library | GET | `GET /objects/{object_id}` | Get object details | sync |
| Object Library | PATCH | `PATCH /objects/{object_id}` | Rename an object | sync |
| Object Library | DELETE | `DELETE /objects/{object_id}/animations` | Delete animations from an object | sync |
| Object Library | PATCH | `PATCH /objects/{object_id}/animations/{animation_group_id}` | Rename an object animation | sync |
| Object Library | POST | `POST /objects/{object_id}/animations/{animation_group_id}/mirror` | Mirror an object animation direction | sync |
| Object Library | GET | `GET /objects/{object_id}/aseprite` | Export object as Aseprite | sync |
| Object Library | POST | `POST /objects/{object_id}/canvas` | Change an object's canvas size | sync |
| Object Library | POST | `POST /objects/{object_id}/duplicate` | Duplicate an object state | sync |
| Object Library | GET | `GET /objects/{object_id}/gif` | Export object as GIF | sync |
| Object Library | GET | `GET /objects/{object_id}/spritesheet` | Export object as spritesheet | sync |
| Object Library | PATCH | `PATCH /objects/{object_id}/tags` | Update object tags | sync |
| Object Library | POST | `POST /objects/{object_id}/ungroup` | Split a state off into its own object | sync |
| Object Library | GET | `GET /objects/{object_id}/zip` | Export object as ZIP | sync |
| Animate | POST | `POST /animate-pixminimax` | Animate with text (PixMiniMax) | async (200 + job id) |
| Animate | POST | `POST /animate-with-text` | Animate with text | sync |
| Animate | POST | `POST /animate-with-text-v2` | Animate with text (pro) | async (202 + job id) |
| Animate | POST | `POST /animate-with-text-v3` | Animate with text (v3) | async (200 + job id) |
| Animate | POST | `POST /edit-animation-v2` | Edit animation (Pro) | async (202 + job id) |
| Animate | POST | `POST /interpolation-v2` | Interpolate (Pro) | async (202 + job id) |
| Animate | POST | `POST /transfer-outfit-v2` | Transfer outfit (Pro) | async (202 + job id) |
| Skeleton Animation | POST | `POST /animate-with-skeleton` | Animate with skeleton | sync |
| Skeleton Animation | POST | `POST /animate-with-skeleton-v3` | Animate with skeleton v3 | async (200 + job id) |
| Skeleton Animation | POST | `POST /estimate-custom-skeleton` | Estimate custom skeleton | async (200 + job id) |
| Skeleton Animation | POST | `POST /estimate-skeleton` | Estimate skeleton | sync |
| VFX | POST | `POST /vfx` | Create VFX | async (202 + job id) |
| VFX | GET | `GET /vfx/effects` | List saved effects | sync |
| VFX | DELETE | `DELETE /vfx/effects/{effect_id}` | Delete a saved effect | sync |
| Rotate | POST | `POST /generate-8-rotations-v2` | Generate 8 rotations (Pro) | async (202 + job id) |
| Rotate | POST | `POST /generate-8-rotations-v3` | Generate 8 rotations (v3) | async (200 + job id) |
| Rotate | POST | `POST /rotate` | Rotate character or object | sync |
| Edit | POST | `POST /edit-image` | Edit image | async (202 + job id) |
| Edit | POST | `POST /edit-image-pixen` | Edit image (pixen) | async (202 + job id) |
| Edit | POST | `POST /edit-image-pro-flash` | Edit image (Pro Flash) | async (202 + job id) |
| Edit | POST | `POST /edit-images-v2` | Edit images (Pro) | async (202 + job id) |
| Edit | POST | `POST /save-to-asset` | Save pixels into a stored asset | sync |
| Inpaint | POST | `POST /inpaint` | Inpaint image | sync |
| Inpaint | POST | `POST /inpaint-image-pro-flash` | Inpaint image (Pro Flash) | async (202 + job id) |
| Inpaint | POST | `POST /inpaint-v3` | Inpaint image (Pro) | async (202 + job id) |
| Tilesets | POST | `POST /create-tileset` | Create top-down tileset (async processing) | async (202 + job id) |
| Tilesets | POST | `POST /create-tileset-sidescroller` | Create sidescroller tileset (async processing) | async (202 + job id) |
| Tilesets | GET | `GET /tilesets` | List user's tilesets | sync |
| Tilesets | POST | `POST /tilesets` | Create a tileset · alias of /create-tileset | async (202 + job id) |
| Tilesets | GET | `GET /tilesets-sidescroller` | List your sidescroller tilesets | sync |
| Tilesets | POST | `POST /tilesets-sidescroller` | Create a sidescroller tileset · alias of /create-tileset-sidescroller | async (202 + job id) |
| Tilesets | DELETE | `DELETE /tilesets-sidescroller/{tileset_id}` | Delete a sidescroller tileset | async (200 + job id) |
| Tilesets | GET | `GET /tilesets-sidescroller/{tileset_id}` | Get a sidescroller tileset by ID | sync |
| Tilesets | POST | `POST /tilesets/import` | Import your own tileset (free) | sync |
| Tilesets | DELETE | `DELETE /tilesets/{tileset_id}` | Delete a top-down tileset | async (200 + job id) |
| Tilesets | GET | `GET /tilesets/{tileset_id}` | Get generated tileset by ID | async (200 + job id) |
| Tilesets | PATCH | `PATCH /tilesets/{tileset_id}` | Rename a tileset | sync |
| Tilesets | PATCH | `PATCH /tilesets/{tileset_id}/shape` | Change a crisp tileset's shape | sync |
| Tiles | POST | `POST /create-isometric-tile` | Create isometric tile (async processing) | async (202 + job id) |
| Tiles | POST | `POST /create-texture` | Create texture | async (202 + job id) |
| Tiles | POST | `POST /create-tiles-pro` | Create tiles pro (async processing) | async (202 + job id) |
| Tiles | GET | `GET /isometric-tiles` | List user's isometric tiles | sync |
| Tiles | DELETE | `DELETE /isometric-tiles/{tile_id}` | Delete an isometric tile | sync |
| Tiles | GET | `GET /isometric-tiles/{tile_id}` | Get generated isometric tile by ID | async (200 + job id) |
| Tiles | GET | `GET /tiles-pro` | List your tiles-pro tiles | sync |
| Tiles | POST | `POST /tiles-pro/import` | Import your own tiles (free) | sync |
| Tiles | DELETE | `DELETE /tiles-pro/{tile_id}` | Delete a tiles-pro tile | sync |
| Tiles | GET | `GET /tiles-pro/{tile_id}` | Get generated tiles pro by ID | sync |
| Map Objects | POST | `POST /map-objects` | Create map object | async (200 + job id) |
| Map Objects | GET | `GET /map-objects/{object_id}` | Get map object status + metadata | sync |
| Rooms | POST | `POST /create-room` | Create room | async (202 + job id) |
| Rooms | GET | `GET /rooms` | List rooms | sync |
| Rooms | DELETE | `DELETE /rooms/{room_id}` | Delete room | sync |
| Rooms | GET | `GET /rooms/{room_id}` | Get room | sync |
| Rooms | POST | `POST /rooms/{room_id}/add-furniture-to-objects` | Put a room's furniture in Objects | sync |
| Rooms | POST | `POST /rooms/{room_id}/cut-out-furniture` | Cut out a room's furniture | async (202 + job id) |
| Rooms | GET | `GET /rooms/{room_id}/kit.zip` | Download a room's building kit | sync |
| Rooms | GET | `GET /rooms/{room_id}/pack.zip` | Download a room pack | sync |
| Parallax Backgrounds | POST | `POST /create-parallax-background` | Create parallax background | async (202 + job id) |
| Parallax Backgrounds | GET | `GET /parallax-backgrounds` | List parallax backgrounds | sync |
| Parallax Backgrounds | DELETE | `DELETE /parallax-backgrounds/{background_id}` | Delete parallax background | sync |
| Parallax Backgrounds | GET | `GET /parallax-backgrounds/{background_id}` | Get parallax background | sync |
| Game UI | POST | `POST /create-ui-asset` | Create UI panel (Pro) | async (202 + job id) |
| Game UI | POST | `POST /generate-ui-v2` | Generate UI (Pro) | async (202 + job id) |
| Game UI | GET | `GET /ui-assets` | List UI assets | sync |
| Game UI | POST | `POST /ui-assets/states` | Create UI element states | async (202 + job id) |
| Game UI | DELETE | `DELETE /ui-assets/{ui_asset_id}` | Delete UI asset | sync |
| Game UI | GET | `GET /ui-assets/{ui_asset_id}` | Get UI asset | sync |
| Game UI | PATCH | `PATCH /ui-assets/{ui_asset_id}` | Update UI asset | sync |
| Game UI | POST | `POST /ui-assets/{ui_asset_id}/split` | Split UI template into elements | sync |
| Game UI | GET | `GET /ui-assets/{ui_asset_id}/zip` | Download UI asset as ZIP | sync |
| Portraits & Voice | DELETE | `DELETE /characters/{character_id}/portrait` | Delete a character's portrait | sync |
| Portraits & Voice | POST | `POST /characters/{character_id}/portrait` | Set a character's portrait | sync |
| Portraits & Voice | DELETE | `DELETE /characters/{character_id}/vocal-animation/{mood}` | Delete one talking expression | sync |
| Portraits & Voice | POST | `POST /lip-sync` | Get the lip-sync frame plan for text (free) | sync |
| Portraits & Voice | POST | `POST /portrait-character-pro` | Portrait ↔ character (Pro) | async (202 + job id) |
| Portraits & Voice | GET | `GET /portrait-character-pro/{job_id}` | Get portrait ↔ character job status + result | sync |
| Portraits & Voice | POST | `POST /talking-gif` | Lip-sync text to a talking GIF (free) | sync |
| Portraits & Voice | POST | `POST /vocal-animation` | Generate talking mouth positions for a portrait | async (202 + job id) |
| Portraits & Voice | GET | `GET /vocal-animation/{job_id}` | Get mouth-position job status + result | sync |
| Fonts | POST | `POST /generate-font-pro` | Generate pixel font (Pro) | async (202 + job id) |
| Fonts | GET | `GET /generate-font-pro/{job_id}` | Get font-pro job status + result | sync |
| Music | GET | `GET /music` | List music | sync |
| Music | POST | `POST /music` | Create music | async (202 + job id) |
| Music | POST | `POST /music/improve-style` | Improve a music style | sync |
| Music | POST | `POST /music/lyrics` | Write lyrics | sync |
| Music | DELETE | `DELETE /music/{song_id}` | Delete music | sync |
| Music | GET | `GET /music/{song_id}` | Get music | sync |
| Music | PATCH | `PATCH /music/{song_id}` | Rename music | sync |
| Music | POST | `POST /music/{song_id}/loop` | Loop music | async (202 + job id) |
| Sound Effects | GET | `GET /sound-effects` | List sound effects | sync |
| Sound Effects | POST | `POST /sound-effects` | Create sound effect | async (202 + job id) |
| Sound Effects | DELETE | `DELETE /sound-effects/{sound_effect_id}` | Delete sound effect | sync |
| Sound Effects | GET | `GET /sound-effects/{sound_effect_id}` | Get sound effect | sync |
| Sound Effects | PATCH | `PATCH /sound-effects/{sound_effect_id}` | Rename sound effect | sync |
| Cleanup | POST | `POST /correct-pixelart` | Correct pixel art | sync |
| Cleanup | POST | `POST /normal-map` | Normal map | async (202 + job id) |
| Cleanup | POST | `POST /reduce-colors` | Reduce colors | sync |
| Cleanup | POST | `POST /remove-background` | Remove background | sync |
| Cleanup | POST | `POST /resize` | Resize pixel art image | sync |
| Cleanup | POST | `POST /unzoom` | Unzoom pixel art | sync |
| Enhance Prompt | POST | `POST /enhance-animation-v3-prompt` | Enhance animation v3 prompt | sync |
| Enhance Prompt | POST | `POST /enhance-character-v3-prompt` | Enhance character v3 prompt | sync |
| Enhance Prompt | POST | `POST /enhance-pixen-prompt` | Enhance pixen prompt | sync |
| Image to Text | POST | `POST /image-to-text` | Image to text | sync |
| Jobs | DELETE | `DELETE /background-jobs/{job_id}` | Cancel a background job | async (200 + job id) |
| Jobs | GET | `GET /background-jobs/{job_id}` | Get background job status | async (200 + job id) |
| Uploads | POST | `POST /uploads` | Upload an image to reference from other tools | sync |
| Uploads | POST | `POST /uploads/{ticket}` | Upload an image with an upload URL from the MCP tool | sync |

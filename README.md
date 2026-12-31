# animus-package-pixellab

PixelLab pixel-art generation API as an [Animus](https://github.com/railstracks/animus)
api package (manifest v1). Turns [PixelLab's](https://www.pixellab.ai/) generation
models into agent tools: text-to-image, style transfer, two animation models,
rotation, inpainting, and skeleton estimation.

Source of truth: the PixelLab v2 OpenAPI spec at
`https://api.pixellab.ai/v2/openapi.json` (pinned snapshot under `docs/upstream/`).

## Commands

| Command | Endpoint | What it does |
|---|---|---|
| `generate pixflux` | POST `/v2/create-image-pixflux` | Text → pixel art (16–400px/side) |
| `generate bitforge` | POST `/v2/create-image-bitforge` | Style-transfer generation (≤200×200 area) |
| `animate skeleton` | POST `/v2/animate-with-skeleton` | 4-frame animation windows from 3 skeleton poses |
| `animate text` | POST `/v2/animate-with-text` | Text-guided animation (64×64 only) |
| `rotate` | POST `/v2/rotate` | Turn a character between views/directions |
| `inpaint` | POST `/v2/inpaint` | Mask-guided editing |
| `skeleton estimate` | POST `/v2/estimate-skeleton` | Image → 18 labeled keypoints |
| `skeleton estimate custom` | POST `/v2/estimate-custom-skeleton` | Custom rigs (wings/tails) placed on 1–16 frames (job) |
| `animate skeleton v3` | POST `/v2/animate-with-skeleton-v3` | Pose-driven animation from one frame, 3–15 skeletons (job) |
| `rotate 8` | POST `/v2/generate-8-rotations-v3` | 8 rotations from one frame, upstream's default (job) |
| `create character` | POST `/v2/create-character-v3` | Character from reference or scratch, into your library (job) |
| `create character pro` | POST `/v2/create-character-pro` | Pro character creation: style/concept/rotate (job) |
| `create character pro flash` | POST `/v2/create-character-pro-flash` | Fast character creation, text or south-facing image (job; 202) |
| `create character 4 directions` | POST `/v2/create-character-with-4-directions` | 4-direction character (south/east/north/west) (job) |
| `character state create` | POST `/v2/create-character-state` | Add a state to a library character (job) |
| `character animate` | POST `/v2/animate-character` | Animate a library character, one job per direction |
| `character animation create` | POST `/v2/characters/animations` | Add motion via the animations route (same schema) |
| `create object` | POST `/v2/create-1-direction-object` | One-direction object into your library (job) |
| `create object 8 directions` | POST `/v2/create-8-direction-object` | 8-direction object from text/reference/style (job) |
| `create object pro flash` | POST `/v2/create-object-pro-flash` | Fast object creation, 1 or 8 directions (job; 202) |
| `rotate 8 pro` | POST `/v2/generate-8-rotations-v2` | Pro 8-direction set: rotate/style/concept (job; 32–168px) |
| `balance get` | GET `/v2/balance` | USD credits + subscription generations |
| `create pixen` | POST `/v2/create-image-pixen` | Fast text → pixel art (÷4 sizes, up to 768px; area ≤ 512×512) |
| `create pro flash` | POST `/v2/create-image-pro-flash` | Pro Flash native pixel-art image (job; ~5 generations provisional) |
| `generate pro` | POST `/v2/generate-image-v2` | Best-quality generation + reference images (job) |
| `generate style` | POST `/v2/generate-with-style-v2` | Style-reference generation, 1–4 style images (job) |
| `generate background` | POST `/v2/create-image-pixflux-background` | Tileable backgrounds (job) |
| `pro flash capabilities` | GET `/v2/pro-flash/capabilities` | Pro Flash feature document (free) |
| `pro flash cost` | GET `/v2/pro-flash/cost` | Pro Flash pricing by operation + size (free) |
| `image to pixelart` | POST `/v2/image-to-pixelart` | Image → pixel art conversion, sync |
| `image to pixelart pro` | POST `/v2/image-to-pixelart-pro` | Higher-fidelity conversion (job) |
| `image to pixelart pro flash` | POST `/v2/image-to-pixelart-pro-flash` | Pro Flash conversion (job; 6 generations/image) |
| `animate text v3` | POST `/v2/animate-with-text-v3` | Text-guided animation, upstream's recommended default (4–16 even frames) |
| `animate text pro` | POST `/v2/animate-with-text-v2` | v2-route animation with view/direction/palette (job) |
| `animate pixminimax` | POST `/v2/animate-pixminimax` | Long-clip animation, up to 40 frames, priced by time (job) |
| `animation edit` | POST `/v2/edit-animation-v2` | Edit 2–16 animation frames (job) |
| `animation interpolate` | POST `/v2/interpolation-v2` | Keyframe → keyframe in-between frames (job; cost follows keyframe size) |
| `transfer outfit` | POST `/v2/transfer-outfit-v2` | Apply an outfit to 2–16 frames (job) |
| `unzoom` | POST `/v2/unzoom` | Detect and undo an upscale (sync) |
| `correct pixelart` | POST `/v2/correct-pixelart` | Clean up stray/misplaced pixels (sync) |
| `reduce colors` | POST `/v2/reduce-colors` | Quantize to a palette (sync) |
| `remove background` | POST `/v2/remove-background` | Transparent-background cutout (sync) |
| `resize` | POST `/v2/resize` | AI-resize: redrawn at target size, 1 generation flat (sync) |
| `normal map` | POST `/v2/normal-map` | Normal maps from art or strips (job) |
| `image to text` | POST `/v2/image-to-text` | Describe an image / answer a question (sync) |
| `enhance animation prompt` | POST `/v2/enhance-animation-v3-prompt` | Upstream-tuned animation prompt (free) |
| `enhance character prompt` | POST `/v2/enhance-character-v3-prompt` | Upstream-tuned character prompt (free) |
| `enhance pixen prompt` | POST `/v2/enhance-pixen-prompt` | Upstream-tuned pixen prompt (free) |
| `vfx create` | POST `/v2/vfx` | Effects from plain words, quoted at submit (job) |
| `vfx list` | GET `/v2/vfx/effects` | Saved effects, cursor-paginated (free) |
| `vfx delete` | DELETE `/v2/vfx/effects/{effect_id}` | Delete a saved effect |
| `edit image` | POST `/v2/edit-image` | Text-guided edit on an explicit target canvas (job) |
| `edit pixen` | POST `/v2/edit-image-pixen` | Fast pose-preserving edit, 1 generation (job) |
| `edit pro flash` | POST `/v2/edit-image-pro-flash` | One-image edit at a native size, text or reference (job) |
| `edit images pro` | POST `/v2/edit-images-v2` | Batch edit 1–16 images, upstream’s recommended default (job) |
| `asset save` | POST `/v2/save-to-asset` | Write an image back into the library (free, sync) |
| `inpaint pro` | POST `/v2/inpaint-v3` | Mask-area inpainting, white = generate (job) |
| `inpaint pro flash` | POST `/v2/inpaint-image-pro-flash` | Mask-pixel replacement at native size (job) |
| `character list` | GET /v2/characters | sync | Free — paginated read; page file in `data.file` |
| `character get` | GET /v2/characters/{character_id} | sync | Free — full detail |
| `character rename` | PATCH /v2/characters/{character_id} | sync | Free — declared-request (kernel PATCH) |
| `character state rename` | PATCH /v2/characters/{character_id} | sync | Free — declared-request; state_name + prompt together |
| `character tags set` | PATCH /v2/characters/{character_id}/tags | sync | Free — declared-request; replaces all tags |
| `character delete` | DELETE /v2/characters/{character_id} | sync | Free — one state; irreversible |
| `character duplicate` | POST /v2/characters/{character_id}/duplicate | sync | Free — animations not copied |
| `character ungroup` | POST /v2/characters/{character_id}/ungroup | sync | Free — split state into its own character |
| `character canvas set` | POST /v2/characters/{character_id}/canvas | sync | Free — 8-256 per side, %4, never crops |
| `character export zip` | GET /v2/characters/{character_id}/zip | sync | Free — binary to filespace |
| `character export spritesheet` | GET /v2/characters/{character_id}/spritesheet | sync | Free — ZIP: sheet PNG + layout JSON |
| `character export gif` | GET /v2/characters/{character_id}/gif | sync | Free — rotations or one animation direction |
| `character export aseprite` | GET /v2/characters/{character_id}/aseprite | sync | Free — tagged .aseprite file |
| `character animation delete` | DELETE /v2/characters/{character_id}/animations | sync | Free — no filter = wipe every animation; prefer delete group |
| `character animation delete group` | DELETE /v2/characters/{character_id}/animations/{animation_group_id} | sync | Free — all directions of one group; irreversible |
| `character animation rename` | PATCH /v2/characters/{character_id}/animations/{animation_group_id} | sync | Free — declared-request; every direction |
| `character animation delete direction` | DELETE /v2/characters/{character_id}/animations/{animation_group_id}/directions/{direction} | sync | Free — one direction; irreversible |
| `character animation mirror` | POST /v2/characters/{character_id}/animations/{animation_group_id}/mirror | sync | Free — horizontal flip only (no north/south) |
| `character equipment get` | GET /v2/characters/{character_id}/equipment | sync | Free — worn items, slots, names |
| `character equipment export` | GET /v2/characters/{character_id}/equipment/export | sync | Free — binary to filespace |
| `equipment item create` | POST /v2/characters/{character_id}/equipment/items | job | Tier 1+ — one piece; charged when worn |
| `equipment item rename` | PATCH /v2/characters/{character_id}/equipment/items/{item_id} | sync | Free — declared-request; empty name removes it |
| `equipment item delete` | DELETE /v2/characters/{character_id}/equipment/items/{item_id} | sync | Free — destructive and irreversible |
| `equipment item recolour` | POST /v2/characters/{character_id}/equipment/items/{item_id}/recolour | sync | Free — colour name or #rrggbb |
| `equipment item wear` | POST /v2/characters/{character_id}/equipment/items/{item_id}/wear | sync | Free — worn=true/false switch |
| `equipment wear on animation` | POST /v2/characters/{character_id}/equipment/animations/{animation_group_id} | job | Tier 1+ — inspect items alone first (costly) |
| `equipment fit hair` | POST /v2/characters/{character_id}/equipment/fit-hair | job | Tier 1+ — refit hair onto animations |
| `equipment take apart` | POST /v2/characters/{character_id}/equipment/take-apart | job | Tier 1+ — clothed character back to paperdoll + items |
| `object list` | GET /v2/objects | sync | Free — paginated read; page file in `data.file` |
| `object get` | GET /v2/objects/{object_id} | sync | Free — full detail |
| `object rename` | PATCH /v2/objects/{object_id} | sync | Free — declared-request (kernel PATCH) |
| `object state rename` | PATCH /v2/objects/{object_id} | sync | Free — declared-request; state only |
| `object tags set` | PATCH /v2/objects/{object_id}/tags | sync | Free — declared-request; replaces all tags |
| `object delete` | DELETE /v2/objects/{object_id} | sync | Free — destructive and irreversible |
| `object duplicate` | POST /v2/objects/{object_id}/duplicate | sync | Free — animations not copied |
| `object ungroup` | POST /v2/objects/{object_id}/ungroup | sync | Free — split state into its own object |
| `object canvas set` | POST /v2/objects/{object_id}/canvas | sync | Free — 8-400 per side, %4, never crops |
| `object animation delete` | DELETE /v2/objects/{object_id}/animations | sync | Free — by type or group id; ambiguous type refused |
| `object animation rename` | PATCH /v2/objects/{object_id}/animations/{animation_group_id} | sync | Free — declared-request; every direction |
| `object animation mirror` | POST /v2/objects/{object_id}/animations/{animation_group_id}/mirror | sync | Free — horizontal flip only (no north/south) |
| `object export zip` | GET /v2/objects/{object_id}/zip | sync | Free — all states; binary to filespace |
| `object export spritesheet` | GET /v2/objects/{object_id}/spritesheet | sync | Free — ZIP: sheet PNG + layout JSON |
| `object export gif` | GET /v2/objects/{object_id}/gif | sync | Free — rotations or one animation direction |
| `object export aseprite` | GET /v2/objects/{object_id}/aseprite | sync | Free — tagged .aseprite file |
| `job get` | GET `/v2/background-jobs/{job_id}` | Poll a background job; write result images when completed |
| `job cancel` | DELETE `/v2/background-jobs/{job_id}` | Cancel a still-processing job (queue position, freeing slot) |
| `upload` | POST `/v2/uploads` (or `/{ticket}`) | Store an image 3 days; returns the ref tools accept — free |

Full parameter reference: [`docs/ENDPOINTS.md`](docs/ENDPOINTS.md).

## How images flow

The package filespace is the image bus — the **flat** package directory
(kernel rule: slug names only, no subdirectories):

- **Inputs** (`init_image`, `reference_image`, `mask_image`, arrays like
  `init_images` = comma-separated paths) are filespace paths, read and
  base64-encoded by the script. Usually these are outputs of earlier calls.
- **Outputs** are decoded and written as PNG files; the result carries a
  verified `files` array of paths plus `meta.usage` (what the call cost).
  Without a `filename` param, names are auto-generated and never collide:
  `pixflux-20260926-041500_s42.png` (UTC timestamp + seed). With `filename`,
  the sanitized name is used and **overwrites** — that's the iteration
  workflow (`hero.png` refined across calls). Animation frames get `_f1.._f4`
  suffixes.

Reads are capped at 1 MB per file by the kernel — irrelevant for pixel art at
supported sizes, but noted for completeness.

## Composition recipes

The commands compose into full asset pipelines:

- **Walk cycle from scratch:** `generate pixflux` (character, transparent
  background) → `skeleton estimate` → edit the 3 pose frames →
  `animate skeleton` (repeat with the next 3-frame window, chaining frames
  via `init_images`) — or the v3 way: one frame + one skeleton per frame
  via `animate skeleton v3` (`write_motion_frames` writes the motion for
  you) → `inpaint` fixes → `rotate` for a single turn, `rotate 8` for the
  full 8-direction set.
- **Style-matched enemy set:** one `generate pixflux` hero as the
  `style_image`, then `generate bitforge` per enemy.
- **Rigging assist:** `skeleton estimate` gives z-ordered keypoints; the same
  JSON feeds `animate skeleton` and bitforge's `skeleton_keypoints`.
  Wings/tails/extra legs: `skeleton estimate custom` returns the rig +
  per-frame skeletons (in `job get`'s `data.result`), which feed
  `animate skeleton v3`'s `rig` / `first_frame_keypoints` / `keypoints`.
- **Persistent game cast (library routes):** `create character` (reference
  or scratch) builds an 8-direction character in your account library —
  then `character state create` dresses/wounds/ages them and
  `character animate` clips every direction off their own skeleton. The
  same flow exists for props: `create object` / `create object 8
  directions` / `create object pro flash`.

## Cost model

Every generation response carries a `usage` block (USD or generations,
account-dependent); the package surfaces it in `meta.usage`. Check
`balance get` before long runs — note plan-based accounts may report a
$0.00 balance while generations still succeed.
Client-side validation (sizes, enums, required masks, keypoint shape) fails
before any HTTP call — mistakes are free.

## State

| key | type | secret | notes |
|---|---|---|---|
| `api_token` | string | ✓ | from <https://pixellab.ai/account> |
| `base_url` | string | | default `https://api.pixellab.ai`, stored without a version suffix; script commands strip a trailing `/v1`, `/v2` or slash |

Egress: `api.pixellab.ai` only (declared in the manifest, deny-by-default
elsewhere).

## Development

```
python3 build.py              # emits built/manifest.json (scripts inlined)
lua tests/test_shared.lua     # helper unit tests
lua tests/test_commands.lua   # integration tests (stubbed http/fs, real files)
python3 tests/test_manifest.py # manifest lint (kernel rules mirrored)
```

All three suites green before every publish. Lua 5.4.

## License

MIT

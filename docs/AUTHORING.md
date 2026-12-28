# AUTHORING.md — how commands, scripts, tests and pull requests are written here

Conventions for `animus-package-pixellab`. The issues of the PixelLab v2 program cite
the sections of this file instead of repeating them. Where an issue says something more
specific than this file, the issue is right for that issue.

## 1. Layout

| Path | What lives there |
|---|---|
| `manifest/manifest.json` | the package: identity, `state_schema`, `egress_hosts`, one entry per command |
| `scripts/<command>.lua` | one script per command |
| `scripts/_shared.lua` | the helpers, inlined into every script at build time (the sandbox has no `require`) |
| `build.py` | emits `built/manifest.json`, the publishable manifest with scripts inlined |
| `tests/` | the three offline suites (§4); `tests/live_smoke.lua` and `tests/live/` are live-only (§7) |
| `docs/ENDPOINTS.md` | the parameter reference, one section per command |
| `docs/coverage.json` | the registry: every pinned v2 operation, the command wrapping it, its issue, its status |
| `docs/upstream/` | pinned snapshots of upstream's spec and reference text — never edited |

## 2. Commands and scripts

- **One command = one manifest entry + one script.** Command names are lowercase words
  separated by single spaces (`generate pixflux`, `balance get`); the manifest test
  enforces the grammar.
- A manifest entry carries `name`, `kind: "action"`, `description`, `parameters` (an
  object keyed by parameter name, each with a `type`, `required` and a description)
  and `script_file`. Section 6 adds one more key, `request`.
- **The script's first line names the command and its upstream route:**
  `-- <command name>: <what it does> (<METHOD> <path>)`, for example
  `-- generate pixflux: text-to-image (POST /v1/create-image-pixflux)`.
  It changes whenever the route does.
- The script defines `function run(ctx)` and returns the standard shape:
  `{success = true, data = …, files = …, meta = {usage = …}}`, or
  `{success = false, error = "<what went wrong>", http_status = <when there was one>}`.
- Order inside `run`: `shared.require_auth(pkg)` first (no token means `success = false`
  and nothing leaves the package), then argument validation with the helpers
  (`shared.int_arg`, `shared.bool_arg`, `shared.check_enum`, `shared.check_size`), and
  only then the HTTP call. A mistake caught client-side costs nothing.
- HTTP goes through the helpers — `shared.post` / `shared.get` for the call,
  `shared.interpret` to turn the result into the standard shape,
  `shared.slow_timeout_s(pkg)` for generation calls. Scripts do not build auth headers
  themselves: `shared.headers(pkg)` adds the token from state, and the token never
  enters a return value or an error string.

## 3. Images and files

- The package filespace is **flat** (kernel rule: slug names, no subdirectories).
  Image inputs are filespace paths, read with `shared.read_image` /
  `shared.read_images` and sent base64-encoded. Outputs are written with
  `shared.write_images` and returned in `files`.
- Names come from `shared.out_base(ctx, prefix, filename, seed, suffix)`: with a
  `filename`, the sanitized name is used and an existing file is overwritten (that is
  the iteration workflow — `hero.png` refined across calls); without one,
  `<prefix>-<stamp>_s<seed>.png`, which never collides. Frames get `_f<n>`.
- The kernel caps one file read at 1 MB (`ctx.fs.read`).

## 4. Offline tests — no token needed

| Suite | Runs with | Covers |
|---|---|---|
| `lua tests/test_shared.lua` | Lua 5.4 | the helpers |
| `lua tests/test_commands.lua` | Lua 5.4 | every command script, against stubbed `ctx.http` and `ctx.fs` (real files in a temp dir) |
| `python3 tests/test_manifest.py` | Python 3 | the manifest, mirroring the kernel's rules: no floats, name grammar, parameter shape, secret typing, egress hosts, scripts present, built output in step with the source |

- Each suite prints `ALL OK`. A pull request's verification block ends with those three
  lines and `python3 build.py && git diff --quiet built/manifest.json`.
- Every new command gets, in `tests/test_commands.lua`: a success case, each client-side
  validation failure (and the assertion that no HTTP left), and one upstream-error case.
  New helpers get unit cases in `tests/test_shared.lua`.
- The suites stub `ctx.http` and `ctx.fs`. Nothing under `tests/` other than
  `tests/live_smoke.lua` and `tests/live/` touches the network.

## 5. Build and docs

- `python3 build.py` emits `built/manifest.json` (helpers inlined into the scripts).
  Source and built output are committed together — the manifest test fails when they
  differ.
- `docs/ENDPOINTS.md` gets one section per command: the route, a parameter table
  (type, required, notes), what `data` holds, and what `files` holds.
- In `docs/coverage.json`, the maintainer flips an operation's rows to `shipped` when
  the pull request wrapping it merges.

## 6. Declared-request commands (`PATCH`)

A script cannot send `PATCH`: the kernel's script-side HTTP surface is `ctx.http.get`,
`post`, `put`, `delete` and `upload`. A `PATCH` is therefore **declared** in the
manifest and performed by the kernel; the script only reads the result. No command
uses this yet — the first arrive with the character-library issue.

The manifest entry carries a `request` object next to `script_file`:

```json
"request": {
  "method": "PATCH",
  "url": "{{state.base_url}}/v2/characters/{{args.character_id}}",
  "headers": {"Authorization": "Bearer {{state.api_token}}"},
  "body": "{\"name\": \"{{args.name}}\"}"
}
```

`timeout_s` is optional (1–300, default 30). `body` is a string.

Placeholders are `{{state.<key>}}` and `{{args.<name>}}`, and nothing else. The rules
below are the kernel's, from `ApiRuntime::Interpolate` in
`src/kernel/api/ApiRuntime.cpp` of the Animus repository:

- A placeholder that names an absent key — an argument the caller did not supply —
  fails the call before any HTTP. **Every argument a template uses is therefore
  required.** Where upstream's body has optional fields, split the command in two
  rather than make an argument optional.
- A string is inserted as it is, **not JSON-escaped**; a number or a boolean is
  inserted as a literal; an array or an object is rejected ("non-scalar value"). So
  the description of a free-text argument forbids double quotes and backslashes, and
  a list arrives as a ready-made JSON string (`tags_json`).
- The URL is used verbatim — no Lua runs first to normalize `base_url` — so the
  `base_url` description must say that it must not end in `/v1`, `/v2` or a slash.
- A credential header must be templated from `state.*` or `args.*`: the package store
  rejects a literal credential in a package file.

The script reads `ctx.request`: `status`, `headers`, `body`, plus `json` when the body
parsed (or `error` when the transport failed), and returns the standard shape.

Tests: `tests/test_manifest.py` checks every declared `request` — `method` is one of
GET / POST / PUT / DELETE / PATCH, `url` starts with `{{state.base_url}}/v2/`, and the
`Authorization` header is exactly `Bearer {{state.api_token}}`. In
`tests/test_commands.lua` a declared-request command is tested by giving the stub a
`ctx.request` (`status`, `json`, `body`).

## 7. Live checks — the reviewer's

- The implementer has no API token and makes no live call. Nothing that needs a token
  goes into tests, issues, pull requests or commit messages.
- For the live checks an issue lists, the implementer ships a runnable harness in the
  pull request. It reads the token from **one environment variable**, never prints or
  logs it, and emits the request shape (key redacted), timings and token counts.
- The reviewer holds the token, runs the harness, and puts the transcript in the pull
  request. **The merge waits until that transcript is in the PR description.**
- Each issue's "Live checks" names its calls and what the pinned spec says they cost.
  For anything paid the reviewer reads `balance get` before and after and records the
  difference on the pull request.

## 8. Pull requests

- One issue, one pull request, against `main`.
- The description carries: what changed (files), the three `ALL OK` lines and the
  build check, the offline evidence, every ambiguity in the spec that the work met and
  how it was resolved — or the question posted on the issue — and, once run, the
  reviewer's live transcript.
- `docs/coverage.json` rows and the package `version` are the maintainer's: rows flip
  to `shipped` at merge, the version is bumped at release, not in a work pull request.
- No secrets anywhere. The pinned files under `docs/upstream/` are never edited in a
  work pull request: a later snapshot gets its own dated files and its own issue.

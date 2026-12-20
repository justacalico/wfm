# WFM - Web Film Manager

[![pipeline](https://gitlab.com/HttpAnimations/wfm/badges/main/pipeline.svg)](https://gitlab.com/HttpAnimations/wfm/-/pipelines)
[![release](https://gitlab.com/HttpAnimations/wfm/-/badges/release.svg)](https://gitlab.com/HttpAnimations/wfm/-/releases)
[![license](https://img.shields.io/badge/license-AGPL--3.0-blue.svg)](LICENSE)
[![pages](https://img.shields.io/badge/site-gitlab.io-orange.svg)](https://httpanimations.gitlab.io/wfm/)

Self-hosted media project manager built for a school film program. Students
upload footage, write scripts in [ScriptCraft](https://github.com/NoJuanNobody/scriptcraft),
plan storyboards in [DeckCraft](https://github.com/storytold/deckcraft), edit in
the browser with [FilmCraft](https://github.com/storytold/filmcraft), and queue
renders on the server.

- **Site:** https://httpanimations.gitlab.io/wfm/ (app at [/app/](https://httpanimations.gitlab.io/wfm/app/))
- **Releases:** https://gitlab.com/HttpAnimations/wfm/-/releases
- **Mirror:** https://github.com/justacalico/wfm

| Home | Projects | Files |
|---|---|---|
| ![home](test/goldens/dark/home.png) | ![projects](test/goldens/dark/projects.png) | ![files](test/goldens/dark/project_files.png) |

## Quick start (Docker)

Prebuilt images live in GitLab's container registry (built on every push to
`main` and every release tag). One container, one volume:

```sh
docker run -d --name wfm -p 8080:8080 -v wfm-data:/data \
  registry.gitlab.com/httpanimations/wfm:latest
```

Open http://localhost:8080 and create the owner account. Everything (SQLite
database and media files) persists in the `wfm-data` volume.

Or with compose: grab [`deploy/docker-compose.yaml`](deploy/docker-compose.yaml)
and run `docker compose up -d` next to it. To update later:

```sh
docker compose pull && docker compose up -d
```

### TrueNAS SCALE

Apps > Discover Apps > Custom App:

- Image repository: `registry.gitlab.com/httpanimations/wfm`, tag `latest`
- Port forwarding: container `8080` to a host port you like
- Storage: a host path (dataset) mounted at `/data`

Everything works out of the box with those three settings. To update, edit
the app and repull `latest`, or pin a version tag such as `v0.3.0`.

### Build from source

The root `docker-compose.yml` builds the whole stack locally (RustFS plus a
from-source WFM image, about 40 minutes the first time):

```sh
cp .env.example .env   # set real secrets
docker compose up --build
```

## Quick start (dev)

```sh
./scripts/build-web.sh                 # builds the Flutter app into server/web/app
cd server && cargo run -- dev          # sample school on http://127.0.0.1:8080
cd server && cargo run -- dev --none   # empty database, create the owner yourself
```

`cargo run -- dev` does not read a `.env`. It keeps a SQLite database and local
media in `server/wfm-dev/`, and fills that database with a small film class the
first time it starts. The login names and the shared password are printed in
the terminal. The data stays on the next run. Delete `wfm-dev/` to build the
sample school again.

`--none` (or `-none`) uses `server/wfm-dev-none/` and leaves the database empty, so setup
and new features can be tried without the sample accounts. `cargo dev` and
`cargo dev-none` from `server/` are the same two commands.

`cd server && cargo run` is still the plain server: SQLite in `wfm-data/`,
no sample data.

The app is at `/app/`; the craft bridges live at `/filmcraft/wfm.html`,
`/scriptcraft/wfm.html` and `/deckcraft/wfm.html`, all taking `?project=<id>`.

## Configuration

Everything is a flag or env var (`wfm --help`):

- `WFM_DB` - `sqlite:<path>` (default) or `postgres://...` (release builds and
  the Docker image include postgres; source builds need `--features postgres`)
- `WFM_MEDIA` - `s3` or `local`; S3 settings via `WFM_S3_*`. Any S3-compatible
  store works: RustFS, MinIO, AWS, Backblaze
- `WFM_FFMPEG` / `WFM_FFPROBE` - binary paths
- `WFM_FILMCRAFT_CLI` - the patched filmcraft-cli for renders and inspect.
  A bare name resolves next to the wfm binary, never PATH, so an official
  FilmCraft install's binary cannot be picked up by accident. The server
  warns at startup when the binary is missing or reports another version.
- `WFM_WEB_DIR` / `WFM_FILMCRAFT_DIR` / `WFM_SCRIPTCRAFT_DIR` /
  `WFM_DECKCRAFT_DIR` - serve frontends from disk instead of embedded
- `WFM_MAX_UPLOAD_MB` - largest single upload request or chunk. Files can be
  larger because the app uploads them in chunks; use account quotas for total
  storage limits.
- `WFM_SESSION_DAYS`, `WFM_LOCK_TTL`, `WFM_SECURE_COOKIES`
- `WFM_TRUSTED_PROXIES` - comma-separated proxy IPs/CIDRs. Off by default; when
  set, `X-Forwarded-For` is only honored from those addresses. Owners can
  change it later under Settings > Server, and first-time setup offers it too.
- `WFM_YOUTUBE_CLIENT_ID` / `WFM_YOUTUBE_CLIENT_SECRET` - enable account-linked
  YouTube uploads. `WFM_YOUTUBE_REDIRECT_URI` and `WFM_YOUTUBE_TOKEN_KEY` are
  optional.

### YouTube uploads

Users can connect their own YouTube account under Settings and upload finished
renders from the render queue. To enable it:

1. Create a Google Cloud project and enable the YouTube Data API v3.
2. Configure the OAuth consent screen with the YouTube upload and read-only
   scopes. While the consent screen is in testing mode, add each Google account
   that should connect as a test user. Then create a web OAuth client.
3. Add an authorized redirect URI such as
   `https://wfm.example.com/api/youtube/callback`. For a local test server use
   `http://localhost:8080/api/youtube/callback`.
4. Set `WFM_YOUTUBE_CLIENT_ID` and `WFM_YOUTUBE_CLIENT_SECRET`, then restart
   WFM. Set `WFM_YOUTUBE_REDIRECT_URI` to the exact public callback URI when
   the server is behind a proxy or the host cannot be inferred correctly.
5. Set `WFM_YOUTUBE_TOKEN_KEY` to a long random value to encrypt stored tokens.
   If it is unset, the OAuth client secret is used as the encryption secret.

WFM requests upload access plus read-only access. The read-only scope is used
to show the channel name and processing state. Tokens are encrypted in the
database and are never sent back to the browser after the OAuth callback.
YouTube's default upload quota is limited per project each day, so quota
failures are shown to the user and usually mean trying again later.

### Databases

SQLite by default; point `WFM_DB` at a postgres URL to use postgres instead.

### Media storage

`WFM_MEDIA=s3` talks S3 to any compatible service (RustFS is the default in
compose). `WFM_MEDIA=local` keeps files under `WFM_MEDIA_PATH`. Because both the
database and the media are external, a reinstall only needs the DB dump and the
bucket contents.

Multiple storage nodes run behind the same interface via `WFM_MEDIA_NODES` (or
repeated `--media-node`), a JSON array where each entry is a `local` or `s3`
backend:

```sh
WFM_MEDIA_NODES='[
  {"name":"fast","kind":"local","path":"/mnt/ssd/media"},
  {"name":"nas","kind":"local","path":"/mnt/truenas/media"},
  {"name":"archive","kind":"s3","s3_endpoint":"https://s3.example.com",
   "s3_region":"us-east-1","s3_bucket":"wfm",
   "s3_access":"...","s3_secret":"..."}
]'
WFM_MEDIA_MODE=spread    # or "replicate"
```

`spread` (default) writes each upload to the node with the most free space and
reads fall through every node. `replicate` writes to the first node and copies
to all the rest, so losing one node loses nothing. Each node's usage shows as
its own pool under Manage > Storage, and admins can run Resync there to copy
objects a replica is missing.

Project files are logical references to content-addressed objects. Identical
bytes are stored once as `cas/sha256/<first-two>/<rest>` even when several
users or projects reference them. Copies, project duplication, templates,
moves, and render exports copy or replace those references rather than copying
media bytes. Physical bytes are reclaimed only after every logical reference
has been removed.

User quotas still count logical file sizes. Deduplication lowers the server's
physical storage use, but it does not give a user extra logical quota.

The instant pre-upload check is deliberately owner-scoped. After an upload the
bytes can deduplicate globally because the uploader already sent them, but a
no-transfer hit is only allowed when the requesting user already owns a
logical reference to the same hash and size. This avoids turning the endpoint
into an oracle for other users' content. The check is authenticated, rate
limited, validates the stored bytes for the requested file type, and otherwise
falls back to the normal upload path.

Owners should turn on the storage gate under Settings > Server: uploads and
renders are refused once a pool's free space drops below a percentage or an
absolute GB threshold, which keeps a shared bucket or a small disk from being
silently filled. Object stores report no capacity, so the percentage mode
needs a notional pool quota entered next to it (or use the GB mode against
local pools).

### Render nodes

A built-in node for the server machine is listed under Manage > Render nodes.
It runs inside the server without an API key and is disabled by default; enable
it there to render on the same machine. To render on another machine, create a
render API key there and run:

```sh
WFM_WORKER_TOKEN=<token> wfm --worker http://<wfm-host>:8080 <name>
```

(Passing the token positionally still works — `wfm --worker <url> <token> <name>` —
but puts it in `ps` output and shell history.)

Remote nodes poll for jobs, download inputs, run FilmCraft, and upload the export.

## Roles

`student` < `mod` < `teacher` < `admin` < `owner`. Each account belongs to the
tree of whoever created it; managers only see their own subtree. The first
account created at `/api/setup` is the owner.

## Craft apps

Three editors come built in:

- **FilmCraft** - timeline video editor
- **ScriptCraft** - Fountain screenwriting
- **DeckCraft** - storyboards and slide decks

## Mobile apps

Android and iOS builds ship the WFM UI only; the craft editors stay on web
and desktop. Android APKs are signed and attached to each release. iOS is
distributed unsigned through an AltStore source:

https://gitlab.com/HttpAnimations/wfm/-/raw/main/repos/altstore.json

## License

AGPL-3.0

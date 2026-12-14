# Workflow

## Setup

You need [Bun](https://bun.sh), and for the backend Ruby 3.4 with Bundler, plus Podman or Docker for PostgreSQL. Tauri builds need Rust and the platform SDKs listed at https://v2.tauri.app/start/prerequisites/.

```sh
bun install                      # root scripts (concurrently)
bun install --cwd apps/frontend
bun run db:up                    # PostgreSQL from docker-compose.yaml (podman-compose)
bun run dev                      # db + API + local preview
bun run dev:desktop              # API + Tauri desktop
bun run dev:android              # API + Tauri Android
```

The `dev*` scripts also start `apps/backend` (`bundle exec puma -C config/puma.rb`). Until that exists, run the frontend preview alone:

```sh
bun --cwd apps/frontend dev      # http://localhost:1420
```

The app calls `http://localhost:3000/api`. To point it elsewhere, set `VITE_API_URL` in `apps/frontend/.env`.

## Branches

- `main` is always runnable. Never commit straight to it; open a pull request.
- Use one branch per piece of work, named `feat/...`, `fix/...`, `docs/...` or `chore/...`.
- To try another visual direction from `docs/design-directions.md`, branch from the current student app and keep the try on its own branch until it wins.

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/) with the app as the scope:

```
feat(frontend): Pengajuanmu list for students
fix(backend): refuse check-in after E+10
feat(db): attendance corrections log
docs: backend guide and API requests
```

Keep each commit to one logical change that still builds. Write commit bodies in English. Write UI copy in Bahasa Indonesia: sentence case, no exclamation marks, and short strings without a trailing period.

## Checks before a pull request

Frontend:

```sh
cd apps/frontend
bun run check        # svelte-check, must report 0 errors
bun test             # unit tests (src/lib/*.test.ts)
```

Backend, once it exists:

```sh
cd apps/backend
for f in test/*_test.rb; do ruby "$f" || exit 1; done
```

Also:
- Click through every screen your change touches, in light and dark, at phone width (390px) and on desktop (1440px). Make sure nothing scrolls sideways at 360px.
- When an endpoint changes, update the matching request in `docs/bruno/API yaaa` in the same pull request. The frontend types in `src/lib/api.ts`, `teacher.ts` and `admin.ts` must match it.
- When a screen changes, check it against `DESIGN.md`. A change to the system itself goes into `DESIGN.md` in the same pull request.

## Pull requests

- Write a title in commit style, then explain what changed and why, and how you checked it (commands and screens). List anything you could not check.
- One approval from the other teammate, then merge with a merge commit or a squash.

## CI and releases

**Frontend** (`.github/workflows/frontend.yml`). On pull requests and pushes that touch `apps/frontend/**`, it runs `bun run check` and `bun test`. It then builds `apps/frontend/Dockerfile`, a local preview image served by nginx with SPA fallback. The shipped app is the Tauri desktop/mobile build.

- **Where it goes.** The image is pushed to GHCR as `ghcr.io/<owner>/yaaa-frontend` from `main` and from `v*` tags. Pull requests build it without pushing.
- **API URL.** The URL is baked in at build time. Set the repository variable `VITE_API_URL` (Settings, then Secrets and variables, then Actions, then Variables); the default is `http://localhost:3000/api`.

Build and run it locally:

```sh
docker build -t yaaa-frontend --build-arg VITE_API_URL=http://localhost:3000/api apps/frontend
docker run --rm -p 8080:80 yaaa-frontend
```

**Backend.** There is no backend workflow yet. When the backend grows past the starter, add `.github/workflows/backend.yml` with two jobs:
- **test**: on pull requests and pushes that touch `apps/backend/**`, set up Ruby 3.4 and run every `test/*_test.rb`.
- **image**: after the tests pass, build `apps/backend/Dockerfile` and push it to GHCR as `ghcr.io/<owner>/yaaa-backend`. Push only from `main` and from `v*` tags; on pull requests, build without pushing.

The earlier version of that workflow is in git history: `git show d90e497:.github/workflows/backend.yml`.

On Windows, `Gemfile.lock` can get CRLF line endings, and frozen Bundler in Docker then fails. Strip the CRs in the Dockerfile (`sed -i 's/\r$//' Gemfile.lock`), or add `*.lock text eol=lf` to `.gitattributes`.

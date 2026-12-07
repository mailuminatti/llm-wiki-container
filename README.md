# llm-wiki-container

Container image for [nashsu/llm_wiki](https://github.com/nashsu/llm_wiki) 0.6.13 with a headless Xvfb runtime and GHCR publishing.

LLM Wiki is a Tauri (WebKitGTK) desktop app: it has no official Dockerfile and no documented headless mode. This image takes the upstream Linux `.deb` release artifact, extracts it, and runs the GUI binary against a virtual X display (`Xvfb :99`) so the app's built-in HTTP API is reachable through a published port. No source build, no patching — the upstream binary plus the libraries it needs.

```bash
docker pull ghcr.io/mailuminatti/llm-wiki-container:latest
```

> **amd64 only.** The bundled upstream artifact is `LLM.Wiki_<version>_amd64.deb`, so the image is built and published for `linux/amd64` only. It will not run on ARM hosts (including Apple Silicon without emulation).

## Quick start

```bash
docker run -d --name llm-wiki \
  -p 19828:19828 \
  -e LLM_WIKI_API_TOKEN="$(openssl rand -hex 32)" \
  -e LLM_WIKI_BIND_HOST=0.0.0.0 \
  -v llm-wiki-data:/data \
  ghcr.io/mailuminatti/llm-wiki-container:latest
```

Or with the bundled [docker-compose.yml](docker-compose.yml):

```bash
export LLM_WIKI_API_TOKEN="$(openssl rand -hex 32)"
docker compose up -d
```

The token is interpolated from your environment — never hardcode it in a committed file.

Verify:

```bash
curl -fsS http://localhost:19828/api/v1/health
docker logs -f llm-wiki      # Xvfb + app stdout/stderr
```

Xvfb starts in the background and the app takes a few seconds to bind the port; the image's `HEALTHCHECK` reports `healthy` once the API answers (60s start period).

## Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `LLM_WIKI_BIND_HOST` | `0.0.0.0` (baked in) | Bind address of the HTTP API. Keep `0.0.0.0` so the published port is reachable. |
| `LLM_WIKI_API_TOKEN` | unset | Bearer token for the API. Read directly from the environment and takes precedence over the token stored in `app-state.json`. Strongly recommended — without it the API is unauthenticated. |
| `DISPLAY` | `:99` (baked in) | X display used by the app; served by the Xvfb instance started in `CMD`. |

Also set for headless stability inside the image: `GDK_BACKEND=x11`, `LIBGL_ALWAYS_SOFTWARE=1`, `WEBKIT_DISABLE_COMPOSITING_MODE=1`, `WEBKIT_DISABLE_DMABUF_RENDERER=1`, `WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1`.

## Volume

`/data` holds everything persistent. The app data directory is `$HOME/.local/share/com.llmwiki.app` (`HOME=/data` in the image) and contains app state, the SQLite database and indexes. Mount a named volume or bind mount at `/data`, otherwise all state disappears with the container:

```bash
-v llm-wiki-data:/data          # named volume
-v /srv/llm-wiki:/data          # bind mount
```

## Health endpoint

`GET http://<host>:19828/api/v1/health` — returns `200` when the API is up. If `LLM_WIKI_API_TOKEN` is set, requests carry `Authorization: Bearer $LLM_WIKI_API_TOKEN`; the image's healthcheck accepts either response.

## Tags

| Tag | Meaning |
| --- | --- |
| `0.6.13` | pinned upstream LLM Wiki release |
| `latest` | most recent build from `main` |
| `sha-<short>` | every build, immutable per commit |

Pin a digest for reproducible deployments:

```bash
docker pull ghcr.io/mailuminatti/llm-wiki-container@sha256:<digest>
```

## How the image is built

- [Dockerfile](Dockerfile) — `ubuntu:24.04`, installs the WebKitGTK/GTK runtime packages plus `xvfb`, `ADD`s `https://github.com/nashsu/llm_wiki/releases/download/v${LLM_WIKI_VERSION}/LLM.Wiki_${LLM_WIKI_VERSION}_amd64.deb`, extracts it with `dpkg-deb -x`, then runs `/usr/bin/llm-wiki` under Xvfb. Version comes from `ARG LLM_WIKI_VERSION=0.6.13`.
- [.github/workflows/build.yml](.github/workflows/build.yml) — runs on push to `main`, on `v*` tags and on `workflow_dispatch`. Buildx builds `linux/amd64`, pushes to `ghcr.io/mailuminatti/llm-wiki-container` authenticated with `GITHUB_TOKEN` (`packages: write`), tags come from `docker/metadata-action`, and a smoke test then runs the pushed image and waits for it to report `healthy`.

Build locally:

```bash
docker build --build-arg LLM_WIKI_VERSION=0.6.13 -t llm-wiki-container:local .
```

`xvfb-run` is deliberately not used: it hangs in this image without the `xauth` package, so Xvfb is started directly by `CMD`.

## Caveats

- It is a GUI app in a container: it draws into a virtual display nobody watches. Only the HTTP API is usable — there is no VNC.
- The `.deb` is fetched from GitHub releases at build time, so builds need egress to `github.com`.
- Upstream project: <https://github.com/nashsu/llm_wiki>. Bugs in the app belong there; this repo only packages it.

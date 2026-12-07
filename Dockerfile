# LLM Wiki (https://github.com/nashsu/llm_wiki) in a container.
#
# LLM Wiki is a Tauri desktop application: it ships no official Dockerfile and
# has no documented headless mode. This image therefore uses the upstream Linux
# `.deb` release artifact (no source build), extracts it, and runs the GUI binary
# against a virtual X display (Xvfb) so the app's HTTP API is reachable from
# outside the container.
#
# NOTE: amd64-only. The only upstream Linux artifact is
# `LLM.Wiki_<version>_amd64.deb`, so this image is built and published for
# linux/amd64 only.
FROM ubuntu:24.04

ARG LLM_WIKI_VERSION=0.6.13

ENV DEBIAN_FRONTEND=noninteractive \
    HOME=/data \
    DISPLAY=:99 \
    LLM_WIKI_BIND_HOST=0.0.0.0 \
    GDK_BACKEND=x11 \
    LIBGL_ALWAYS_SOFTWARE=1 \
    WEBKIT_DISABLE_COMPOSITING_MODE=1 \
    WEBKIT_DISABLE_DMABUF_RENDERER=1 \
    WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1

# Runtime dependencies of the Tauri/WebKitGTK binary, plus what's needed to host
# a virtual display and to probe the API from the healthcheck.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        dbus \
        libasound2t64 \
        libayatana-appindicator3-1 \
        libegl1 \
        libgl1 \
        libgtk-3-0 \
        libjavascriptcoregtk-4.1-0 \
        libnss3 \
        librsvg2-2 \
        libsoup-3.0-0 \
        libssl3t64 \
        libwebkit2gtk-4.1-0 \
        libxdo3 \
        x11-utils \
        xvfb \
 && rm -rf /var/lib/apt/lists/*

# Upstream prebuilt release artifact: extracts /usr/bin/llm-wiki and the bundled
# resources under "/usr/lib/LLM Wiki".
ADD https://github.com/nashsu/llm_wiki/releases/download/v${LLM_WIKI_VERSION}/LLM.Wiki_${LLM_WIKI_VERSION}_amd64.deb /tmp/llm-wiki.deb

RUN dpkg-deb -x /tmp/llm-wiki.deb / \
 && rm -f /tmp/llm-wiki.deb \
 && test -x /usr/bin/llm-wiki \
 && test -d "/usr/lib/LLM Wiki" \
 && mkdir -p /data

WORKDIR /data

# $HOME/.local/share/com.llmwiki.app (app state, SQLite db, indexes) lives here.
VOLUME ["/data"]

EXPOSE 19828

# /api/v1/health answers 200 without a token and 401 when LLM_WIKI_API_TOKEN is
# set, so a successful response with either form means the API is serving.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS -o /dev/null http://127.0.0.1:19828/api/v1/health \
     || curl -fsS -o /dev/null -H "Authorization: Bearer ${LLM_WIKI_API_TOKEN}" http://127.0.0.1:19828/api/v1/health

# Xvfb is started directly (`xvfb-run` hangs here without the xauth package).
# The display must exist before the Tauri binary starts, hence the 1s settle.
CMD ["sh", "-lc", "Xvfb :99 -screen 0 1280x800x24 -ac >/tmp/xvfb.log 2>&1 & sleep 1; export DISPLAY=:99; exec /usr/bin/llm-wiki"]

# This file is based on these images:
#
#   - https://hub.docker.com/r/hexpm/elixir/tags - for the builder image
#     E.g.: docker.io/hexpm/elixir:1.20.3-erlang-28.3.3-debian-trixie-20260824-slim
#   - https://hub.docker.com/_/debian/tags?name=trixie-20260824-slim - for the runner image
#     E.g.: docker.io/debian:trixie-20260824-slim
#
# Find builder and runner images on Docker Hub or on Hex's Build Server (Bob).
# We recommend using Bob's Web UI to find recent tags:
#
#   - https://bob.hex.pm/docker?repo=hexpm/elixir&os=debian&sort=elixir_version,erlang_version,os_version
#
# We suggest using the same Debian version for both the builder and runner images.
#
# We suggest Debian/Ubuntu instead of Alpine to avoid production compatibility issues
# (such as DNS resolution failures, and dynamically linked NIFs/precompiled binaries).
#
# For finding packages in Debian, search on https://packages.debian.org/.

ARG ELIXIR_VERSION=1.20.3
ARG OTP_VERSION=28.3.3
ARG DEBIAN_VERSION=trixie-20260824-slim

ARG BUILDER_IMAGE="docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="docker.io/debian:${DEBIAN_VERSION}"
# Debian trixie ships FFmpeg 7.1; playback needs >= 8 so `-re` catches up gently after SIGSTOP.
# jellyfin-ffmpeg adds the VAAPI, QSV (amd64) and Rockchip MPP (arm64) hardware encoders.
ARG JELLYFIN_FFMPEG_URL="https://github.com/jellyfin/jellyfin-ffmpeg/releases/download/v8.1.3-2/jellyfin-ffmpeg8_8.1.3-2-trixie"

FROM scratch AS ffmpeg-amd64
ARG JELLYFIN_FFMPEG_URL
ADD --checksum=sha256:82bd7422530740af738891c54b548eadf9bb572ff875976eddbe231e6f02482b \
  ${JELLYFIN_FFMPEG_URL}_amd64.deb /jellyfin-ffmpeg.deb

FROM scratch AS ffmpeg-arm64
ARG JELLYFIN_FFMPEG_URL
ADD --checksum=sha256:21e7f67d3fe70b4c757f8c5064f1317e2580a08b3b84460b7a79af0a99c1095f \
  ${JELLYFIN_FFMPEG_URL}_arm64.deb /jellyfin-ffmpeg.deb

FROM ffmpeg-${TARGETARCH} AS ffmpeg

FROM ${BUILDER_IMAGE} AS builder

# install build dependencies
RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git \
  && rm -rf /var/lib/apt/lists/*

# prepare build dir
WORKDIR /app

# install hex + rebar
RUN mix local.hex --force \
  && mix local.rebar --force

# set build ENV
ENV MIX_ENV="prod"

# Private LAN/Tailscale deployments opt in to HTTP at build time.
ARG BOLOGNESA_LAN_HTTP=false
ENV BOLOGNESA_LAN_HTTP=${BOLOGNESA_LAN_HTTP}

# install mix dependencies
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# copy compile-time config files before we compile dependencies
# to ensure any relevant config change will trigger the dependencies
# to be re-compiled.
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

RUN mix assets.setup

COPY priv priv

COPY lib lib

# Compile the release
RUN mix compile

COPY assets assets

# compile assets
RUN mix assets.deploy

# Changes to config/runtime.exs don't require recompiling the code
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

# start a new build stage so that the final image will only contain
# the compiled release and other runtime necessities
FROM ${RUNNER_IMAGE} AS runtime

# apt resolves the .deb's Debian dependencies (libx264, libva runtime pieces and others).
RUN --mount=type=bind,from=ffmpeg,source=/jellyfin-ffmpeg.deb,target=/tmp/jellyfin-ffmpeg.deb \
  apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
    /tmp/jellyfin-ffmpeg.deb \
  && rm -rf /var/lib/apt/lists/* \
  && ln -s /usr/lib/jellyfin-ffmpeg/ffmpeg /usr/lib/jellyfin-ffmpeg/ffprobe /usr/local/bin/

FROM runtime AS final

# Set the locale
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
  && locale-gen

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR "/app"
RUN chown nobody /app

# set runner ENV
ENV MIX_ENV="prod"

# Only copy the final release from the build stage
COPY --from=builder --chown=nobody:root /app/_build/${MIX_ENV}/rel/bolognesa ./

USER nobody

# If using an environment that doesn't automatically reap zombie processes, it is
# advised to add an init process such as tini via `apt-get install`
# above and adding an entrypoint. See https://github.com/krallin/tini for details
# ENTRYPOINT ["/tini", "--"]

CMD ["/app/bin/server"]

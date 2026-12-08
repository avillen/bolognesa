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
# FFmpeg is built from jellyfin-ffmpeg's source (tag v8.1.3-2), whose patches add h264_rkmpp,
# with only the external libraries Bolognesa needs and no nonfree components.
ARG JELLYFIN_FFMPEG_COMMIT=7250de8375a4959ac1c25c139ce9789fdac199fb
# Rockchip MPP and RGA at the commits jellyfin-ffmpeg v8.1.3-2 builds with.
ARG RKMPP_COMMIT=848b885f95587994a53216e435f650041a894e31
ARG RKRGA_COMMIT=1d330cc28551943bed3380261a5a9c6fbd58ff53

FROM ${RUNNER_IMAGE} AS ffmpeg-source
ARG JELLYFIN_FFMPEG_COMMIT
RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential pkg-config nasm patch \
    libx264-dev libva-dev libdrm-dev zlib1g-dev \
  && rm -rf /var/lib/apt/lists/*
ADD --checksum=sha256:7367430190d99cd756470e24d9cb5f64e1f60977d226c3cbcf41c79151e20ab9 \
  https://github.com/jellyfin/jellyfin-ffmpeg/archive/${JELLYFIN_FFMPEG_COMMIT}.tar.gz /src/ffmpeg.tar.gz
# Skipping 0026 keeps libfdk_aac behind FFmpeg's nonfree guard.
RUN mkdir /src/ffmpeg && tar -xzf /src/ffmpeg.tar.gz -C /src/ffmpeg --strip-components=1 \
  && cd /src/ffmpeg \
  && grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' -e '0026-remove-fdk-aac-from-nonfree' debian/patches/series \
    | while read -r name; do patch -p1 -s < "debian/patches/$name" || exit 1; done

FROM ffmpeg-source AS ffmpeg-amd64
RUN apt-get update \
  && apt-get install -y --no-install-recommends libvpl-dev \
  && rm -rf /var/lib/apt/lists/*
ENV FFMPEG_ARCH_FLAGS="--enable-libvpl"

FROM ffmpeg-source AS ffmpeg-arm64
ARG RKMPP_COMMIT
ARG RKRGA_COMMIT
RUN apt-get update \
  && apt-get install -y --no-install-recommends cmake meson ninja-build \
  && rm -rf /var/lib/apt/lists/*
ADD --checksum=sha256:d5355f9962c0a610c0d02725d60118b0a64a43216818bb5e4f85c84db42b2138 \
  https://github.com/nyanmisaka/rk-mirrors/archive/${RKMPP_COMMIT}.tar.gz /src/rkmpp.tar.gz
ADD --checksum=sha256:30bd712507fcc6be075cd4aaa2622d46fde203fa6f3418b85d0fc1e2136b8ec4 \
  https://github.com/nyanmisaka/rk-mirrors/archive/${RKRGA_COMMIT}.tar.gz /src/rkrga.tar.gz
# Static, as jellyfin-ffmpeg links them, so the runtime needs no Rockchip libraries.
RUN mkdir /src/rkmpp && tar -xzf /src/rkmpp.tar.gz -C /src/rkmpp --strip-components=1 \
  && cmake -S /src/rkmpp -B /src/rkmpp/build -GNinja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/opt/ffbuild -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_TEST=OFF -DBUILD_SHARED_LIBS=OFF \
  && ninja -C /src/rkmpp/build install \
  && sed -i "s/^Libs: .*/& -lstdc++/" /opt/ffbuild/lib/pkgconfig/rockchip_mpp.pc \
  && mkdir /src/rkrga && tar -xzf /src/rkrga.tar.gz -C /src/rkrga --strip-components=1 \
  && sed -i 's/shared_library/library/g' /src/rkrga/meson.build \
  && meson setup /src/rkrga/build /src/rkrga --prefix=/opt/ffbuild --libdir=lib --buildtype=release \
    --default-library=static -Dcpp_args=-fpermissive -Dlibdrm=false -Dlibrga_demo=false \
  && ninja -C /src/rkrga/build install \
  && sed -i "s/^Libs: .*/& -lstdc++ -lm/" /opt/ffbuild/lib/pkgconfig/librga.pc
ENV PKG_CONFIG_PATH=/opt/ffbuild/lib/pkgconfig
ENV FFMPEG_ARCH_FLAGS="--enable-rkmpp --enable-rkrga --pkg-config-flags=--static"

# Native components stay as upstream builds them (ffprobe and playback read any library
# file); --disable-autodetect keeps every external library explicit.
FROM ffmpeg-${TARGETARCH} AS ffmpeg
RUN cd /src/ffmpeg \
  && ./configure --prefix=/opt/ffmpeg --disable-autodetect --disable-doc --disable-ffplay --disable-debug \
    --enable-gpl --enable-version3 --enable-pthreads --enable-zlib --enable-libx264 \
    --enable-libdrm --enable-vaapi ${FFMPEG_ARCH_FLAGS} \
    || { tail -n 40 ffbuild/config.log; exit 1; } \
  && make -j"$(nproc)" \
  && make install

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

ARG TARGETARCH
# Shared libraries the FFmpeg build links, plus Intel's VAAPI/QSV runtime on amd64.
RUN apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
    libx264-164 libva2 libva-drm2 libdrm2 zlib1g \
    $(if [ "$TARGETARCH" = amd64 ]; then echo libvpl2 libmfx-gen1.2 intel-media-va-driver; fi) \
  && rm -rf /var/lib/apt/lists/*
COPY --from=ffmpeg /opt/ffmpeg/bin/ffmpeg /opt/ffmpeg/bin/ffprobe /usr/local/bin/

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

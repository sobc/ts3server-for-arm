# --- Stage 1: Build & Prep ---
FROM debian:trixie AS ts3server-prep

ARG DEBIAN_FRONTEND=noninteractive

# Add amd64 architecture and install all dependencies in a single layer
RUN dpkg --add-architecture amd64 && \
    apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    cmake \
    build-essential \
    git \
    python3 \
    libmariadb-dev:amd64 \
    libssl-dev:amd64 \
    libzstd-dev:amd64 \
    lbzip2 \
    ninja-build \
    && rm -rf /var/lib/apt/lists/*

ARG BOX64_VERSION=0.4.4

# Clone, build and package box64
RUN set -eux; \
    cd /tmp && \
    git clone --depth=1 --branch v${BOX64_VERSION} https://github.com/ptitSeb/box64.git && \
    cd box64 && \
    # We don't need a postinst script for box64, especially no systemd-binfmt restart
    : > postinst && \
    cmake -B build -DARM_DYNAREC=ON -DCMAKE_BUILD_TYPE=Release -G Ninja && \
    cmake --build build --target package -- -j$(nproc) && \
    mv build/box64-*.deb /tmp/box64.deb

# Gather required x86_64 runtime libraries (and create legacy symlink)
RUN set -eux; \
    mkdir -p /tmp/x64-libs; \
    cp -L /usr/lib/x86_64-linux-gnu/libmariadb.so.3 /tmp/x64-libs/libmariadb.so.3; \
    ln -s libmariadb.so.3 /tmp/x64-libs/libmariadb.so.2; \
    cp -L /usr/lib/x86_64-linux-gnu/libssl.so.3 /tmp/x64-libs/libssl.so.3; \
    cp -L /usr/lib/x86_64-linux-gnu/libzstd.so.1 /tmp/x64-libs/libzstd.so.1; \
    cp -L /usr/lib/x86_64-linux-gnu/libcrypto.so.3 /tmp/x64-libs/libcrypto.so.3

ARG TEAMSPEAK_VERSION=3.13.9
ARG TEAMSPEAK_URL=https://files.teamspeak-services.com/releases/server/${TEAMSPEAK_VERSION}/teamspeak3-server_linux_amd64-${TEAMSPEAK_VERSION}.tar.bz2

# Download and extract TeamSpeak
RUN set -eux; \
    mkdir -p /tmp/ts3server; \
    curl -fsSL "${TEAMSPEAK_URL}" -o /tmp/server.tar.bz2; \
    tar -xf /tmp/server.tar.bz2 --strip-components=1 -C /tmp/ts3server; \
    rm /tmp/server.tar.bz2

# --- Stage 2: Final Image ---
FROM debian:trixie-slim

ARG DEBIAN_FRONTEND=noninteractive

# Create TS3 user and directories (independent of build artifacts for better caching)
RUN set -eux; \
    groupadd -g 9987 ts3server; \
    useradd -u 9987 -d /var/ts3server -g ts3server ts3server; \
    install -d -o ts3server -g ts3server -m 775 /var/ts3server /var/run/ts3server /opt/ts3server

# Install system packages and box64 (via bind mount so the .deb is never stored in a layer)
RUN --mount=type=bind,from=ts3server-prep,source=/tmp/box64.deb,target=/tmp/box64.deb \
    apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    libssl3 \
    locales \
    /tmp/box64.deb \
    && rm -rf /var/lib/apt/lists/*

# Generate locales
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && \
    locale-gen

ENV LANG=en_US.UTF-8 \
    LANGUAGE=en_US:en \
    LC_ALL=en_US.UTF-8

# Copy only required x86_64 libraries (including libmariadb.so.2 symlink)
COPY --from=ts3server-prep /tmp/x64-libs/ /usr/lib/x86_64-linux-gnu/

# Copy extracted TeamSpeak server from build stage
COPY --from=ts3server-prep --chown=ts3server:ts3server /tmp/ts3server/ /opt/ts3server/

ENV PATH="${PATH}:/opt/ts3server" \
    BOX64_EMULATED_LIBS=libmariadb.so.2:libcrypto.so.3:libzstd.so.1:libssl.so.3

USER ts3server:ts3server

VOLUME /var/ts3server/
WORKDIR /var/ts3server/

EXPOSE 9987/udp 10011 30033 

COPY --chown=ts3server:ts3server --chmod=755 entrypoint.sh /opt/ts3server/entrypoint.sh

ENTRYPOINT [ "entrypoint.sh" ]
CMD [ "ts3server" ]

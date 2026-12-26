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

# Gather required x86_64 libraries into a single directory (preserving symlinks)
RUN mkdir -p /tmp/x64-libs && \
    cp -d /usr/lib/x86_64-linux-gnu/libmariadb.so* /tmp/x64-libs/ && \
    cp -d /usr/lib/x86_64-linux-gnu/libssl.so* /tmp/x64-libs/ && \
    cp -d /usr/lib/x86_64-linux-gnu/libzstd.so* /tmp/x64-libs/ && \
    cp -d /usr/lib/x86_64-linux-gnu/libcrypto.so* /tmp/x64-libs/

# --- Stage 2: Final Image ---
FROM debian:trixie-slim

# Prepare the target directory for x86_64 libraries
RUN mkdir -p /usr/lib/x86_64-linux-gnu

# Copy all libraries and box64 in only two layers
COPY --from=ts3server-prep /tmp/box64.deb /tmp/box64.deb
COPY --from=ts3server-prep /tmp/x64-libs/ /usr/lib/x86_64-linux-gnu/

# Create symlink
RUN ln -s /usr/lib/x86_64-linux-gnu/libmariadb.so.3 /usr/lib/x86_64-linux-gnu/libmariadb.so.2

ARG DEBIAN_FRONTEND=noninteractive

# Install system packages and clean APT cache
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    wget \
    lbzip2 \
    libssl3 \
    locales \
    && rm -rf /var/lib/apt/lists/*

# Generate locales
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && \
    locale-gen
ENV LANG=en_US.UTF-8  
ENV LANGUAGE=en_US:en  
ENV LC_ALL=en_US.UTF-8  

# Create TS3 user and directories
RUN set -eux; \
    groupadd -g 9987 ts3server; \
    useradd -u 9987 -d /var/ts3server -g ts3server ts3server; \
    install -d -o ts3server -g ts3server -m 775 /var/ts3server /var/run/ts3server /opt/ts3server

ARG TEAMSPEAK_VERSION=3.13.9
ARG TEAMSPEAK_URL=https://files.teamspeak-services.com/releases/server/${TEAMSPEAK_VERSION}/teamspeak3-server_linux_amd64-${TEAMSPEAK_VERSION}.tar.bz2

# Download and extract TeamSpeak
RUN set -eux; \
    wget "${TEAMSPEAK_URL}" -O server.tar.bz2; \
    tar -xf server.tar.bz2 --strip-components=1 -C /opt/ts3server; \
    rm server.tar.bz2; \
    chown -R ts3server:ts3server /opt/ts3server

# Install box64 via APT (resolves any dependencies automatically)
RUN apt-get update && \
    apt-get install -y --no-install-recommends /tmp/box64.deb && \
    rm /tmp/box64.deb && \
    rm -rf /var/lib/apt/lists/*

ENV PATH="${PATH}:/opt/ts3server"
ENV BOX64_EMULATED_LIBS=libmariadb.so.2:libcrypto.so.3:libzstd.so.1:libssl.so.3

USER ts3server:ts3server

VOLUME /var/ts3server/
WORKDIR /var/ts3server/

EXPOSE 9987/udp 10011 30033 

COPY --chown=ts3server:ts3server --chmod=755 entrypoint.sh /opt/ts3server/entrypoint.sh

ENTRYPOINT [ "entrypoint.sh" ]
CMD [ "ts3server" ]

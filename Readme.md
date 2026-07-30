# ARM Teamspeak Docker Image

This Docker image provides a TeamSpeak server specifically built for ARM
architecture (64-bit/AArch64). It allows you to easily deploy and run a
TeamSpeak server on ARM-based systems, with support for both SQLite and
MariaDB/MySQL database backends.

## Why another Teamspeak Docker image for ARM architecture?

The TeamSpeak executable is only available for x86_64 architecture. Therefore, I
was pleased to find the
[teamspeak3-server-arm](https://github.com/ertagh/teamspeak3-server-arm) image,
which supports ARM architecture.

However, that image lacks support for the MariaDB plugin and has some
configuration limitations. I prefer the way the [official TeamSpeak image](https://github.com/TeamSpeak-Systems/teamspeak-linux-docker-images)
handles configuration using environment variables, which is more convenient.

Combining these ideas, I created a new image that:
- Runs on ARM64 using [Box64](https://github.com/ptitSeb/box64) for emulation.
- Supports both the default SQLite backend and external MariaDB/MySQL databases.
- Follows the official environment-variable configuration scheme.

## Remarks 

Currently, the image is targeted at the `aarch64` (ARM64) architecture. For
other ARM architectures, adjustments to the Dockerfile would be required.

## Usage

To use this Teamspeak Docker image, follow these steps:

### 1. Pull the Docker image

```bash
docker pull ghcr.io/sobc/ts3server-for-arm:latest
```

### 2. Run the container

#### Option A: Using the default SQLite backend
SQLite is the easiest way to get started. Database files are stored locally in
the `/var/ts3server` volume.

```bash
docker run -d \
  --name ts3server-sqlite \
  -p 9987:9987/udp \
  -p 10011:10011 \
  -p 30033:30033 \
  -v ts3server-data:/var/ts3server \
  -e TS3SERVER_LICENSE=accept \
  ghcr.io/sobc/ts3server-for-arm:latest
```

#### Option B: Using a MariaDB/MySQL backend
To connect to an external MariaDB or MySQL database, pass the corresponding database parameters as environment variables:
```bash
docker run -d \
  --name ts3server-mariadb \
  -p 9987:9987/udp \
  -p 10011:10011 \
  -p 30033:30033 \
  -v ts3server-data:/var/ts3server \
  -e TS3SERVER_LICENSE=accept \
  -e TS3SERVER_DB_PLUGIN=ts3db_mariadb \
  -e TS3SERVER_DB_HOST=your-db-host \
  -e TS3SERVER_DB_PORT=3306 \
  -e TS3SERVER_DB_USER=ts3user \
  -e TS3SERVER_DB_PASSWORD=your-db-password \
  -e TS3SERVER_DB_NAME=ts3db \
  ghcr.io/sobc/ts3server-for-arm:latest
```

### 3. Access the Teamspeak server
Once the container is running, you can connect to your server using the
TeamSpeak client by pointing it to your host's IP address. For SQLite, check the
docker logs (`docker logs ts3server-sqlite`) to retrieve the generated
`ServerAdmin privilege key` (token).

## Configuration

For a complete list of supported environment variables, please refer to the
documentation of the [official TeamSpeak image](https://hub.docker.com/_/teamspeak).

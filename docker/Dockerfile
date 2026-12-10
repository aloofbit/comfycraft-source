# ComfyCraft server image: mangosd, realmd and the client data extractors.
# Built by docker-compose.yml from the repository root.

# ---------------------------------------------------------------- build
FROM ubuntu:24.04 AS build

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq \
 && apt-get install -y -qq --no-install-recommends \
      build-essential clang cmake git \
      libace-dev libboost-all-dev default-libmysqlclient-dev \
      libssl-dev zlib1g-dev libbz2-dev \
 && rm -rf /var/lib/apt/lists/*

COPY source /src

# The prefix is compiled in (SYSCONFDIR), so it is where the image installs.
# One compile job needs up to 1 GB, so the job count is the smaller of the
# CPU count and the free memory in GB. Set JOBS to override it.
ARG JOBS=0
RUN set -e; \
    case "$(uname -m)" in x86_64) march=x86-64-v2 ;; *) march=native ;; esac; \
    jobs="$JOBS"; \
    if [ "$jobs" -le 0 ]; then \
      mem=$(awk '/MemAvailable/ { print int($2 / 1048576) }' /proc/meminfo); \
      jobs=$(nproc); [ "$mem" -lt "$jobs" ] && jobs="$mem"; [ "$jobs" -lt 1 ] && jobs=1; \
    fi; \
    echo "building with $jobs jobs, -march=$march"; \
    CC=clang CXX=clang++ cmake -S /src -B /build -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/opt/comfy -DBUILD_PLAYERBOTS=ON -DUSE_EXTRACTORS=ON \
      -DDEBUG_SYMBOLS=OFF -DCOMFY_MARCH="$march"; \
    cmake --build /build -j"$jobs"; \
    cmake --install /build; \
    strip /opt/comfy/bin/* 2>/dev/null || true

# ---------------------------------------------------------------- runtime
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq \
 && apt-get install -y -qq --no-install-recommends \
      libace-7.1.2t64 \
      libboost-system1.83.0 libboost-thread1.83.0 libboost-atomic1.83.0 \
      libboost-filesystem1.83.0 libboost-program-options1.83.0 \
      libmysqlclient21 mariadb-client libssl3t64 zlib1g libbz2-1.0 nodejs \
 && rm -rf /var/lib/apt/lists/*

COPY --from=build /opt/comfy /opt/comfy
COPY source/sql /opt/comfy/sql/upstream
COPY source/src/modules/PlayerBots/sql /opt/comfy/sql/playerbots
COPY source/tools/mmap/offmesh.txt /opt/comfy/share/offmesh.txt
COPY sql/custom /opt/comfy/sql/custom
COPY conf /opt/comfy/conf
COPY tools /opt/comfy/tools
COPY docker/comfy.sh docker/import-db.sh /opt/comfy/docker/
# A checkout on Windows can give the scripts CRLF line ends.
RUN sed -i 's/\r$//' /opt/comfy/docker/*.sh \
 && chmod 755 /opt/comfy/docker/*.sh \
 && ln -s /opt/comfy/docker/comfy.sh /usr/local/bin/comfy

WORKDIR /opt/comfy
ENTRYPOINT ["/opt/comfy/docker/comfy.sh"]

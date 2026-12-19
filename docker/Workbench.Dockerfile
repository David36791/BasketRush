# Reuse the JDK bundled with the pinned SCO image for Workbench JDBC helpers.
FROM containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3 AS sco_java
USER root
RUN mkdir -p /opt/basketrush-java && cp -aL /usr/lib/jvm/temurin-11-jdk-*/. /opt/basketrush-java/

FROM ubuntu:24.04 AS base
ENV DEBIAN_FRONTEND=noninteractive
# Install Node 22 (active LTS; matches .nvmrc) from the official nodejs.org
# tarball (bundles npm). Ubuntu 24.04 is required so the IRIS Native package
# resolves its lnxubuntu2404{arch} prebuilt binary; the glibc it was built
# against matches this base.
ARG NODE_VERSION=22.20.0
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl xz-utils \
 && arch="$(dpkg --print-architecture)" \
 && case "$arch" in \
      amd64) nodearch=x64 ;; \
      arm64) nodearch=arm64 ;; \
      *) echo "unsupported arch: $arch" && exit 1 ;; \
    esac \
 && curl -fsSLo /tmp/node.tar.xz "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${nodearch}.tar.xz" \
 && tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 --exclude CHANGELOG.md --exclude LICENSE --exclude README.md \
 && rm /tmp/node.tar.xz \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/* \
 && node -v && npm -v
WORKDIR /app

# ---- Stage 1: install all deps (workspaces) ----
FROM base AS deps
COPY --from=workbench_source package.json package-lock.json ./
COPY --from=workbench_source backend/package.json backend/package.json
COPY --from=workbench_source frontend/package.json frontend/package.json
RUN npm ci

# ---- Stage 2: build frontend + backend (+ compile the JDBC helpers) ----
FROM deps AS build
COPY --from=sco_java /opt/basketrush-java /opt/java/openjdk
ENV PATH="/opt/java/openjdk/bin:${PATH}"
COPY --from=workbench_source / /app/
RUN npm run build --workspace @sco-workbench/frontend \
 && npm run build --workspace @sco-workbench/backend \
 && javac -encoding UTF-8 backend/jdbc-helper/*.java

# ---- Stage 3: production dependencies only ----
FROM base AS prod-deps
COPY --from=workbench_source package.json package-lock.json ./
COPY --from=workbench_source backend/package.json backend/package.json
COPY --from=workbench_source frontend/package.json frontend/package.json
# Install prod deps for all workspaces (frontend has only devDeps, so --omit=dev
# skips them). This reliably populates the hoisted root node_modules.
RUN npm ci --omit=dev \
 # Trim the IRIS Native package's multi-platform binaries (~450MB) to the two
 # Ubuntu 24.04 targets the runtime image can resolve (x64 + arm64).
 && find node_modules/@intersystems/intersystems-iris-native/bin -mindepth 1 -maxdepth 1 -type d \
      ! -name 'lnxubuntu2404x64' ! -name 'lnxubuntu2404arm64' \
      -exec rm -rf {} + || true

# ---- Stage 4: runtime ----
FROM base AS runtime
ENV NODE_ENV=production
ENV SQLITE_PATH=/data/workbench.sqlite
ENV PORT=3000
ENV JDBC_LIB_DIR=/app/backend/jdbc-lib
COPY --from=sco_java /opt/basketrush-java /opt/java/openjdk
ENV PATH="/opt/java/openjdk/bin:${PATH}"

# Production node_modules (native addons built against this same Node ABI).
# Most deps hoist to the root; native modules (better-sqlite3) stay under the
# workspace's own node_modules, so copy both.
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=prod-deps /app/backend/node_modules ./backend/node_modules
# Compiled backend + skills
COPY --from=build /app/backend/dist ./backend/dist
COPY --from=build /app/backend/.claude ./backend/.claude
COPY --from=workbench_source backend/package.json ./backend/package.json
# JDBC test helper: the compiled .class from the build stage + the driver JAR(s)
# from the build context (baked in). Together they satisfy JDBC_LIB_DIR + the
# helper classpath the backend spawns.
COPY --from=build /app/backend/jdbc-helper ./backend/jdbc-helper
COPY --from=workbench_source backend/jdbc-lib ./backend/jdbc-lib
# Built Angular frontend served statically by the backend (resolved as ../public
# from dist/). The @angular/build application builder emits to dist/browser.
COPY --from=build /app/frontend/dist/browser ./backend/public
# Example data sets for the "Load example data" page. Baked in, not mounted: without
# them the page can only say "no example data sets available", which is the container
# behaving worse than a dev checkout for no reason. The path matters — the backend
# resolves its default set directory three levels above the running module
# (dist/util/ -> /app), so the folder has to sit BESIDE backend/ exactly as it does in
# the repo. Point SAMPLE_DATA_DIR at a mounted volume to use different sets instead.
COPY --from=workbench_source SampleData ./SampleData

VOLUME ["/data"]
EXPOSE 3000
WORKDIR /app/backend
CMD ["node", "dist/index.js"]

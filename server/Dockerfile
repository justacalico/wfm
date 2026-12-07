FROM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.47.7
ENV FLUTTER_VERSION=$FLUTTER_VERSION
COPY scripts/retry.sh /usr/local/bin/wfm-retry
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends ca-certificates curl file git unzip which xz-utils zip && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'rm -rf /opt/flutter && git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /opt/flutter'
ENV PATH="/opt/flutter/bin:$PATH"
WORKDIR /app
COPY pubspec.yaml pubspec.lock l10n.yaml ./
COPY LICENSE ./
COPY lib/ ./lib/
COPY assets/ ./assets/
COPY web/ ./web/
RUN flutter pub get && flutter build web --release --base-href /app/ --no-web-resources-cdn

FROM rust:1-slim-bookworm AS filmcraft
ENV CARGO_NET_RETRY=10
COPY scripts/retry.sh /usr/local/bin/wfm-retry
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends git ca-certificates curl && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 rustup target add wasm32-unknown-unknown \
 && curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -o /tmp/wasm-bindgen.tar.gz https://github.com/rustwasm/wasm-bindgen/releases/download/0.2.129/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl.tar.gz \
 && tar -xzf /tmp/wasm-bindgen.tar.gz -C /opt \
 && ln -s /opt/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl/wasm-bindgen /usr/local/bin/wasm-bindgen
WORKDIR /fc
COPY filmcraft/VERSION /wfm/VERSION
COPY filmcraft/patches/ /wfm/patches/
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'git clone --depth 1 --branch "v$(cat /wfm/VERSION)" https://github.com/storytold/filmcraft /fc/src || { rm -rf /fc/src; exit 1; }'
WORKDIR /fc/src
RUN for p in /wfm/patches/*.patch; do git apply "$p"; done && cargo xtask web \
 && cargo build --release -p filmcraft-cli

FROM rust:1-slim-bookworm AS scriptcraft
ENV CARGO_NET_RETRY=10
COPY scripts/retry.sh /usr/local/bin/wfm-retry
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends git ca-certificates curl && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 rustup target add wasm32-unknown-unknown \
 && curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -o /tmp/wasm-bindgen.tar.gz https://github.com/rustwasm/wasm-bindgen/releases/download/0.2.129/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl.tar.gz \
 && tar -xzf /tmp/wasm-bindgen.tar.gz -C /opt \
 && ln -s /opt/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl/wasm-bindgen /usr/local/bin/wasm-bindgen
WORKDIR /sc
COPY scriptcraft/VERSION /wfm/VERSION
COPY scriptcraft/patches/ /wfm/patches/
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'git clone --depth 1 --branch "v$(cat /wfm/VERSION)" https://github.com/NoJuanNobody/scriptcraft /sc/src || { rm -rf /sc/src; exit 1; }'
WORKDIR /sc/src
RUN for p in /wfm/patches/*.patch; do git apply "$p"; done && cargo xtask web

FROM rust:1-slim-bookworm AS deckcraft
ENV CARGO_NET_RETRY=10
COPY scripts/retry.sh /usr/local/bin/wfm-retry
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends git ca-certificates curl && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 rustup target add wasm32-unknown-unknown \
 && mkdir -p /opt/trunk \
 && curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -o /tmp/trunk.tar.gz https://github.com/trunk-rs/trunk/releases/download/v0.21.14/trunk-x86_64-unknown-linux-gnu.tar.gz \
 && tar -xzf /tmp/trunk.tar.gz -C /opt/trunk \
 && ln -s /opt/trunk/trunk /usr/local/bin/trunk
WORKDIR /dc
COPY deckcraft/VERSION /wfm/VERSION
COPY deckcraft/patches/ /wfm/patches/
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'git clone --depth 1 --branch "v$(cat /wfm/VERSION)" https://github.com/storytold/deckcraft /dc/src || { rm -rf /dc/src; exit 1; }'
WORKDIR /dc/src
RUN for p in /wfm/patches/*.patch; do git apply "$p"; done \
 && (cd apps/deckcraft-web && trunk build --release)

FROM rust:1-slim-bookworm AS build
ENV CARGO_NET_RETRY=10
WORKDIR /src
COPY server/ ./server/
COPY filmcraft/shortcuts.json filmcraft/VERSION ./filmcraft/
COPY scriptcraft/shortcuts.json ./scriptcraft/shortcuts.json
COPY deckcraft/shortcuts.json ./deckcraft/shortcuts.json
COPY --from=web /app/build/web ./server/web/app/
WORKDIR /src/server
RUN cargo build --release --features postgres

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates ffmpeg && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --create-home wfm && mkdir -p /data && chown wfm:wfm /data
WORKDIR /app
COPY --from=build /src/server/target/release/wfm /app/wfm
COPY --from=filmcraft /fc/src/target/release/filmcraft-cli /usr/local/bin/filmcraft-cli
COPY filmcraft/ /app/filmcraft/
COPY --from=filmcraft /fc/src/target/web/dist /app/filmcraft/dist
COPY scriptcraft/ /app/scriptcraft/
COPY --from=scriptcraft /sc/src/apps/scriptcraft-web/dist /app/scriptcraft/dist
COPY deckcraft/ /app/deckcraft/
COPY --from=deckcraft /dc/src/dist/web /app/deckcraft/dist
ENV WFM_ADDR=0.0.0.0:8080 WFM_DATA=/data WFM_FILMCRAFT_DIR=/app/filmcraft WFM_FILMCRAFT_CLI=/usr/local/bin/filmcraft-cli WFM_SCRIPTCRAFT_DIR=/app/scriptcraft WFM_DECKCRAFT_DIR=/app/deckcraft
EXPOSE 8080
VOLUME /data
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:$${WFM_ADDR##*:}/api/health" || exit 1
# Fix up /data ownership (upgrades may have a root-owned volume) then drop to
# the unprivileged wfm user; setpriv execs so the server stays pid 1.
ENTRYPOINT ["sh", "-c", "chown -R wfm:wfm /data; exec setpriv --reuid=wfm --regid=wfm --init-groups /app/wfm"]

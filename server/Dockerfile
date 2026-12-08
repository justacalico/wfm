FROM debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e AS web
ARG FLUTTER_VERSION=3.47.7
ARG FLUTTER_REVISION=abaf9c523780a608bd46686fd5e53740a07077f8
ENV FLUTTER_VERSION=$FLUTTER_VERSION
COPY scripts/retry.sh /usr/local/bin/wfm-retry
COPY scripts/clone-pinned.sh /usr/local/bin/wfm-clone-pinned
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends ca-certificates curl file git unzip which xz-utils zip && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 /usr/local/bin/wfm-clone-pinned https://github.com/flutter/flutter.git "$FLUTTER_REVISION" /opt/flutter "$FLUTTER_VERSION"
ENV PATH="/opt/flutter/bin:$PATH"
WORKDIR /app
COPY pubspec.yaml pubspec.lock l10n.yaml ./
COPY LICENSE ./
COPY lib/ ./lib/
COPY assets/ ./assets/
COPY web/ ./web/
RUN flutter pub get && flutter build web --release --base-href /app/ --no-web-resources-cdn

FROM rust:1-slim-bookworm@sha256:e7e97f5b70b6b2ddad4aa07a235d2cf56863618ea254483aebf9e93fbac6f3bc AS filmcraft
ENV CARGO_NET_RETRY=10
COPY scripts/retry.sh /usr/local/bin/wfm-retry
COPY scripts/clone-pinned.sh /usr/local/bin/wfm-clone-pinned
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends git ca-certificates curl && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 rustup target add wasm32-unknown-unknown \
 && curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -o /tmp/wasm-bindgen.tar.gz https://github.com/rustwasm/wasm-bindgen/releases/download/0.2.129/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl.tar.gz \
 && echo "82d12bb940e2d4e72e0d5605387fc1b8ca179044e012b620f0ce4e7440e8320e  /tmp/wasm-bindgen.tar.gz" | sha256sum -c - \
 && tar -xzf /tmp/wasm-bindgen.tar.gz -C /opt \
 && ln -s /opt/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl/wasm-bindgen /usr/local/bin/wasm-bindgen
WORKDIR /fc
COPY filmcraft/VERSION filmcraft/REVISION /wfm/
COPY filmcraft/patches/ /wfm/patches/
RUN sh /usr/local/bin/wfm-retry 6 /usr/local/bin/wfm-clone-pinned https://github.com/storytold/filmcraft "$(cat /wfm/REVISION)" /fc/src
WORKDIR /fc/src
RUN for p in /wfm/patches/*.patch; do git apply "$p"; done && cargo xtask web \
 && cargo build --release -p filmcraft-cli

FROM rust:1-slim-bookworm@sha256:e7e97f5b70b6b2ddad4aa07a235d2cf56863618ea254483aebf9e93fbac6f3bc AS scriptcraft
ENV CARGO_NET_RETRY=10
COPY scripts/retry.sh /usr/local/bin/wfm-retry
COPY scripts/clone-pinned.sh /usr/local/bin/wfm-clone-pinned
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends git ca-certificates curl && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 rustup target add wasm32-unknown-unknown \
 && curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -o /tmp/wasm-bindgen.tar.gz https://github.com/rustwasm/wasm-bindgen/releases/download/0.2.129/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl.tar.gz \
 && echo "82d12bb940e2d4e72e0d5605387fc1b8ca179044e012b620f0ce4e7440e8320e  /tmp/wasm-bindgen.tar.gz" | sha256sum -c - \
 && tar -xzf /tmp/wasm-bindgen.tar.gz -C /opt \
 && ln -s /opt/wasm-bindgen-0.2.129-x86_64-unknown-linux-musl/wasm-bindgen /usr/local/bin/wasm-bindgen
WORKDIR /sc
COPY scriptcraft/VERSION scriptcraft/REVISION /wfm/
COPY scriptcraft/patches/ /wfm/patches/
RUN sh /usr/local/bin/wfm-retry 6 /usr/local/bin/wfm-clone-pinned https://github.com/NoJuanNobody/scriptcraft "$(cat /wfm/REVISION)" /sc/src
WORKDIR /sc/src
RUN for p in /wfm/patches/*.patch; do git apply "$p"; done && cargo xtask web

FROM rust:1-slim-bookworm@sha256:e7e97f5b70b6b2ddad4aa07a235d2cf56863618ea254483aebf9e93fbac6f3bc AS deckcraft
ENV CARGO_NET_RETRY=10
COPY scripts/retry.sh /usr/local/bin/wfm-retry
COPY scripts/clone-pinned.sh /usr/local/bin/wfm-clone-pinned
RUN sh /usr/local/bin/wfm-retry 6 sh -c 'apt-get update && apt-get install -y --no-install-recommends git ca-certificates curl && rm -rf /var/lib/apt/lists/*'
RUN sh /usr/local/bin/wfm-retry 6 rustup target add wasm32-unknown-unknown \
 && mkdir -p /opt/trunk \
 && curl -fsSL --retry 8 --retry-all-errors --retry-delay 3 -o /tmp/trunk.tar.gz https://github.com/trunk-rs/trunk/releases/download/v0.21.14/trunk-x86_64-unknown-linux-gnu.tar.gz \
 && echo "f2b4680cd239693a646a2795e4633c625328d7b2a044fbe749fa3a2fe9e7036b  /tmp/trunk.tar.gz" | sha256sum -c - \
 && tar -xzf /tmp/trunk.tar.gz -C /opt/trunk \
 && ln -s /opt/trunk/trunk /usr/local/bin/trunk
WORKDIR /dc
COPY deckcraft/VERSION deckcraft/REVISION /wfm/
COPY deckcraft/patches/ /wfm/patches/
RUN sh /usr/local/bin/wfm-retry 6 /usr/local/bin/wfm-clone-pinned https://github.com/storytold/deckcraft "$(cat /wfm/REVISION)" /dc/src
WORKDIR /dc/src
RUN for p in /wfm/patches/*.patch; do git apply "$p"; done \
 && (cd apps/deckcraft-web && trunk build --release)

FROM rust:1-slim-bookworm@sha256:e7e97f5b70b6b2ddad4aa07a235d2cf56863618ea254483aebf9e93fbac6f3bc AS build
ENV CARGO_NET_RETRY=10
WORKDIR /src
COPY server/ ./server/
COPY filmcraft/shortcuts.json filmcraft/VERSION ./filmcraft/
COPY scriptcraft/shortcuts.json ./scriptcraft/shortcuts.json
COPY deckcraft/shortcuts.json ./deckcraft/shortcuts.json
COPY --from=web /app/build/web ./server/web/app/
WORKDIR /src/server
RUN cargo build --release --features postgres

FROM debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e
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

# syntax=docker/dockerfile:1

# Must match `channel` in rust-toolchain.toml (CI job "versions" enforces it).
ARG RUST_VERSION=1.100.1

# ── Builder ──────────────────────────────────────────────────────────────────
# trixie (glibc 2.41): the official prebuilt `dx` binary needs glibc >= 2.39.
FROM rust:${RUST_VERSION}-trixie AS builder

RUN apt-get update \
    && apt-get install -y --no-install-recommends clang pkg-config \
    && rm -rf /var/lib/apt/lists/*

# Pinned dx (version + sha256 live in the script, shared with CI).
COPY scripts/install-dx.sh /tmp/install-dx.sh
RUN sh /tmp/install-dx.sh /usr/local/bin

WORKDIR /app
COPY rust-toolchain.toml ./
RUN rustup show active-toolchain && rustup target add wasm32-unknown-unknown

COPY Cargo.toml Cargo.lock Dioxus.toml tailwind.css ./
COPY .cargo ./.cargo
COPY assets ./assets
COPY migrations ./migrations
COPY src ./src

# One build: dx compiles the fullstack server binary and the WASM client and
# lays them out as target/dx/hermes/release/web/{server,public/}.
RUN dx build --platform web --release \
    && test -x target/dx/hermes/release/web/server \
    && test -d target/dx/hermes/release/web/public \
    && mkdir -p /out/var/lib/hermes/uploads \
    && cp -r target/dx/hermes/release/web /out/app

# ── Runtime ──────────────────────────────────────────────────────────────────
# distroless/cc (Debian 13, same glibc as the builder): glibc + libgcc + CA
# certs, no shell, no package manager. SQLite is bundled by sqlx and TLS goes
# through rustls, so nothing else is needed.
FROM gcr.io/distroless/cc-debian13:nonroot

# HERMES_CONFIG points at an optional TOML file (mount a ConfigMap/Secret
# there). If the file is absent, built-in defaults + the env vars below apply.
ENV HOST=0.0.0.0 \
    PORT=8080 \
    HERMES_CONFIG=/etc/hermes/hermes.toml \
    DATABASE_URL=sqlite:/var/lib/hermes/hermes.db?mode=rwc \
    STORAGE_DIR=/var/lib/hermes/uploads \
    RUST_LOG=hermes=info

COPY --from=builder --chown=65532:65532 /out/var/lib/hermes /var/lib/hermes
COPY --from=builder /out/app /app

WORKDIR /app
USER 65532:65532
VOLUME ["/var/lib/hermes"]
EXPOSE 8080

ENTRYPOINT ["/app/server"]

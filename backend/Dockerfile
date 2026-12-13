# syntax=docker/dockerfile:1
FROM rust:1.96.0-slim-bookworm AS build
WORKDIR /app
COPY . .
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/app/target \
    cargo build --locked --release && cp target/release/mypets-backend /mypets-backend

FROM debian:bookworm-slim
COPY --from=build /mypets-backend /usr/local/bin/mypets-backend
USER 65532:65532
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 \
    CMD ["/usr/local/bin/mypets-backend", "healthcheck"]
CMD ["mypets-backend"]

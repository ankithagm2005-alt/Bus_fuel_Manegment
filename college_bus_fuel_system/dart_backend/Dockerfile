# Backend-only Dockerfile for Dart Shelf API (Render deployment)
# Flutter Web is deployed separately on Vercel and not bundled here.

FROM dart:stable AS build

WORKDIR /app

# Resolve dependencies first for better layer caching
COPY pubspec.* ./
RUN dart pub get

# Copy Dart backend source and compile AOT executable
COPY . .
RUN dart compile exe bin/server.dart -o /app/bin/server

# Minimal runtime image with CA certificates for TLS (e.g. cloud MySQL SSL)
FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=build /app/bin/server /app/bin/server
RUN mkdir -p /app/uploads/bills

ENV PORT=5000
EXPOSE 5000

CMD ["/app/bin/server"]

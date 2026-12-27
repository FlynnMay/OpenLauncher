FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /src
COPY . .
RUN flutter pub get \
 && dart run tool/build_packs.dart \
 && tool/build_editor.sh release \
 && dart compile exe apps/host/bin/host.dart -o /host

FROM debian:stable-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*
COPY --from=build /host /usr/local/bin/host
COPY --from=build /src/apps/tv/assets /assets
VOLUME /data
EXPOSE 8080
ENTRYPOINT ["host", "/data", "--assets", "/assets"]

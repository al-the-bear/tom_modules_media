# The Tom Media Demo server's container image: the bundle `dart build cli`
# writes (the AOT executable) on `scratch`, with the Dart image's /runtime
# (the C library it needs) and the mirror's catalogue `models.json`.
#
#   docker build -t tom_media_demo_server .
#
# Mounted at run time: the configuration at /config/server.yaml
# (server.example.yaml lists every setting), the GitHub token file it names,
# the demo's web build (`flutter build web`) at /web, and a volume at /data
# for the verified model files. HTTPS with the configured certificate (by
# default tom_core's self-signed development pair). The health check is the
# executable's own `health` mode (no curl on scratch).

FROM dart:3.13 AS build
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get --enforce-lockfile
COPY . .
RUN dart build cli -t bin/tom_media_demo_server.dart -o /out

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /out/bundle /app
COPY --from=build /src/models.json /app/models.json
USER 65532:65532
WORKDIR /data
EXPOSE 47920
HEALTHCHECK --interval=30s --timeout=10s --start-period=20s --retries=3 \
  CMD ["/app/bin/tom_media_demo_server", "health", "config=/config/server.yaml"]
ENTRYPOINT ["/app/bin/tom_media_demo_server"]
CMD ["config=/config/server.yaml"]

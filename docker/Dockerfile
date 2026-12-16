# Builds SagaLogin and SagaMap from the SagaECO source tree (the build context).
# Usage: docker build -f docker/Dockerfile --target login|map <path-to-SagaECO>
# Differs from upstream dockerfile-login/-map only in that it runs a NuGet
# restore (packages are not checked in upstream) and can optionally trust an
# extra CA (only needed behind a TLS-intercepting proxy; harmless otherwise).

FROM mono:latest AS build
WORKDIR /src
ARG HTTP_PROXY
ARG HTTPS_PROXY
RUN --mount=type=secret,id=extra_ca,required=false \
    if [ -s /run/secrets/extra_ca ]; then \
      cp /run/secrets/extra_ca /usr/local/share/ca-certificates/extra_ca.crt && \
      update-ca-certificates && cert-sync /etc/ssl/certs/ca-certificates.crt; \
    fi
COPY . .
RUN nuget restore SagaECO.sln -NonInteractive && \
    msbuild SagaECO.sln /p:Configuration=Debug /v:minimal

FROM mono:latest AS runtime-base
WORKDIR /app
# Game data (DB/*.csv, MapInfo.zip, ...) and template configs from the repo.
COPY Configuration/ ./
COPY --from=build /src/SagaScript/bin/Debug/SagaScript.dll ./Scripts/

FROM runtime-base AS login
COPY --from=build /src/SagaLogin/bin/Debug/ ./
EXPOSE 12200
# The server reads console commands from stdin; run with a TTY/stdin open.
ENTRYPOINT ["mono", "--debug", "SagaLogin.exe"]

FROM runtime-base AS map
COPY --from=build /src/SagaMap/bin/Debug/ ./
EXPOSE 12201
ENTRYPOINT ["mono", "--debug", "SagaMap.exe"]

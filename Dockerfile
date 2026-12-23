# Builds the web version only (no raylib needed).
FROM ubuntu:24.04 AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
    ocaml ocaml-dune liblwt-ocaml-dev libcohttp-lwt-unix-ocaml-dev \
    libyojson-ocaml-dev
WORKDIR /src
COPY dune-project cs-3110-project.opam ./
COPY lib lib
COPY web web
RUN dune build --profile release ./web/web_server.exe

FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends libev4t64 libssl3t64 netbase \
    && rm -rf /var/lib/apt/lists/* && useradd --system occg
WORKDIR /app
COPY --from=build /src/_build/default/web/web_server.exe ./occg-web
COPY web/static web/static
COPY assets assets
USER occg
ENV PORT=8080
EXPOSE 8080
CMD ["./occg-web"]

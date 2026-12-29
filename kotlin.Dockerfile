# syntax=docker/dockerfile:1
# The images of this repository; the tracker (since 0.26.25) and the gateway (since 0.26.11) are Elixir releases
# (elixir/), each with its own Erlang runtime:
#   target tracker   the dashboard server (elixir/apps/tracker) with the web app (web/, SvelteKit)
#   target gateway   the game host: runs MultiServer (Archipelago, pinned release) and is the game clients' entry to it,
#                    checking the slot passwords (the Elixir gateway, elixir/apps/gateway); also generates seeds
#   target minecraft the hosted Minecraft servers of Minecraft Dig slots (Java 17, Forge with the mod, minecraft_host.py);
#                    nothing of Archipelago
# Gradle runs in one stage: the Kotlin modules' tests and shared's JavaScript library for the web app's tests (no native
# executable since 0.26.25). Randogeddon Bridge (bridge/, Go)
# is built in its own stage for every system the dashboard offers it for; the tracker serves the builds. The web app
# is built with Node in a stage of its own; its tests compare it with shared's JavaScript library (shared-js), which
# the Gradle stage makes.
#
# Gradle takes its libraries from the Maven mirror in RANDOGEDDON_MAVEN if there is one (else Maven Central, the Gradle
# plugin portal and Google); its login comes from your Gradle init script as a BuildKit secret (see docker-compose.yml),
# only mounted while Gradle runs and never in an image layer.
#
# Every image from outside (the `syntax` line above too) is taken by a moving tag alone, without a digest (the user's
# rule for base images, 2026-12-20; all of them since 0.26.13): a build takes what the tag points at then. A tag keeps
# a version only where the build needs that line: GraalVM 25 (the Kotlin toolchain's JDK, jvmToolchain(25)), Python
# 3.12 (Archipelago's), eclipse-temurin 17 (Forge's) and PostgreSQL 18 (the database's files).

FROM ghcr.io/graalvm/native-image-community:25 AS build
# Node.js, which the Kotlin/JS build downloads for its tests and its tooling, needs libatomic; gradlew needs xargs
# (findutils); the npm lock's check needs diff (diffutils)
RUN microdnf install -y libatomic findutils diffutils && microdnf clean all
WORKDIR /src
ENV GRADLE_USER_HOME=/gradle-home
COPY gradlew settings.gradle.kts build.gradle.kts gradle.properties ./
# gradle/ holds the wrapper (with the distribution's checksum) and verification-metadata.xml, which Gradle checks
# every download against
COPY gradle gradle
# The npm locks: kotlin-npm-tooling/<hash>/yarn.lock is the lock of the Kotlin plugin's npm tooling (webpack, karma,
# mocha and their tools, which it installs for the JavaScript builds and tests; <hash> names the tooling of one Kotlin
# version); yarn.lock is the project's own for JavaScript (no npm dependencies of its own)
COPY kotlin-js-store kotlin-js-store
COPY shared shared
# shared's JavaScript library: what the web app's own TypeScript is compared with (the node stage below)
COPY shared-js shared-js
# shared-js's tests check the web app's e2e fixtures (the share link's made-up server) against the model
COPY web/e2e/fixtures web/e2e/fixtures
COPY database database
COPY server server
COPY gateway gateway
# :shared's tests check the Kotlin models against the samples the Elixir gateway is tested with too
COPY contract contract
# :shared's tests check the fingerprint the web app shows against it
COPY bridge/signing-key.pub bridge/signing-key.pub
# :server's tests hold the Elixir tracker's looks for the bridge (GET /bridge/info) to shared's palettes and fonts
COPY elixir/apps/tracker/priv/bridge-looks.json elixir/apps/tracker/priv/bridge-looks.json
ARG RANDOGEDDON_MAVEN=
ARG RANDOGEDDON_MAVEN_NAME=
# Gradle's home is a cache mount kept between builds. GRADLE_CACHE_ID gives a build a cache of its own (for a release:
# one no other build has written to); GRADLE_NO_BUILD_CACHE (any value) takes no task's result from the build cache,
# so what is taken is made from this build's sources. The defaults: the one shared cache, with the build cache.
# GRADLE_VERIFICATION=sha256 writes gradle/verification-metadata.xml anew from what this build downloads (the target
# verification-metadata hands it out); empty: every download is checked against the committed file.
ARG GRADLE_CACHE_ID=/gradle-home
ARG GRADLE_NO_BUILD_CACHE=
ARG GRADLE_VERIFICATION=
# Mounted with a .kts name: Gradle picks the script language from the file extension. --build-cache: the tasks' results
# are kept in the cache mount (Gradle's home), so a change to one app doesn't compile and test the other again (the build directories start empty in every image build). What Gradle would apply from its home by itself
# (init scripts, gradle.properties) is removed first: nothing an earlier build left in the cache runs in this one.
# The unit tests of every module (the integration tests need Docker: not here), shared's on the JVM and as the
# JavaScript library the web app's tests take (:shared-js:assembleWeb: shared-js/build/web, for the node stage).
# The Kotlin tracker (:server) and the Kotlin gateway (:gateway) are only tested here: the images run the Elixir ones
# (the releases stage), so no native executable is built any more; their source stays until the Elixir tracker has run
# on live.
# The npm tooling's locks: the plugin installs its tooling in <user home>/.kotlin/kotlin-npm-tooling/yarn/<hash>/ and,
# when a yarn.lock is there already, installs from it and leaves it as it is. This stage runs as root (no USER), and
# nothing moves .kotlin (no kotlin.user.home), so that is /root/.kotlin, which is no cache mount: each build starts
# without it, and each committed lock is put in its place (over an older one, should there be one). Afterwards the
# build fails if the plugin used a tooling no lock is committed for (a Kotlin update) or changed a lock. And
# kotlin-js-store/ must come out as it went in: a lock the plugin would change or add there (the project's own, once
# it has npm dependencies) fails the build instead of being taken silently.
RUN --mount=type=secret,id=gradle_init,required=true,target=/run/secrets/init.gradle.kts \
    --mount=type=cache,id=${GRADLE_CACHE_ID},target=/gradle-home \
    rm -rf /gradle-home/init.d /gradle-home/init.gradle /gradle-home/init.gradle.kts /gradle-home/gradle.properties \
 && cp -a kotlin-js-store /tmp/kotlin-js-store \
 && tooling=/root/.kotlin/kotlin-npm-tooling/yarn \
 && for locked in kotlin-js-store/kotlin-npm-tooling/*/; do \
      [ -f "${locked}yarn.lock" ] || continue; \
      mkdir -p "$tooling/$(basename "$locked")" && cp "${locked}yarn.lock" "$tooling/$(basename "$locked")/yarn.lock" || exit 1; \
    done \
 && RANDOGEDDON_MAVEN="$RANDOGEDDON_MAVEN" RANDOGEDDON_MAVEN_NAME="$RANDOGEDDON_MAVEN_NAME" ./gradlew --no-daemon \
      --${GRADLE_NO_BUILD_CACHE:+no-}build-cache --console=plain --init-script /run/secrets/init.gradle.kts \
      ${GRADLE_VERIFICATION:+--write-verification-metadata "$GRADLE_VERIFICATION"} \
      :shared:jvmTest :shared:jsTest :shared-js:jvmTest :shared-js:jsTest :database:test :server:test :gateway:test \
      :shared-js:assembleWeb \
 && for used in "$tooling"/*/; do \
      [ -d "$used" ] || continue; \
      hash="$(basename "$used")"; \
      if [ ! -f "kotlin-js-store/kotlin-npm-tooling/$hash/yarn.lock" ]; then \
        echo "The Kotlin plugin's npm tooling is a new one ($hash; a Kotlin update): no lock is committed for it. Take" \
             "its yarn.lock (<user home>/.kotlin/kotlin-npm-tooling/yarn/$hash/yarn.lock after a local build) into" \
             "kotlin-js-store/kotlin-npm-tooling/$hash/, review it and commit it (see .docs/DEVELOPMENT.md)" >&2; \
        exit 1; \
      fi; \
      cmp "kotlin-js-store/kotlin-npm-tooling/$hash/yarn.lock" "$used/yarn.lock" \
        || { echo "The Kotlin plugin changed the npm tooling's lock $hash instead of installing from it" >&2; exit 1; }; \
    done \
 && { diff -r /tmp/kotlin-js-store kotlin-js-store \
      || { echo "The build changed kotlin-js-store/ (see above): a new or changed lock of the project's own, to commit" \
                "after a review (see .docs/DEVELOPMENT.md)" >&2; exit 1; }; }

# gradle/verification-metadata.xml as the build stage wrote it with GRADLE_VERIFICATION=sha256 (only built on purpose:
# docker buildx build --target verification-metadata --output type=local,dest=gradle ...)
FROM scratch AS verification-metadata
COPY --from=build /src/gradle/verification-metadata.xml /

# Randogeddon Bridge: tested, then built for Windows, Linux and macOS (plain Go, no CGO, so every target builds here);
# Windows without a console window. BRIDGE_VERSION is the project's version (deploy.sh passes it); it is in each
# build's file name, so a downloaded file says which version it is.
# The Windows builds carry Randogeddon's mark as their icon: bridge/winres (a generator of the bridge's own, tested with
# the rest) turns winres/randogeddon.ico into a resource object for each Windows architecture, written into the main
# package as rsrc_windows_<arch>.syso, which Go links into that architecture's build by its name (and every other
# build ignores). Made here, after the tests, never committed.
FROM golang:latest AS bridge
WORKDIR /src
COPY bridge/go.mod bridge/go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY bridge/ ./
ARG BRIDGE_VERSION=dev
RUN --mount=type=cache,target=/go/pkg/mod --mount=type=cache,target=/root/.cache/go-build \
    go vet ./... && go test -count=1 ./... \
 && for arch in amd64 arm64; do \
      go run ./winres winres/randogeddon.ico "$arch" "rsrc_windows_$arch.syso" || exit 1; \
    done \
 && mkdir -p /out && echo "$BRIDGE_VERSION" > /out/VERSION \
 && for target in windows/amd64 windows/arm64 linux/amd64 linux/arm64 darwin/amd64 darwin/arm64; do \
      os="${target%/*}" arch="${target#*/}" flags=""; \
      name="randogeddon-bridge-$BRIDGE_VERSION-$os-$arch"; \
      if [ "$os" = darwin ]; then name="randogeddon-bridge-$BRIDGE_VERSION-macos-$arch"; fi; \
      if [ "$os" = windows ]; then name="$name.exe" flags="-H windowsgui"; fi; \
      CGO_ENABLED=0 GOOS="$os" GOARCH="$arch" go build -trimpath \
        -ldflags "-s -w $flags -X main.version=$BRIDGE_VERSION" -o "/out/$name" . || exit 1; \
    done
# The builds' checksums, and their signature if this build has the key (the secret bridge_signing_key: an SSH key
# without a passphrase; bridge/signing-key.pub is its public half, which people check the downloads against). The
# key is only there for this step, never in a layer.
# BRIDGE_SIGNING_KEY_ID: the key's public half (deploy.sh passes it; empty: no key). A secret is no part of the
# build cache's key, so without it a build with the key would take this step's unsigned result from an earlier build
# without one (or one signed with another key); with it, each key (and none) has its own cached result.
ARG BRIDGE_SIGNING_KEY_ID=
RUN --mount=type=secret,id=bridge_signing_key,required=false \
    cd /out && sha256sum randogeddon-bridge-* > SHA256SUMS && cp /src/signing-key.pub signing-key.pub \
 && if [ -s /run/secrets/bridge_signing_key ]; then \
      ssh-keygen -Y sign -q -f /run/secrets/bridge_signing_key -n randogeddon-bridge SHA256SUMS \
      && ssh-keygen -Y verify -q -f signing-key.pub -I bridge@randogeddon -n randogeddon-bridge -s SHA256SUMS.sig < SHA256SUMS \
      && echo "The builds' checksums are signed"; \
    elif [ -n "$BRIDGE_SIGNING_KEY_ID" ]; then echo "BRIDGE_SIGNING_KEY_ID is set, but no bridge_signing_key came" >&2; exit 1; \
    else echo "No bridge_signing_key: the builds' checksums aren't signed"; fi

# The web app (web/: SvelteKit, TypeScript), served at /: its packages exactly as web/package-lock.json has
# them (npm ci; no package's install script runs), with Kotlin's library from the build stage where its package.json
# expects it (file:../shared-js/build/web/lib): only its tests take it, to compare the app's own with. Then its checks
# (svelte-check), its unit tests (Vitest) and its build
# (static files in web/build), which must have the page, the service worker and the manifest at its root: an installed
# app (the old one's too) finds them there. Its browser tests (Playwright) need the running stack: not here. Node is
# the current LTS line.
FROM node:lts-slim AS node
ENV CI=true \
    NPM_CONFIG_UPDATE_NOTIFIER=false \
    NPM_CONFIG_FUND=false \
    NPM_CONFIG_AUDIT=false
WORKDIR /src/web
COPY --from=build /src/shared-js/build/web /src/shared-js/build/web
COPY web/package.json web/package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --ignore-scripts
COPY web/ ./
# The version the app names, and the bridge's looks, which its tests hold to its themes
COPY elixir/VERSION /src/elixir/VERSION
COPY elixir/apps/tracker/priv/bridge-looks.json /src/elixir/apps/tracker/priv/bridge-looks.json
COPY bridge/signing-key.pub /src/bridge/signing-key.pub
RUN npm run check && npm test && npm run build \
 && test -f build/index.html && test -f build/sw.js && test -f build/manifest.webmanifest

# The web app's files compressed once, at their best (Brotli 11, gzip 9), next to each file as .br and .gz: the
# tracker sends those as they are (Randogeddon.Tracker.Web's static files) instead of compressing every request. Only what is worth
# it: text and fonts of 1 KB and more; images and woff2 are compressed already.
FROM debian:stable-slim AS web
RUN apt-get update && apt-get install -y --no-install-recommends brotli && rm -rf /var/lib/apt/lists/*
COPY --from=node /src/web/build /web
RUN find /web -type f -size +1k \( -name '*.js' -o -name '*.mjs' -o -name '*.html' \
      -o -name '*.css' -o -name '*.json' -o -name '*.webmanifest' -o -name '*.svg' -o -name '*.map' -o -name '*.ttf' \
      -o -name '*.otf' -o -name '*.txt' \) -exec brotli -q 11 -k {} \; -exec gzip -9 -k -n {} \;

# Archipelago from a pinned upstream release, for the game server and seed generation. Debian 13 (python:3.12-slim,
# glibc 2.41) since 0.26.11, as the gateway's image is built on it: the Elixir gateway's release (its Erlang runtime,
# the shared folders' helper) is built on elixir:slim, Debian 13, and a program built on a newer glibc doesn't
# reliably run on an older one (the user chose the gateway on Debian 13, 2026-12-20). By its moving tag alone.
# Archipelago installed with what its install needs (git, compilers for the speedups and the worlds' packages); the
# stage below takes only the result, without them (they were 350 MB of the gateway image)
FROM python:3.12-slim AS archipelago-build
ARG AP_VERSION=0.6.8
# The commit the release's tag stands for: a tag can be moved, the commit can't (empty: not checked)
ARG AP_COMMIT=54803be064fc7e80c4628777ed0b46a9390f255f
ENV PYTHONUNBUFFERED=1 \
    AP_HOME=/opt/archipelago/${AP_VERSION}
# libtk8.6: Python's tkinter needs it, and APWorlds import it for their client windows (only importing it, which needs
# no screen, while the worlds load)
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get install -y --no-install-recommends git gcc g++ libc6-dev libtk8.6 \
 && rm -rf /var/lib/apt/lists/*
WORKDIR ${AP_HOME}
RUN git clone --depth 1 --branch "${AP_VERSION}" https://github.com/ArchipelagoMW/Archipelago.git . \
 && { [ -z "${AP_COMMIT}" ] || [ "$(git rev-parse HEAD)" = "${AP_COMMIT}" ] \
      || { echo "Archipelago ${AP_VERSION} is $(git rev-parse HEAD), not ${AP_COMMIT}: set AP_COMMIT with AP_VERSION" >&2; exit 1; }; } \
 && rm -rf .git
# The packages of Archipelago and of every bundled world (so generation works for all games), as locked for this
# release: archipelago/requirements-<AP_VERSION>.lock holds each one's exact version and its files' hashes, cython and
# setuptools for the speedups among them, each at Archipelago's own pin where it has one (what is kept newer comes
# after the check below; .docs/OPERATIONS.md, "Updating Archipelago", says how the locks are made). Nothing beyond it is installed
# (--no-deps). A package that only comes from a git repository can't carry a hash: requirements-<AP_VERSION>.git.txt,
# if there is one, names it by its commit (checked here). Then the compiled speedups (otherwise AP tries to build them
# at runtime).
COPY archipelago/requirements-${AP_VERSION}.* /tmp/requirements/
RUN pip install --no-cache-dir --require-hashes --no-deps -r "/tmp/requirements/requirements-${AP_VERSION}.lock" \
 && git_file="/tmp/requirements/requirements-${AP_VERSION}.git.txt" \
 && if [ -f "$git_file" ]; then \
      if grep -vE '^[[:space:]]*(#|$)' "$git_file" | grep -vE '@[0-9a-f]{40}([[:space:]]*(#.*)?)?$'; then \
        echo "$git_file: each line must end in its commit (@ and 40 hex digits)" >&2; exit 1; \
      fi; \
      pip install --no-cache-dir --no-deps -r "$git_file"; \
    fi \
 && cythonize -b -i _speedups.pyx
# Archipelago's own updater (what `ModuleUpdate.py -y` did here before) must find every requirement of Archipelago and
# of each world satisfied by the lock: it runs without network and with its installing replaced by a stop, so a
# requirement the lock misses fails the build instead of being fetched, and nothing installed may have changed after it
RUN --network=none pip freeze --all > /tmp/requirements/installed.txt \
 && python -c 'import sys, ModuleUpdate as m; \
ok = callable(getattr(m, "update_command", None)) and not getattr(m, "update_ran", True); \
ok or sys.exit("ModuleUpdate.py is not as this check expects (update_command, update_ran): look at it again"); \
m.update_command = lambda *a, **k: sys.exit("ModuleUpdate.py would install packages: the lock misses a requirement of Archipelago or of a world"); \
m.update(yes=True)' \
 && pip freeze --all | diff /tmp/requirements/installed.txt -
# What is kept newer on purpose than Archipelago's own pin, after the check (which holds Archipelago to its pins):
# requirements-<AP_VERSION>.newer.lock, if there is one, with hashes as the lock; today the CA bundle (certifi, which
# Archipelago pins to an older one). scripts/audit.sh says when one of these is outdated
RUN newer="/tmp/requirements/requirements-${AP_VERSION}.newer.lock" \
 && if [ -f "$newer" ]; then pip install --no-cache-dir --require-hashes --no-deps -r "$newer"; fi \
 && rm -rf /tmp/requirements

# Archipelago as it runs: the installed packages and its directory, and the one system library it needs (libtk8.6).
# Debian 13, as the stage above (the Elixir release's glibc)
FROM python:3.12-slim AS archipelago
ARG AP_VERSION=0.6.8
ENV PYTHONUNBUFFERED=1 \
    AP_HOME=/opt/archipelago/${AP_VERSION}
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get install -y --no-install-recommends libtk8.6 \
 && rm -rf /var/lib/apt/lists/*
COPY --from=archipelago-build /usr/local/lib/python3.12/site-packages /usr/local/lib/python3.12/site-packages
COPY --from=archipelago-build /usr/local/bin /usr/local/bin
COPY --from=archipelago-build ${AP_HOME} ${AP_HOME}
WORKDIR ${AP_HOME}
# Never try to pip-install anything at runtime
ENV SKIP_REQUIREMENTS_UPDATE=true

# The Python tests (archipelago/tests: the wrappers, the zygote of both kinds, World Locks and minecraft_host.py, each
# with stand-ins for what they use of Archipelago) on the gateway's Python; the gateway's image isn't built unless they
# pass
FROM archipelago AS python-tests
WORKDIR /tests
COPY archipelago/ archipelago/
COPY apworlds/ apworlds/
RUN python -m unittest discover -s archipelago/tests && touch /tests/passed

# The Elixir server's checks (elixir/: the gateway rewritten in Elixir, Phase 26, in its image since 0.26.11): only the
# dependencies mix.lock pins (Hex checks each against its checksum there), compiled with warnings as errors, the
# format, Credo, Dialyzer and the tests; those against PostgreSQL are left out (they need one: .docs/DEVELOPMENT.md).
# They read the contract samples (contract/) and the migrations' list. The gateway's image isn't built unless they pass.
# The PLTs (Dialyzer's analysis of OTP, Elixir and the dependencies, minutes to make) are kept in a build cache
# elixir:slim (Docker's own image): the newest Elixir on the newest OTP, by its moving tag alone, without a digest
# (the user's rule for base images, 2026-12-20)
FROM elixir:slim AS elixir-tests
ENV MIX_ENV=test LANG=C.UTF-8
WORKDIR /build
COPY database/src/main/resources/db/migration/ database/src/main/resources/db/migration/
COPY contract/ contract/
COPY elixir/ elixir/
# The zygote (the game servers' and the logic's), which the tests of Randogeddon.Gateway.Zygote and .Logic run with
# stand-ins for serve.py and logic_run.py
COPY archipelago/zygote.py archipelago/zygote.py
WORKDIR /build/elixir
# The slim image has no CA certificates: Hex fetches over HTTPS. gcc and libc6-dev build the shared folders' helper
# (apps/gateway/c_src, its Mix compiler compile.shared_folder), whose tests run here too; with make, the tracker's
# Argon2 (argon2_elixir, a C library built by elixir_make); python3 runs the zygote
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates gcc libc6-dev make python3 \
 && rm -rf /var/lib/apt/lists/* \
 && mix local.hex --force && mix local.rebar --force \
 && mix deps.get --check-locked \
 && mix deps.compile
RUN --mount=type=cache,id=randogeddon-elixir-plts,target=/build/elixir/priv/plts \
    mix compile --warnings-as-errors \
 && mix format --check-formatted \
 && mix credo --strict \
 && mix dialyzer \
 && mix test --warnings-as-errors --exclude database \
 && mkdir -p /tests && touch /tests/passed

# The Elixir server's two releases (elixir/mix.exs, `releases`): only the dependencies of prod that mix.lock pins (Hex
# checks each against its checksum there), built for prod into _build/prod/rel/gateway and .../tracker, each with its
# own Erlang runtime (ERTS); the tracker's and the gateway's stages below take one alone. elixir:slim (Debian 13, glibc
# 2.41), as the tests' stage: the stages that run them are Debian 13 too, so the runtime and the C parts run there.
FROM elixir:slim AS releases
ENV MIX_ENV=prod LANG=C.UTF-8
WORKDIR /build/elixir
COPY elixir/ ./
# As in the tests' stage: the slim image has no CA certificates (Hex fetches over HTTPS); gcc and libc6-dev build the
# shared folders' helper (apps/gateway/c_src, the Mix compiler compile.shared_folder) into the gateway's priv/. That
# compiler says nothing and goes on without a C compiler, so the release is checked for the helper (and our PopTracker
# Lua, priv/poptracker) before it is taken: a gateway without it can't touch a session's folder. make: the tracker's
# Argon2 (elixir_make). The tracker's is checked for that library, the host's commands and the schema's migrations
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates gcc libc6-dev make \
 && rm -rf /var/lib/apt/lists/* \
 && mix local.hex --force && mix local.rebar --force \
 && mix deps.get --only prod --check-locked \
 && mix deps.compile \
 && mix release gateway \
 && mix release tracker \
 && test -x _build/prod/rel/gateway/bin/gateway \
 && set -- _build/prod/rel/gateway/lib/gateway-*/priv \
 && test -x "$1/shared_folder" && test -f "$1/poptracker/randogeddon.lua" \
 && test -x _build/prod/rel/tracker/bin/tracker && test -x _build/prod/rel/tracker/bin/randogeddon \
 && set -- _build/prod/rel/tracker/lib/argon2_elixir-*/priv && test -f "$1/argon2_nif.so" \
 && set -- _build/prod/rel/tracker/lib/tracker-*/priv && test -d "$1/repo/migrations"

# The tracker: its release on Debian 13 (glibc 2.41, as it was built on)
FROM debian:stable-slim AS tracker
# What the release needs of the system (it brings its own Erlang runtime): OpenSSL 3 (Erlang's crypto and ssl; Debian
# 13's package of it is libssl3t64), ncurses' terminfo (libtinfo6), the C++ library (the runtime's JIT), the CA
# certificates (Authentik, the mail server) and libsctp1: without it the runtime writes a warning to stdout at every
# start, the host's commands' too (`randogeddon slots --json` would be no JSON).
# The named volume behind /state takes this directory's owner, so the tracker can write there. The Elixir server's test
# results are mounted here only so that this image depends on them
# hadolint ignore=DL3008
RUN --mount=type=bind,from=elixir-tests,source=/tests/passed,target=/tmp/elixir-tests-passed \
    apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libsctp1 libssl3t64 libstdc++6 libtinfo6 \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --uid 1000 --home /app --no-create-home randogeddon \
 && mkdir -p /app /state && chown randogeddon /state
WORKDIR /app
# Root's and only read: nothing in it is written at run time (RELEASE_TMP is under /tmp, rel/env.sh.eex)
COPY --from=releases /build/elixir/_build/prod/rel/tracker /app/tracker
COPY --from=web /web /app/web
# Randogeddon Bridge's builds, offered under Your connection (/downloads/bridge/<file>)
COPY --from=bridge /out /app/bridge
# `docker compose exec tracker randogeddon admins` finds the program on the PATH; without a command it is the tracker
RUN ln -s /app/tracker/bin/randogeddon /usr/local/bin/randogeddon && ! randogeddon help | grep -i warning
ENV LANG=C.UTF-8 \
    WEB_DIR=/app/web \
    BRIDGE_DIR=/app/bridge \
    STATE_DIR=/state \
    DATA_DIR=/data
USER randogeddon
EXPOSE 8000
# No curl in the image: a plain HTTP request through bash
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD bash -c 'exec 3<>/dev/tcp/127.0.0.1/8000 && printf "GET /healthz HTTP/1.0\r\n\r\n" >&3 && grep -q "\"ok\":true" <&3'
CMD ["randogeddon"]

# PopTracker (https://github.com/black-sliver/PopTracker, GPL-3.0-only), pinned: its Linux release for the packs' own
# logic (gateway/.../PopTrackers.kt) and its full source beside it, which the GPL asks to be offered with the program
# (/opt/poptracker/source/). Run as a program of its own, unchanged; nothing of it is linked to the gateway. It asks
# the internet for its pack list and each pack's updates at every start (not to be turned off), and asks on its console
# where it finds one, without end. Its own certificate bundle is removed, but that alone doesn't stop it: it then takes
# the system's. Its environment does (SSL_CERT_FILE and SSL_CERT_DIR naming nothing, set where the gateway starts it:
# Randogeddon.Gateway.PopTrackers, as startPopTracker in PopTrackers.kt did), so no list can be read. The release is
# built on Ubuntu 22.04 (glibc 2.35), so Debian 13's glibc (2.41) runs it.
FROM archipelago AS poptracker
ADD --checksum=sha256:497c0e18211a5326f1dc82a1908865798e1271a6c0a654ba0337d1ddbf200954 \
    https://github.com/black-sliver/PopTracker/releases/download/v0.36.0/poptracker_0-36-0_ubuntu-22-04-x86_64.tar.xz /tmp/poptracker.tar.xz
ADD --checksum=sha256:87afbdb3d29765e5a3997e886ef50a8ff5c5ec7eb41d495b07bfcd758eeb89c4 \
    https://github.com/black-sliver/PopTracker/releases/download/v0.36.0/poptracker_0-36-0_full-source.tar.xz \
    /opt/poptracker/source/poptracker_0-36-0_full-source.tar.xz
# The source archive readable by everyone in the image (a fetched file is its owner's alone): it is there to be handed
# on. Not by ADD's --chmod, which takes the execute right from the folders it makes
RUN python -c "import tarfile; tarfile.open('/tmp/poptracker.tar.xz').extractall('/opt', filter='data')" \
 && rm /tmp/poptracker.tar.xz /opt/poptracker/assets/cacert.pem \
 && chmod 644 /opt/poptracker/source/poptracker_0-36-0_full-source.tar.xz \
 && test -x /opt/poptracker/poptracker && test -f /opt/poptracker/LICENSE

# Forge's server for Minecraft Dig, with the APWorld's mod: each download checked against its checksum. The installer
# fetches the libraries (Minecraft's server among them) and checks them itself.
# Java by its moving label on purpose (the user, 2026-12-15): each build takes the newest 17.x on the label's current
# Alpine. A fixed tag again only if one ever breaks something
FROM eclipse-temurin:17-jre-alpine AS forge
ARG FORGE_VERSION=1.19.4-45.3.15
ARG DIG_MOD=aprandomizer-MC1.19.4-0.0.11.jar
WORKDIR /opt/forge
ADD --checksum=sha256:bf622e9f00b9a1e7ce36ff7b220ccc9350dc036d6f98e2767b5dce132562861c \
    https://maven.minecraftforge.net/net/minecraftforge/forge/${FORGE_VERSION}/forge-${FORGE_VERSION}-installer.jar installer.jar
ADD --checksum=sha256:36ebbe566deaa1a5a71ba657650189982c5aa4e0586e3a066aeadd472c52242e \
    https://github.com/jacobmix/Minecraft_AP_Randomizer/releases/download/0.0.11_dig/${DIG_MOD} mods/${DIG_MOD}
RUN java -jar installer.jar --installServer /opt/forge > /dev/null \
 && rm -f installer.jar installer.jar.log run.sh run.bat user_jvm_args.txt \
 && test -f "libraries/net/minecraftforge/forge/${FORGE_VERSION}/unix_args.txt" \
 && chmod -R a+rX /opt/forge

FROM archipelago AS gateway
# Two users: the gateway (randogeddon, uid 1000, the data directory's owner, in Archipelago's group too) and
# Archipelago's Python (archipelago, uid and group 1100), which runs third-party APWorld code and so can't read the
# gateway's environment or memory. The image starts as root (docker-entrypoint.sh, with CAP_SETUID, CAP_SETGID and
# CAP_KILL only), which becomes the gateway's user at once; the gateway starts each of Archipelago's processes as the
# other one with setpriv, bounds it with prlimit and raises its out-of-memory score with choom (all util-linux: checked
# here).
# MultiServer writes host.yaml and logs/ next to itself. Archipelago checks whether its own directory is writable: if
# not, it moves to the home directory and copies folders there that a plain checkout doesn't have (and fails). So the
# directory is its group's to write, but root's and sticky (1775): Archipelago's user can add files (host.yaml's
# rewrite, its logs) but not rename, replace or delete what is root's (the code, worlds/, custom_worlds/, the scripts).
# A file it adds can't stand in for a module either: the gateway runs Python with PYTHONSAFEPATH (the script's
# directory isn't put first on the path), and randogeddon.pth puts the working directory (the release's) last, after
# Python's own modules and the installed packages. logs/ and host.yaml are that user's (it writes them at every run).
# custom_worlds/ is the gateway's: it fills it with the apworlds of the library (uploaded in the admin panel, or in the
# server's custom_worlds/), which Archipelago's group only reads (setgid: what is put there is that group's)
RUN groupadd --gid 1100 archipelago \
 && useradd --uid 1100 --gid archipelago --create-home archipelago \
 && useradd --uid 1000 --create-home --groups archipelago randogeddon \
 && mkdir -p logs custom_worlds \
 && touch host.yaml \
 && chown root:archipelago . && chmod 1775 . \
 && chown archipelago logs host.yaml \
 && chown randogeddon:archipelago custom_worlds \
 && chmod 2750 custom_worlds \
 && echo 'import os, sys; sys.flags.safe_path and sys.path.append(os.getcwd())' \
      > /usr/local/lib/python3.12/site-packages/randogeddon.pth \
 && setpriv --version && choom --version && prlimit --version
# The scripts the gateway runs in Archipelago's directory, and the zygote (the game servers' and the logic's: one Python
# that imported Archipelago once, forked for each game server or logic; Randogeddon.Gateway.Zygote starts it here)
COPY archipelago/serve.py archipelago/room_info.py archipelago/list_games.py archipelago/spoiler_run.py \
     archipelago/logic_run.py archipelago/seed_info.py archipelago/pack_sprites.py archipelago/zygote.py ./
# Our own apworlds (World Locks, Lockageddon), next to the bundled worlds
COPY apworlds/ worlds/
# Compiled now: Archipelago's user can't write __pycache__ here, so every listing of the games, generation and game
# server start compiled all of Archipelago again (listing the games: 5 s, compiled 2 s; the image grows by about 40 MB).
# The Python tests' and the Elixir server's results are mounted here only so that this image depends on them; nothing
# of them stays in the image
RUN --mount=type=bind,from=python-tests,source=/tests/passed,target=/tmp/python-tests-passed \
    --mount=type=bind,from=elixir-tests,source=/tests/passed,target=/tmp/elixir-tests-passed \
    python -m compileall -q -j 0 .
# PopTracker with its source (the stage above) and the SDL libraries it needs; it runs without a screen (SDL's dummy
# video driver), which its --version here tries.
# Debian 13's SDL2 links libgbm.so.1, and Debian's libgbm1 depends on Mesa's drivers (mesa-libgallium, which brings
# LLVM and z3: about 200 MB) for its backend (gbm/dri_gbm.so), which only a screen would load. So libgbm1 is Debian's
# own package taken apart and built again without that backend and that dependency (its version gets +randogeddon1);
# libgbm.so.1 itself only needs libdrm, expat and libc. The check after it: none of Mesa's packages came in
# hadolint ignore=DL3003,DL3008
RUN apt-get update \
 && (cd /tmp && apt-get download libgbm1 && dpkg-deb -R libgbm1_*.deb libgbm1) \
 && rm /tmp/libgbm1/usr/lib/x86_64-linux-gnu/gbm/dri_gbm.so \
 && sed -i '/gbm\/dri_gbm\.so$/d' /tmp/libgbm1/DEBIAN/md5sums \
 && sed -i -E -e 's/, mesa-libgallium \([^)]*\)//' -e 's/^(Version: .*)$/\1+randogeddon1/' /tmp/libgbm1/DEBIAN/control \
 && dpkg-deb -b /tmp/libgbm1 /tmp/libgbm1-randogeddon.deb \
 && apt-get install -y --no-install-recommends /tmp/libgbm1-randogeddon.deb \
      libsdl2-2.0-0 libsdl2-image-2.0-0 libsdl2-ttf-2.0-0 \
 && ! dpkg -l | grep -E '^ii +(mesa-|libllvm|libz3)' \
 && rm -rf /tmp/libgbm1* /var/lib/apt/lists/*
COPY --from=poptracker /opt/poptracker /opt/poptracker
RUN SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy /opt/poptracker/poptracker --version
ENV POPTRACKER=/opt/poptracker/poptracker
# What the Elixir release needs of the system (it brings its own Erlang runtime): OpenSSL 3 (Erlang's crypto and ssl;
# Debian 13's package of it is libssl3t64), ncurses' terminfo (libtinfo6), the C++ library (the runtime's JIT) and
# libsctp1 (without it the runtime writes a warning at its start).
# And tini, process 1 (the ENTRYPOINT below): a zygote's game servers outlive a zygote that ends (on purpose: one crash
# doesn't end every session) and, as every orphan, become process 1's, which must collect them when they end, or they
# stay as zombies; the gateway itself is no init. tini passes docker stop's SIGTERM on to the gateway alone, which has
# every MultiServer save (/exit) before it ends
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get install -y --no-install-recommends libsctp1 libssl3t64 libtinfo6 libstdc++6 tini \
 && rm -rf /var/lib/apt/lists/* \
 && tini --version
# The Elixir gateway's release (the releases stage), started by docker-entrypoint.sh with `bin/gateway start`.
# Root's and only read: nothing in it is written at run time (RELEASE_TMP is under /tmp, rel/env.sh.eex). Its locale
# UTF-8 (the Erlang runtime's file names and its console), as python's image sets it already
COPY --from=releases /build/elixir/_build/prod/rel/gateway /app/gateway
ENV LANG=C.UTF-8
COPY --chmod=0755 gateway/docker-entrypoint.sh /app/
# Game clients (the relay); the internal API (8001, the tracker's) is reached in the compose network only
EXPOSE 38281
# No HEALTHCHECK here: docker-compose.yml has one (a TCP connection to the relay's port); the internal API has no route
# without the token to ask instead
# As root, which the script gives up at once (docker-compose.yml gives it no capability but those three). tini as
# process 1 (docker-compose.yml: init: false); -s makes it the collector of orphans also where it isn't process 1
# (docker run --init, a compose file of before with init: true)
# hadolint ignore=DL3002
ENTRYPOINT ["/usr/bin/tini", "-s", "--", "/app/docker-entrypoint.sh"]

# The hosted Minecraft servers of Minecraft Dig slots (the minecraft service): Forge with the mod on Java 17, and the
# program that runs them on the gateway's orders (minecraft_host.py: Python's standard library only). Nothing of
# Archipelago or the gateway: the servers run third-party mod code, so their image holds no more than they need.
# Two users, as in the gateway's image: minecraft_host.py runs as randogeddon (uid 1000, the data folder's owner), the
# Java servers as minecraft-server (uid 1200, in randogeddon's group for the servers' folders), which can't read the
# host's environment (MINECRAFT_TOKEN) in /proc, signal or trace it. The image starts as root (minecraft-entrypoint.sh,
# with CAP_SETUID, CAP_SETGID and CAP_KILL only), which becomes randogeddon at once keeping just those three; each
# server's Java starts through java-as-server (JAVA), which drops to the servers' user with nothing left, bounded by
# prlimit (both util-linux: checked here). Started as any other user (a compose file of before: user "1000"), all of it
# runs as that one, as before
FROM forge AS minecraft
# Alpine's setpriv and prlimit (util-linux-misc) and GNU find (the entrypoint's find -P); its own adduser for the users
# hadolint ignore=DL3018
RUN apk add --no-cache python3 setpriv util-linux-misc findutils \
 && addgroup -g 1000 randogeddon \
 && adduser -D -u 1000 -G randogeddon randogeddon \
 && adduser -D -H -u 1200 -G randogeddon -h /nonexistent -s /sbin/nologin minecraft-server \
 && setpriv --version && prlimit --version
COPY archipelago/minecraft_host.py /app/
# It must run on this image's Python, not only on a newer one
RUN python3 -m py_compile /app/minecraft_host.py
# Its start and the servers' Java (beside the gateway's start, whose pattern they follow)
COPY --chmod=0755 gateway/minecraft-entrypoint.sh /app/minecraft-entrypoint.sh
COPY --chmod=0755 gateway/java-as-server.sh /app/java-as-server
ENV JAVA=/app/java-as-server
EXPOSE 8002
# As root, which the script gives up at once (docker-compose.yml gives it no capability but those three)
# hadolint ignore=DL3002
ENTRYPOINT ["/app/minecraft-entrypoint.sh"]

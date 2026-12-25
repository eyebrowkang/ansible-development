# syntax=docker/dockerfile:1
# Lean CI toolchain for the docker molecule scenario (Forgejo container jobs).
# Under DooD the runner automounts the host docker socket, so only the docker
# CLIENT is needed here. Tag immutably — see .forgejo/workflows/image.yml.
# Bases + uv are digest-pinned so a given sha-<short> rebuilds reproducibly (tag locks
# the recipe; digests lock the product). Refresh: docker buildx imagetools inspect <img>.
FROM debian:13-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        jq \
        make \
        nodejs \
        openssh-client \
        shellcheck \
    && rm -rf /var/lib/apt/lists/*

# docker client only (talks to the host daemon via the automounted socket)
COPY --from=docker:29-cli@sha256:cc8dfc3346c62e18fef4a763004e6a4a09edbe23c2796b5a531bc416fea27439 /usr/local/bin/docker /usr/local/bin/docker

# uv (pinned) provides Python and installs each role's deps from its uv.lock
COPY --from=ghcr.io/astral-sh/uv:0.14@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f /uv /uvx /usr/local/bin/
ENV UV_LINK_MODE=copy
# The ends of ansible-core's target range (3.9-3.14 for 2.21, 3.9-3.15 for 2.22) let
# ansible-test check module code on the oldest and the newest target Python (compile,
# import, units). Breaking changes go one way: new syntax and APIs show on the oldest,
# removed ones on the newest. 3.14 is also the repos' default Python (.python-version). The
# executables go on PATH (python3.15, python3.14, python3.9), where ansible-test looks for
# each version; it skips one its ansible-core doesn't know (2.21 and 3.15).
ENV UV_PYTHON_BIN_DIR=/usr/local/bin
RUN uv python install 3.15.3 3.14.11 3.9.25

LABEL org.opencontainers.image.title="ansible-builder"

FROM node:24-bookworm-slim AS node
FROM oven/bun:1.4.5 AS bun
FROM ghcr.io/astral-sh/uv:0.13.17 AS uv

FROM python:3.13-slim-bookworm AS agent
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git make openssl ripgrep \
    && rm -rf /var/lib/apt/lists/*
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm
RUN npm install --global @github/copilot@1.0.128 && npm cache clean --force
COPY --from=bun /usr/local/bin/bun /usr/local/bin/bun
COPY --from=uv /uv /usr/local/bin/uv
RUN useradd --create-home --uid 1000 agent \
    && mkdir -p /workspace /policy \
    && chown agent:agent /workspace /policy
COPY verify.sh /opt/factory/verify.sh
USER agent
ENV HOME=/home/agent
WORKDIR /workspace
CMD ["sleep", "infinity"]

FROM debian:bookworm-slim AS proxy
RUN apt-get update && apt-get install -y --no-install-recommends squid ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY squid.conf /etc/squid/squid.conf
USER proxy
CMD ["squid", "-N", "-f", "/etc/squid/squid.conf"]

FROM debian:bookworm-slim AS publisher
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl gh git nano \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 1000 publisher \
    && mkdir -p /workspace \
    && chown publisher:publisher /workspace
COPY publication.sh /opt/factory/publication.sh
USER publisher
ENV HOME=/home/publisher
WORKDIR /workspace
CMD ["sleep", "infinity"]

ARG BASE_IMG=${CONTAINER_BASE_IMAGE:-ubuntu:24.04}
ARG RUNNER_VERSION=${GH_RUNNER_VERSION:-2.294.0}

FROM ${BASE_IMG} AS base

ARG RUNNER_VERSION
ARG DEBIAN_FRONTEND=noninteractive

# hadolint ignore=DL3008
RUN apt-get update -y && \
    apt-get upgrade -y && \
    apt-get install -y --no-install-recommends \
      curl \
      jq \
      build-essential \
      libssl-dev \
      libffi-dev \
      python3 \
      python3-venv \
      python3-dev \
      python3-pip \
      libicu-dev \
      liblttng-ust1 \
      libkrb5-3 \
      zlib1g && \
    useradd -m -u 1001 docker && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /home/docker/actions-runner

RUN curl -fsSL -o runner.tar.gz \
      "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" && \
    tar xzf runner.tar.gz && \
    rm runner.tar.gz

RUN chown -R docker:docker /home/docker && \
    ./bin/installdependencies.sh && \
    rm -rf /var/lib/apt/lists/*

## Keep the original working directory (/) for the entrypoint script
WORKDIR /

COPY --chmod=755 ./scripts/start.sh /start.sh

## The config & run script cannot be run as root. Use non-root user (numeric UID)
USER 1001

ENTRYPOINT ["/start.sh"]

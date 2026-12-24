FROM node:26-slim

ENV DEBIAN_FRONTEND=noninteractive

# Install ffmpeg and temporary tools to fetch dovi_tool
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
     ffmpeg \
     curl \
     ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# Fetch dovi_tool binary (adjust version/arch as needed)
ARG DOVI_VERSION=2.1.2
RUN curl -fsSL "https://github.com/quietvoid/dovi_tool/releases/download/${DOVI_VERSION}/dovi_tool-${DOVI_VERSION}-x86_64-unknown-linux-musl.tar.gz" \
  | tar -xz -C /usr/local/bin \
  && chmod +x /usr/local/bin/dovi_tool

# Copy script to /opt (keeps /data free for bind-mounted media)
COPY dts-to-eac3.ts /opt/app/dts-to-eac3.ts

WORKDIR /data
ENTRYPOINT ["node", "/opt/app/dts-to-eac3.ts"]
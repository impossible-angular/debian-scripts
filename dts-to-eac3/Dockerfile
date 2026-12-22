FROM node:26-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
  && apt-get install -y --no-install-recommends ffmpeg \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY dts-to-eac3.ts .

ENTRYPOINT ["node", "/app/dts-to-eac3.ts"]
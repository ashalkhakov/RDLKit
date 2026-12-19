# poppler and ImageMagick for running compare.py.
FROM ubuntu:22.04
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
 && sed -i 's|http://\([a-z.]*\)ubuntu.com|https://\1ubuntu.com|' /etc/apt/sources.list \
 && apt-get update && apt-get install -y --no-install-recommends \
      poppler-utils imagemagick python3 python3-lxml \
 && rm -rf /var/lib/apt/lists/*

# The released GNUstep stack on Ubuntu, for building and testing locally (.tools/gnustep.sh).
# The MS core fonts installer uses plain HTTP, which some networks mangle; on failure
# the archives are fetched over HTTPS and checked against its checksums.
FROM ubuntu:22.04
ARG DEBIAN_FRONTEND=noninteractive
# Stale caching proxies and networks that rewrite plain HTTP from Ubuntu's mirrors.
RUN printf 'Acquire::http::No-Cache "true";\nAcquire::BrokenProxy "true";\nAcquire::http::Pipeline-Depth "0";\nAcquire::Retries "5";\n' \
      > /etc/apt/apt.conf.d/99-retries
COPY .github/pins.env /tmp/pins.env
RUN set -e; \
    apt-get update; apt-get install -y --no-install-recommends ca-certificates curl xz-utils; \
    sed -i 's|http://\([a-z.]*\)ubuntu.com|https://\1ubuntu.com|' /etc/apt/sources.list; apt-get update; \
    v=$(sed -n 's/^GNUSTEP_PATCHES_VERSION=//p' /tmp/pins.env); \
    curl -fsSL "https://github.com/ashalkhakov/gnustep-patches/releases/download/v$v/gnustep-patches-$v-ubuntu22.04-$(uname -m).tar.xz" \
      | tar -C / -xJ; \
    grep -v '^#' /opt/gnustep/share/gnustep-patches/packages-ubuntu.txt | xargs apt-get install -y --no-install-recommends; \
    update-alternatives --install /usr/bin/ld ld /usr/bin/ld.gold 10; \
    echo ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true | debconf-set-selections; \
    apt-get install -y --no-install-recommends fontconfig cabextract ttf-mscorefonts-installer; \
    d=/usr/share/fonts/truetype/msttcorefonts; mkdir -p $d; \
    if ! ls $d | grep -qi georgia; then \
      sed -n 's/^Url: http:/https:/p; s/^Sha256: //p' /usr/share/package-data-downloads/ttf-mscorefonts-installer \
        | paste - - | while read u sum; do \
            curl -fsSL "$u" -o /tmp/font.exe && echo "$sum  /tmp/font.exe" | sha256sum -c --quiet && \
            cabextract -q -L -F '*.ttf' -d $d /tmp/font.exe; rm -f /tmp/font.exe; done; \
    fi; \
    fc-cache -f; \
    rm -rf /var/lib/apt/lists/*
ENV CC=clang CXX=clang++ LIBRARY_COMBO=ng-gnu-gnu RUNTIME_VERSION=gnustep-2.0 \
    LD_LIBRARY_PATH=/opt/gnustep/lib
WORKDIR /src

#!/bin/sh
# liberation.sh DIR: unpacks Ubuntu's fonts-liberation into DIR so macOS falls back to the same files.
set -e
dir=$1
version=1.07.4-11
work=$(mktemp -d)
curl -fsSL -o "$work/liberation.deb" \
  "http://archive.ubuntu.com/ubuntu/pool/main/f/fonts-liberation/fonts-liberation_${version}_all.deb"
(cd "$work" && ar x liberation.deb && mkdir -p data && tar -C data -xf data.tar.*)
mkdir -p "$dir"
find "$work/data" -name '*.ttf' -exec cp {} "$dir/" \;
rm -rf "$work"
ls "$dir" | grep -c Liberation

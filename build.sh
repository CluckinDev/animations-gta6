#!/bin/sh
# Compiles the native module and puts the release archives in dist/.
set -eu
cd "$(dirname "$0")"
${CC:-cc} -shared -fPIC -O2 -s -Wall -Wextra -fvisibility=hidden animations/src/script_pack.c -o animations/libanimations.so -lpthread
rm -rf dist
mkdir -p dist/pengvin
cp -r animations dist/pengvin/
cp README.md LICENSE dist/pengvin/animations/
if [ -d licenses ]; then cp -r licenses dist/pengvin/animations/; fi
(cd dist/pengvin && zip -qrX ../animations-1.3.0-pengvin.zip animations)
mkdir -p dist/vise/scripts/animations
cp -r animations/scripts/. dist/vise/scripts/
cp README.md LICENSE dist/vise/scripts/animations/
if [ -d licenses ]; then cp -r licenses dist/vise/scripts/animations/; fi
(cd dist/vise && zip -qrX ../animations-1.3.0-vise-scripts.zip scripts)
rm -rf dist/pengvin dist/vise

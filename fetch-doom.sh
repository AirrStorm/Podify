#!/bin/bash
# Downloads the Doom engine (GPL-2.0) and the free Freedoom levels before the project is generated
set -e
rm -rf /tmp/dg Sources/Doom Doom && mkdir -p Sources/Doom Doom
git clone -q https://github.com/ozkl/doomgeneric /tmp/dg
git -C /tmp/dg checkout -q e257a09527062bfb986b6e5e0780839b6cbd5b71
for o in $(grep -E '^SRC_DOOM' /tmp/dg/doomgeneric/Makefile | cut -d= -f2); do
  f=${o%.o}.c
  case $f in doomgeneric_*) ;; *) cp /tmp/dg/doomgeneric/$f Sources/Doom/ ;; esac
done
cp /tmp/dg/doomgeneric/*.h Sources/Doom/
curl -sfL -o /tmp/fd.zip https://github.com/freedoom/freedoom/releases/download/v0.13.0/freedoom-0.13.0.zip
unzip -q -j -o /tmp/fd.zip '*/freedoom1.wad' -d Doom
# iOS does not allow system(), which the engine only uses for desktop error boxes
sed -i.bak -e 's/return system(ZENITY_BINARY.*;/return 0;/' -e 's/system(errorboxpath)/-1/' Sources/Doom/i_system.c && rm Sources/Doom/i_system.c.bak

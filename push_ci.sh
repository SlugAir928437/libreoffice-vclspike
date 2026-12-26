#!/bin/bash
set -e
cd /home/huang/vclspike
git add -A
git -c user.name=FreshingAir -c user.email=hzy2648@outlook.com commit -q -m "ci: build the GTK4 desktop UI APK from GitHub Actions" \
  -m "Add ci/build-gtk4.sh and ci/build-lo-libs.sh so the LO fork's workflow can
build the pixiewood GTK4 runtime and the LibreOffice static libraries for one
ABI. Make the assemble/link/stub scripts relocatable: paths now come from the
script directory plus CORE/G/NDK environment variables instead of hard-coded
/home/huang paths, so CI and local builds share the same scripts."
git log --oneline -1
git push 2>&1 | tail -3

cd /home/huang/core
git add .github/workflows/android-desktop-ui.yml
git -c user.name=FreshingAir -c user.email=hzy2648@outlook.com commit -q -m "ci: add a GTK4 desktop UI Android build workflow" \
  -m "Manually triggered workflow that builds the desktop UI APK: pixiewood GTK4
runtime -> LibreOffice with --enable-gtk4 -> libreoffice-vclspike assemble.sh.
Kept out of the push trigger because one ABI takes hours."
git log --oneline -1
git push origin snapshot-main:main 2>&1 | tail -3

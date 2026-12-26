#!/bin/bash
set -e
cd /home/huang/vclspike
git add -A
git -c user.name=FreshingAir -c user.email=hzy2648@outlook.com commit -q -m "build: add a one-shot build_all.sh (GTK4 -> LO libs -> APK)" \
  -m "build_all.sh picks the ABI, creates the x86_64 tree on demand, skips the GTK
step when the runtime is already installed, reuses config_host.mk when its host
matches (and realigns autogen.input so make does not reconfigure), then runs
assemble.sh and keeps an app-debug-<abi>.apk copy. Only enable ccache when it is
actually installed."
git log --oneline -1
git push 2>&1 | tail -3

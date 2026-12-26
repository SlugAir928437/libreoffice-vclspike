#!/bin/bash
cd /home/huang
LLVM=$HOME/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-addr2line
GTK=/home/huang/gtk/.pixiewood/bin-aarch64/gtk/libgtk-4.so
ls -l "$GTK"
for pc in 0xd3f944 0xd58684 0xd593d4 0xd58d18; do
  echo -n "$pc "
  "$LLVM" -f -C -e "$GTK" "$pc" | tr '\n' ' '
  echo
done

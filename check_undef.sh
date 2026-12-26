#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== undefined dynamic symbols (unique) ==="
$NDKBIN/llvm-readelf --dyn-syms -W "$SO" | awk '$7=="UND" && $8!="" {print $8}' | sed 's/@.*//' | sort -u > /tmp/undef.txt
wc -l < /tmp/undef.txt
echo "=== suspicious (not c++/boost/glib-ish system) ==="
grep -vE '^_Z|^__|^Java_|^std::|^operator|^mem|^str|^pthread|^printf|^f(open|close|read|write)|^malloc|^free|^abort|^exit|^getenv|^setenv|^time|^localtime|^mktime|^clock_gettime|^nanosleep|^dl|^realpath|^opendir|^readdir|^closedir|^stat|^lstat|^fstat|^unlink|^rename|^access|^chmod|^mkdir|^rmdir|^getcwd|^getpwuid|^getuid|^signal|^sigaction|^raise|^fork|^exec' /tmp/undef.txt | head -40

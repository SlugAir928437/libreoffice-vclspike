#!/bin/bash
cd /home/huang/core || exit 1
echo "=== components build ==="
tail -3 /home/huang/lo-build-components.log
echo "=== rdb files ==="
find instdir workdir -name '*.rdb' 2>/dev/null | head -20
echo "=== xcd files ==="
ls workdir/XcdTarget/*.xcd 2>/dev/null | head -20

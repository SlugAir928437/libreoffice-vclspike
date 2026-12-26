#!/bin/bash
cd /home/huang/core || exit 1
echo "=== sed Library.mk 120-175 ==="
sed -n '120,178p' solenv/gbuild/Library.mk
echo "=== workdir files with component in name ==="
ls workdir/ComponentTarget/stoc* 2>/dev/null | head
find workdir/ComponentTarget -name '*component*' -newer workdir/ComponentTarget/vcl.common.component 2>/dev/null | head -5

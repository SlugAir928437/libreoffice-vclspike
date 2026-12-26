#!/bin/bash
cd /home/huang/core/workdir/ComponentTarget || exit 1
for c in configmgr/source/configmgr vcl/vcl.common sfx2/util/sfx framework/util/fwk toolkit/util/tk svtools/util/svt uui/util/uui desktop/lokclipboard svl/util/svl sax/util/sax; do
    if [ -f "$c.component" ]; then echo "OK   $c.component"; else echo "MISS $c.component"; fi
done
echo '=== available components (first 40) ==='
find . -name '*.component' | sort | head -40

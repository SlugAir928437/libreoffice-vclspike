#!/bin/bash
echo "=== ComponentTarget dirs with cxx ==="
find /home/huang/core/workdir/ComponentTarget -name '*_component.cxx' 2>/dev/null | head -10
echo "=== count ==="
find /home/huang/core/workdir/ComponentTarget -name '*_component.cxx' 2>/dev/null | wc -l
echo "=== bootstrap mk ==="
ls /home/huang/core/ure/*.mk 2>/dev/null | head
grep -rn "set_componentfile" /home/huang/core/ure/*.mk 2>/dev/null | head
echo "=== Library.mk componentfile handling ==="
grep -rn "componentfile\|_component" /home/huang/core/solenv/gbuild/Library.mk | head -10

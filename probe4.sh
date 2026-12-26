#!/bin/bash
cd /home/huang/core || exit 1
echo "=== files defining *_component_getFactory ==="
grep -rln "component_getFactory" --include=*.cxx sfx2/ vcl/ desktop/ framework/ stoc/ bootstrap* ure/ cppuhelper/ 2>/dev/null | head -20
echo "=== svt (the one that works) ==="
grep -rn "svt_component_getFactory" --include=*.cxx svtools/ 2>/dev/null | head -5

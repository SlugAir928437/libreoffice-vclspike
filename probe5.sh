#!/bin/bash
cd /home/huang/core || exit 1
grep -rn "bootstrap_component_getFactory\|stocservices_component_getFactory" --include=*.cxx --include=*.mk . 2>/dev/null | head -10
echo "=== ure component files ==="
ls ure/*.component ure/source/*.component 2>/dev/null
echo "=== createcomponent usage in mk for ure ==="
grep -rn "componentfile" ure/ stoc/ 2>/dev/null | head -10

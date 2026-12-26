#!/bin/bash
cd /home/huang/core || exit 1
grep -rn 'BridgeFactory_get_implementation' --include=*.cxx . | head -5
echo '=== context ==='
f=$(grep -rl 'BridgeFactory_get_implementation' --include=*.cxx . | head -1)
echo "file=$f"
grep -n -B12 'BridgeFactory_get_implementation' "$f" | head -40

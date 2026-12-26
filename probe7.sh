#!/bin/bash
cd /home/huang/core || exit 1
grep -rn 'is missing "uri" attribute' --include=*.cxx . | head -5

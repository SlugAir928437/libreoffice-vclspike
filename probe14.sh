#!/bin/bash
cd /home/huang/core || exit 1
echo '=== files defining gcc3_uno_initEnvironment ==='
grep -rln 'gcc3_uno_initEnvironment' --include=*.cxx --include=*.c . | head -10
echo '=== bridges mk ==='
ls bridges/Library_*.mk 2>/dev/null
echo '=== grep in bridges ==='
grep -rn 'uno_initEnvironment' bridges/ --include=*.cxx 2>/dev/null | head -5

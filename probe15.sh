#!/bin/bash
cd /home/huang/core || exit 1
echo '=== cpp_uno mk sources ==='
sed -n '1,50p' bridges/Library_cpp_uno.mk
echo '=== grep uno_initEnvironment in cpp_uno sources ==='
grep -rn 'uno_initEnvironment' bridges/source/cpp_uno/ 2>/dev/null | head -10

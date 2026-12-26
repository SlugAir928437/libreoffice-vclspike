#!/bin/bash
cd /home/huang/core || exit 1
grep -rn 'component_getFactoryHelper' include/ cppuhelper/ 2>/dev/null | head -10
echo '=== ImplementationEntry ==='
grep -rn -B3 -A8 'struct ImplementationEntry' include/cppuhelper/*.hxx 2>/dev/null | head -30

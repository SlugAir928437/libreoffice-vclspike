#!/usr/bin/env python3
# 统计 rdb 里组件的登记方式：uri 形式 vs constructor 形式
import sys
import xml.etree.ElementTree as ET

NS = '{http://openoffice.org/2010/uno-components}'
for path in sys.argv[1:]:
    tree = ET.parse(path)
    root = tree.getroot()
    n_uri = n_ctor = 0
    uris = []
    ctors = []
    for comp in root.findall(NS + 'component'):
        uri = comp.get('uri')
        if uri:
            n_uri += 1
            uris.append(uri)
        for impl in comp.findall(NS + 'implementation'):
            c = impl.get('constructor')
            if c:
                n_ctor += 1
                ctors.append(c)
    print('%s: components=%d (uri=%d) implementations_with_ctor=%d'
          % (path, n_uri + 0, n_uri, n_ctor))
    print('  uris:', uris[:8])
    print('  ctors:', ctors[:8])

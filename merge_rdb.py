#!/usr/bin/env python3
# 把若干个 .component（新格式 XML）合并进 base rdb，输出合并后的 services.rdb
import os
import sys
import xml.etree.ElementTree as ET

NS = 'http://openoffice.org/2010/uno-components'
ET.register_namespace('', NS)
Q = '{%s}' % NS

PROG = os.environ.get('LO_PROG', '/home/huang/core/instdir/program')

base = sys.argv[1]
out = sys.argv[2]
extra = sys.argv[3:]

tree = ET.parse(base)
root = tree.getroot()

have = set()
for comp in root.findall(Q + 'component'):
    key = (comp.get('uri'), comp.get('loader'))
    have.add(key)

added = 0
skipped = 0
for path in extra:
    src = ET.parse(path).getroot()
    for comp in src.findall(Q + 'component'):
        key = (comp.get('uri'), comp.get('loader'))
        if key in have:
            continue
        # 只合并"确实链接进来的库"，否则运行时会去找不存在的组件
        uri = comp.get('uri') or ''
        if uri and not os.path.exists(os.path.join(PROG, uri)):
            skipped += 1
            continue
        have.add(key)
        root.append(comp)
        added += 1

tree.write(out, encoding='UTF-8', xml_declaration=True)
print('merged %d components (skipped %d unlinking) from %d files -> %s'
      % (added, skipped, len(extra), out))

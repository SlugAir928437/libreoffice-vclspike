#!/usr/bin/env python3
# 把 rdb 里 uri 形式的组件改写成 constructor 形式：
# 若该组件下所有 implementation 都有 constructor 属性，则去掉 uri，
# ServiceManager 就会走 constructor map，不再需要 xxx_component_getFactory。
import sys
import xml.etree.ElementTree as ET

NS = 'http://openoffice.org/2010/uno-components'
ET.register_namespace('', NS)

src, dst = sys.argv[1], sys.argv[2]
tree = ET.parse(src)
root = tree.getroot()

dropped = 0
kept = 0
for comp in root.findall('{%s}component' % NS):
    uri = comp.get('uri')
    if not uri:
        continue
    impls = comp.findall('{%s}implementation' % NS)
    if impls and all(i.get('constructor') for i in impls):
        del comp.attrib['uri']
        dropped += 1
    else:
        kept += 1
        missing = [i.get('name') for i in impls if not i.get('constructor')]
        print('keep uri=%s, impls without ctor: %s' % (uri, missing[:5]))

tree.write(dst, encoding='UTF-8', xml_declaration=True)
print('converted=%d kept=%d -> %s' % (dropped, kept, dst))

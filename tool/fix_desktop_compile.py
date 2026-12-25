#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""إصلاح خطأ null-safety في شاشة السيرفر (idempotent)."""

path = "lib/screens/desktop/server_console_screen.dart"
with open(path, encoding="utf-8") as fh:
    text = fh.read()

old = (
    "    final fallbackMenuUrl = firstAddress.isEmpty\n"
    "        ? null\n"
    "        : 'http://$firstAddress:$menuPort/menu${lanServer.requireToken && lanServer.token.isNotEmpty ? '?k=${lanServer.token}' : ''}';\n"
)
new = (
    "    final menuToken = lanServer.token ?? '';\n"
    "    final fallbackMenuUrl = firstAddress.isEmpty\n"
    "        ? null\n"
    "        : 'http://$firstAddress:$menuPort/menu${lanServer.requireToken && menuToken.isNotEmpty ? '?k=$menuToken' : ''}';\n"
)

if "final menuToken = lanServer.token ?? '';" in text:
    print("skip %s" % path)
elif text.count(old) == 1:
    text = text.replace(old, new, 1)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print("fixed %s" % path)
else:
    raise SystemExit("anchor not found: %s" % path)

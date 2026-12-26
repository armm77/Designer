#
# Makefile — Designer
#
# Copyright (C) 2020-2026 Andres Morales
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#

# Only for the make of BSD: GNU make reads GNUmakefile, that has everything.

all install uninstall clean distclean help:
	@command -v gmake >/dev/null 2>&1 || { \
	  echo "Designer is built with GNU make. In FreeBSD: pkg install gmake"; exit 1; }
	@env -u MAKEFLAGS -u MAKELEVEL gmake --no-print-directory -C ${.CURDIR} $@

.PHONY: all install uninstall clean distclean help

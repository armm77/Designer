#!/bin/sh
#
# Copyright (C) 2020-2026 Andres Morales
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# Builds Designer's help for NXTHelpPanel (NEXTSPACE DesktopKit) from
# help.txt: TableOfContents.rtf plus one Tasks/<Name>.rtfd per article.
#
# help.txt format:
#   = Section title              a bold line of the table of contents
#   * Name | Article title       starts an article (Tasks/Name.rtfd)
#   other lines                  paragraphs of the current article;
#                                an empty line separates paragraphs
#
# Usage: sh HelpSource/mkhelp.sh HelpSource/help.txt Help   (or: gmake help)
set -e
src=$1
out=$2
rm -rf "$out/Tasks" "$out/TableOfContents.rtf"
mkdir -p "$out/Tasks"
head='{\rtf0\ansi{\fonttbl\f0\fswiss Helvetica;}
\paperw9840
\paperh8400
\margl120
\margr120
{\colortbl;\red0\green0\blue0;}'
mark=$(printf '\254')
HEAD="$head" MARK="$mark" awk -v out="$out" '
function esc(s) { gsub(/\\/, "\\\\", s); gsub(/{/, "\\{", s); gsub(/}/, "\\}", s); return s }
function closeart() { if (art != "") { print "}" > art; close(art) } art = "" }
BEGIN {
    head = ENVIRON["HEAD"]; mark = ENVIRON["MARK"]
    toc = out "/TableOfContents.rtf"
    print head > toc
    print "\\pard\\tx360\\tx720\\f0\\b0\\fs24" > toc
}
/^= / {
    closeart()
    # As in the help of Workspace, a section title is a link too:
    # it opens the first article of the section.
    heading = substr($0, 3)
    next
}
/^\* / {
    closeart()
    line = substr($0, 3)
    split(line, f, / *\| */)
    file = "Tasks/" f[1] ".rtfd"
    system("mkdir -p \"" out "/" file "\"")
    if (heading != "") {
        print "{{\\NeXTHelpLink" n++ " \\markername ;\\linkFilename " file ";\\linkMarkername ;}" > toc
        print mark "}\\pard\\tx360\\tx720\\f0\\b\\fs24 " esc(heading) "\\b0 \\" > toc
        heading = ""
    }
    print "{{\\NeXTHelpLink" n++ " \\markername ;\\linkFilename " file ";\\linkMarkername ;}" > toc
    print mark "}\\pard\\tx360\\tx720\\f0\\b0\\fs24 \t" esc(f[2]) "\\" > toc
    art = out "/" file "/TXT.rtf"
    print head > art
    print "\\pard\\li360\\f0\\b\\fs36 " esc(f[2]) "\\b0\\fs24 \\" > art
    print "\\" > art
    next
}
art != "" {
    if ($0 == "") { print "\\" > art; print "\\" > art }
    else print esc($0) " " > art
    next
}
END { closeart(); print "}" > toc }
' "$src"

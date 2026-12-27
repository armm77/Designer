#
# GNUmakefile — Designer
#
# Copyright (C) 2020-2026 Andres Morales
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# ARC build (Automatic Reference Counting)
#
# Build:        gmake
# Install:      gmake install
# Clean:        gmake clean
#

GNUSTEP_INSTALLATION_DOMAIN = LOCAL

# Without the environment of GNUstep it is loaded (GNUstep.sh) and gmake runs
# again with it.
ifeq ($(GNUSTEP_MAKEFILES),)

# Only once: if it is still empty after GNUstep.sh, gmake must not call itself again.
ifneq ($(GNUSTEP_SH_LOADED),)
  $(error GNUSTEP_MAKEFILES is empty, also after loading GNUstep.sh. Do not give it empty to gmake)
endif

GNUSTEP_SH := $(firstword $(wildcard $(addsuffix /GNUstep.sh,/Developer/Makefiles \
  /usr/NextSpace/Makefiles /usr/local/NextSpace/Makefiles)))
ifeq ($(GNUSTEP_SH),)
  $(error GNUstep was not found. Install NEXTSPACE (https://github.com/trunkmaster/nextspace), \
    or load its GNUstep.sh before gmake)
endif

GOALS := $(if $(MAKECMDGOALS),$(MAKECMDGOALS),all)
.PHONY: $(GOALS) with-gnustep
$(GOALS): with-gnustep ; 
with-gnustep:
	@. $(GNUSTEP_SH) && GNUSTEP_SH_LOADED=yes $(MAKE) --no-print-directory $(MAKECMDGOALS)

else

include $(GNUSTEP_MAKEFILES)/common.make

VERSION      = 0.1.0
PACKAGE_NAME = Designer
APP_NAME     = Designer

Designer_PRINCIPAL_CLASS = NSApplication

Designer_HEADER_FILES = \
	Source/DSAppDelegate.h \
	Source/DSClassInfo.h \
	Source/DSConnectionTracker.h \
	Source/DSListView.h \
	Source/DSClassesView.h \
	Source/DSResourcesView.h \
	Source/DSWaveformView.h \
	Source/DSMenuEditor.h \
	Source/DSNibImport.h \
	Source/DSTypedStream.h \
	Source/DSDocument.h \
	Source/DSDocumentWindowController.h \
	Source/DSEditorOverlay.h \
	Source/DSGrid.h \
	Source/DSGuides.h \
	Source/DSFormatters.h \
	Source/DSGormArchive.h \
	Source/DSIcons.h \
	Source/DSInfoPanel.h \
	Source/DSInspectorController.h \
	Source/DSInspectorSpecs.h \
	Source/DSObjectsView.h \
	Source/DSPaletteController.h \
	Source/DSPaletteItems.h \
	Source/DSPlaceholders.h \
	Source/DSXWindow.h

Designer_OBJC_FILES = \
	Source/main.m \
	Source/DSAppDelegate.m \
	Source/DSClassInfo.m \
	Source/DSConnectionTracker.m \
	Source/DSListView.m \
	Source/DSCommands.m \
	Source/DSPanels.m \
	Source/DSScroller.m \
	Source/DSClassesView.m \
	Source/DSResourcesView.m \
	Source/DSWaveformView.m \
	Source/DSMenuEditor.m \
	Source/DSNibImport.m \
	Source/DSTypedStream.m \
	Source/DSDocument.m \
	Source/DSDocumentWindowController.m \
	Source/DSEditorOverlay.m \
	Source/DSGrid.m \
	Source/DSGuides.m \
	Source/DSFormatters.m \
	Source/DSGormArchive.m \
	Source/DSIcons.m \
	Source/DSInfoPanel.m \
	Source/DSInspectorController.m \
	Source/DSInspectorSpecs.m \
	Source/DSObjectsView.m \
	Source/DSPaletteController.m \
	Source/DSPaletteItems.m \
	Source/DSPlaceholders.m

# X11: the connection marks are override-redirect windows.
Designer_C_FILES = \
	Source/DSXWindow.c

# The application icon and the drawing of the Info Panel; and optional artwork
# (not in the repository): every TIFF in NeXTImages/.
# nib.tiff, the icon of the application, must hold one colour image with alpha (RGBA):
# the published libwraster of NEXTSPACE overruns its memory with another one, and
# Workspace ends when the application is opened with a double click.
Designer_RESOURCE_FILES = $(wildcard Resources/*.tiff) \
	$(filter-out %/nib.tiff,$(wildcard NeXTImages/*.tiff)) Help
Designer_APPLICATION_ICON = nib.tiff

-include GNUmakefile.preamble

include $(GNUSTEP_MAKEFILES)/application.make

-include GNUmakefile.postamble

endif # GNUSTEP_MAKEFILES

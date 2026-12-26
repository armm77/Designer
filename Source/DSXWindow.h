/*
   Project: Designer
   Module:  DSXWindow

   Copyright (C) 2020-2026 Andres Morales

   X11 helpers for the marks of a connection (see DSConnectionTracker).
   Kept apart so that the X headers do not meet the AppKit ones.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#ifndef DSXWINDOW_H
#define DSXWINDOW_H

/// Makes an X window override-redirect, so that the window manager leaves
/// it alone: no frame, no focus and no minimum size (a 2-pixel line stays
/// 2 pixels). Call it while the window is not on screen.
void DSXSetOverrideRedirect(void *display, unsigned long window);

/// Gives an X window a black or white background, which the X server paints
/// itself whenever the window is mapped or resized.
void DSXSetBackground(void *display, unsigned long window, int white);

/// Makes an X window round: a circle as wide as the window (SHAPE extension).
void DSXSetRoundShape(void *display, unsigned long window, int diameter);

/// Puts an X window above its siblings (GNUstep does not restack an
/// override-redirect window that is already on screen).
void DSXRaise(void *display, unsigned long window);

/// A round override-redirect X window of its own, black or white, painted by
/// the X server alone (no GNUstep drawing): the dot of a connection.
unsigned long DSXCreateDisc(void *display, int diameter, int white);
/// Shows the disc with its lower left corner at a point of the GNUstep screen
/// (origin at the bottom), above every window.
void DSXShowDisc(void *display, unsigned long window, int x, int y, int diameter);
void DSXHideDisc(void *display, unsigned long window);

#endif

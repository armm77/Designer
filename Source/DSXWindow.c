/*
   Project: Designer
   Module:  DSXWindow

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#include <X11/Xlib.h>
#include <X11/extensions/shape.h>
#include "DSXWindow.h"

void DSXSetOverrideRedirect(void *display, unsigned long window) {
    if (!display || !window) return;
    XSetWindowAttributes attributes;
    attributes.override_redirect = True;
    XChangeWindowAttributes((Display *)display, (Window)window, CWOverrideRedirect, &attributes);
}

void DSXSetBackground(void *display, unsigned long window, int white) {
    if (!display || !window) return;
    Display *dpy = (Display *)display;
    XSetWindowAttributes attributes;
    attributes.background_pixel = white ? WhitePixel(dpy, DefaultScreen(dpy))
                                        : BlackPixel(dpy, DefaultScreen(dpy));
    XChangeWindowAttributes(dpy, (Window)window, CWBackPixel, &attributes);
}

void DSXSetRoundShape(void *display, unsigned long window, int diameter) {
    if (!display || !window || diameter < 1) return;
    Display *dpy = (Display *)display;
    Pixmap mask = XCreatePixmap(dpy, (Window)window, diameter, diameter, 1);
    GC gc = XCreateGC(dpy, mask, 0, NULL);
    XSetForeground(dpy, gc, 0);
    XFillRectangle(dpy, mask, gc, 0, 0, diameter, diameter);
    XSetForeground(dpy, gc, 1);
    XFillArc(dpy, mask, gc, 0, 0, diameter, diameter, 0, 360 * 64);
    XShapeCombineMask(dpy, (Window)window, ShapeBounding, 0, 0, mask, ShapeSet);
    XFreeGC(dpy, gc);
    XFreePixmap(dpy, mask);
}

void DSXRaise(void *display, unsigned long window) {
    if (!display || !window) return;
    XRaiseWindow((Display *)display, (Window)window);
}

unsigned long DSXCreateDisc(void *display, int diameter, int white) {
    if (!display || diameter < 1) return 0;
    Display *dpy = (Display *)display;
    int screen = DefaultScreen(dpy);
    XSetWindowAttributes attributes;
    attributes.override_redirect = True;
    attributes.background_pixel = white ? WhitePixel(dpy, screen) : BlackPixel(dpy, screen);
    Window window = XCreateWindow(dpy, RootWindow(dpy, screen), 0, 0, diameter, diameter, 0,
                                  CopyFromParent, InputOutput, CopyFromParent,
                                  CWOverrideRedirect | CWBackPixel, &attributes);
    DSXSetRoundShape(dpy, window, diameter);
    // No input: clicks go through to the icon under the dot.
    XShapeCombineRectangles(dpy, window, ShapeInput, 0, 0, NULL, 0, ShapeSet, Unsorted);
    return (unsigned long)window;
}

void DSXShowDisc(void *display, unsigned long window, int x, int y, int diameter) {
    if (!display || !window) return;
    Display *dpy = (Display *)display;
    int top = DisplayHeight(dpy, DefaultScreen(dpy)) - y - diameter;
    XMoveWindow(dpy, (Window)window, x, top);
    XMapRaised(dpy, (Window)window);
    XFlush(dpy);
}

void DSXHideDisc(void *display, unsigned long window) {
    if (!display || !window) return;
    XUnmapWindow((Display *)display, (Window)window);
    XFlush((Display *)display);
}

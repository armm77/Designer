/*
   Project: Designer
   Module:  DSIcons

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSIcons.h"

NSString *const DSIconOwner          = @"owner";
NSString *const DSIconOwnerApplication = @"owner-application";
NSString *const DSIconFirstResponder = @"first";
NSString *const DSIconObject         = @"object";
NSString *const DSIconWindow         = @"window";
NSString *const DSIconPanel          = @"panel";
NSString *const DSIconMenu           = @"menu";
NSString *const DSIconPaletteWindows = @"palette-windows";
NSString *const DSIconPaletteViews   = @"palette-views";
NSString *const DSIconPaletteMenus   = @"palette-menus";
NSString *const DSIconPaletteTabulation = @"palette-tabulation";
NSString *const DSIconPaletteData    = @"palette-data";
NSString *const DSIconPaletteMore    = @"palette-more";
NSString *const DSIconPaletteWindowItem = @"palette-window-item";
NSString *const DSIconPalettePanelItem  = @"palette-panel-item";
NSString *const DSIconPaletteObjectItem = @"palette-object-item";
NSString *const DSIconImage          = @"image";
NSString *const DSIconSound          = @"sound";
NSString *const DSIconClass          = @"class";

// Optional artwork installed in the application bundle (see NeXTImages/
// in the source tree); the drawn icons are used when it is missing.
static NSDictionary<NSString *, NSString *> *DSArtworkNames(void) {
    static NSDictionary *names;
    if (!names) {
        names = @{
            @"owner" : @"object_nib", @"owner-application" : @"application_nib", @"first" : @"firstresponder_nib",
            @"object" : @"object_nib", @"window" : @"window_nib",
            @"panel" : @"window_nib", @"menu" : @"menu_nib",
            @"palette-windows" : @"IBWindowsPalette", @"palette-views" : @"IBViewsPalette",
            @"palette-menus" : @"IBMenusPalette",
            @"palette-tabulation" : @"IBTabulationViewsPalette",
            @"palette-data" : @"IBDataViewsPalette", @"palette-more" : @"IBDynamicPalette",
            @"palette-window-item" : @"IBWindow", @"palette-panel-item" : @"IBPanel",
            @"palette-object-item" : @"ObjectPalette",
            @"image" : @"image_nib", @"sound" : @"sound_nib",
            @"class" : @"object_nib",
        };
    }
    return names;
}

static const CGFloat kIconSize = 48.0;

// ── Drawing helpers ───────────────────────────────────────────────────────────

// An isometric cube; `dashed` draws its edges dashed (First Responder).
static void DSDrawCube(NSRect r, NSColor *face, BOOL dashed) {
    CGFloat s = MIN(r.size.width, r.size.height) * 0.62;
    CGFloat d = s * 0.38;                       // depth offset
    NSPoint o = NSMakePoint(NSMidX(r) - (s + d) / 2.0, NSMidY(r) - (s + d) / 2.0);

    NSBezierPath *front = [NSBezierPath bezierPathWithRect:NSMakeRect(o.x, o.y, s, s)];
    NSBezierPath *top = [NSBezierPath bezierPath];
    [top moveToPoint:NSMakePoint(o.x, o.y + s)];
    [top lineToPoint:NSMakePoint(o.x + d, o.y + s + d)];
    [top lineToPoint:NSMakePoint(o.x + s + d, o.y + s + d)];
    [top lineToPoint:NSMakePoint(o.x + s, o.y + s)];
    [top closePath];
    NSBezierPath *side = [NSBezierPath bezierPath];
    [side moveToPoint:NSMakePoint(o.x + s, o.y)];
    [side lineToPoint:NSMakePoint(o.x + s + d, o.y + d)];
    [side lineToPoint:NSMakePoint(o.x + s + d, o.y + s + d)];
    [side lineToPoint:NSMakePoint(o.x + s, o.y + s)];
    [side closePath];

    if (!dashed) {
        [face set];
        [front fill];
        [[face highlightWithLevel:0.4] set];
        [top fill];
        [[face shadowWithLevel:0.35] set];
        [side fill];
    }
    [[NSColor blackColor] set];
    for (NSBezierPath *p in @[ front, top, side ]) {
        [p setLineWidth:1.0];
        if (dashed) {
            CGFloat pattern[2] = { 3.0, 2.0 };
            [p setLineDash:pattern count:2 phase:0];
        }
        [p stroke];
    }
}

// A small window with a black title bar; `panel` draws a thinner bar.
static void DSDrawWindow(NSRect r, BOOL panel) {
    NSRect w = NSInsetRect(r, 6, 9);
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(w);
    CGFloat bar = panel ? 5 : 8;
    [[NSColor blackColor] set];
    NSRectFill(NSMakeRect(w.origin.x, NSMaxY(w) - bar, w.size.width, bar));
    NSFrameRect(w);
    [[NSColor whiteColor] set];
    NSRectFill(NSMakeRect(w.origin.x + 1, w.origin.y + 1, w.size.width - 2, 1));
    if (!panel) {
        // resize bar
        [[NSColor blackColor] set];
        NSRectFill(NSMakeRect(w.origin.x, w.origin.y + 3, w.size.width, 1));
    }
}

static void DSDrawMenu(NSRect r) {
    NSRect m = NSMakeRect(NSMidX(r) - 11, r.origin.y + 6, 22, r.size.height - 12);
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(m);
    [[NSColor blackColor] set];
    NSRectFill(NSMakeRect(m.origin.x, NSMaxY(m) - 6, m.size.width, 6));
    NSFrameRect(m);
    for (int i = 1; i <= 4; i++) {
        CGFloat y = NSMaxY(m) - 6 - i * 7;
        NSRectFill(NSMakeRect(m.origin.x, y, m.size.width, 1));
        NSRectFill(NSMakeRect(m.origin.x + 3, y + 3, 10, 1));
    }
}

static void DSDrawViewsPalette(NSRect r) {
    NSRect b = NSMakeRect(r.origin.x + 8, NSMidY(r) + 2, 32, 12);
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(b);
    [[NSColor whiteColor] set];
    NSRectFill(NSMakeRect(b.origin.x, NSMaxY(b) - 1, b.size.width, 1));
    NSRectFill(NSMakeRect(b.origin.x, b.origin.y, 1, b.size.height));
    [[NSColor blackColor] set];
    NSRectFill(NSMakeRect(b.origin.x, b.origin.y, b.size.width, 1));
    NSRectFill(NSMakeRect(NSMaxX(b) - 1, b.origin.y, 1, b.size.height));
    NSRect f = NSMakeRect(r.origin.x + 8, NSMidY(r) - 14, 32, 10);
    [[NSColor whiteColor] set];
    NSRectFill(f);
    [[NSColor darkGrayColor] set];
    NSFrameRect(f);
}

@implementation DSIcons

+ (NSImage *)artworkNamed:(NSString *)name {
    NSString *path = [[NSBundle mainBundle] pathForResource:name ofType:@"tiff"];
    return path ? [[NSImage alloc] initWithContentsOfFile:path] : [NSImage imageNamed:name];
}

+ (NSImage *)iconNamed:(NSString *)name {
    static NSMutableDictionary<NSString *, NSImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSImage *image = cache[name];
    if (image) return image;

    NSString *artwork = DSArtworkNames()[name];
    image = artwork ? [DSIcons artworkNamed:artwork] : nil;
    if (image) {
        cache[name] = image;
        return image;
    }

    NSRect r = NSMakeRect(0, 0, kIconSize, kIconSize);
    image = [[NSImage alloc] initWithSize:r.size];
    [image lockFocus];
    if ([name isEqualToString:DSIconOwner] || [name isEqualToString:DSIconOwnerApplication]) {
        DSDrawCube(r, [NSColor colorWithCalibratedRed:0.55 green:0.62 blue:0.78 alpha:1], NO);
    } else if ([name isEqualToString:DSIconFirstResponder]) {
        DSDrawCube(r, [NSColor clearColor], YES);
    } else if ([name isEqualToString:DSIconObject]) {
        DSDrawCube(r, [NSColor colorWithCalibratedWhite:0.6 alpha:1], NO);
    } else if ([name isEqualToString:DSIconWindow]) {
        DSDrawWindow(r, NO);
    } else if ([name isEqualToString:DSIconPanel]) {
        DSDrawWindow(r, YES);
    } else if ([name isEqualToString:DSIconMenu]) {
        DSDrawMenu(r);
    } else if ([name isEqualToString:DSIconPaletteWindows]) {
        DSDrawWindow(NSInsetRect(r, 2, 2), NO);
    } else if ([name isEqualToString:DSIconPaletteWindowItem]) {
        DSDrawWindow(r, NO);
    } else if ([name isEqualToString:DSIconPalettePanelItem]) {
        DSDrawWindow(r, YES);
    } else if ([name isEqualToString:DSIconPaletteObjectItem] || [name isEqualToString:DSIconClass]) {
        DSDrawCube(r, [NSColor colorWithCalibratedWhite:0.6 alpha:1], NO);
    } else if ([name isEqualToString:DSIconPaletteMenus]) {
        DSDrawMenu(r);
    } else if ([name isEqualToString:DSIconPaletteTabulation] || [name isEqualToString:DSIconPaletteData] || [name isEqualToString:DSIconPaletteMore]) {
        DSDrawViewsPalette(r);
    } else if ([name isEqualToString:DSIconImage] || [name isEqualToString:DSIconSound]) {
        DSDrawWindow(NSInsetRect(r, 6, 6), YES);
    } else if ([name isEqualToString:DSIconPaletteViews]) {
        DSDrawViewsPalette(r);
    }
    [image unlockFocus];
    cache[name] = image;
    return image;
}

@end

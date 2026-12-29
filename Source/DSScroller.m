/*
   Project: Designer
   Module:  DSScroller

   Copyright (C) 2020-2026 Andres Morales

   The groove of the scrollers and the sliders. The theme of NEXTSPACE draws it
   only with the cairo backend: with another one nothing did, and what the knob
   was before stayed there.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static NSBitmapImageRep *DSGroove(NSInteger width, NSInteger height) {
    static NSBitmapImageRep *last;
    if ([last pixelsWide] == width && [last pixelsHigh] == height) return last;
    last = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height bitsPerSample:8
                                              samplesPerPixel:3 hasAlpha:NO isPlanar:NO
                                               colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:width * 3 bitsPerPixel:24];
    unsigned char *data = [last bitmapData];
    for (NSInteger y = 0; y < height; y++) {
        for (NSInteger x = 0; x < width; x++) memset(data + (y * width + x) * 3, (x + y) % 2 ? 0xaa : 0x55, 3);
    }
    return last;
}

static void DSDrawGroove(NSRect rect) {
    if (NSIsEmptyRect(rect) || [[[NSGraphicsContext currentContext] className] isEqualToString:@"CairoContext"]) return;
    rect = NSIntegralRect(rect);
    [DSGroove((NSInteger)NSWidth(rect), (NSInteger)NSHeight(rect)) drawInRect:rect];
}

@interface NSScroller (DSGroove)
@end

@implementation NSScroller (DSGroove)

+ (void)load {
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(drawKnobSlotInRect:highlight:)),
                                   class_getInstanceMethod(self, @selector(ds_drawKnobSlotInRect:highlight:)));
}

- (void)ds_drawKnobSlotInRect:(NSRect)rect highlight:(BOOL)flag {
    DSDrawGroove(rect);
    [self ds_drawKnobSlotInRect:rect highlight:flag];    // that of GNUstep and the theme
}

@end

@interface NSSliderCell (DSGroove)
@end

@implementation NSSliderCell (DSGroove)

+ (void)load {
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(drawBarInside:flipped:)),
                                   class_getInstanceMethod(self, @selector(ds_drawBarInside:flipped:)));
}

- (void)ds_drawBarInside:(NSRect)rect flipped:(BOOL)flipped {
    DSDrawGroove(rect);
    [self ds_drawBarInside:rect flipped:flipped];
}

@end

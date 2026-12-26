/*
   Project: Designer
   Module:  DSGuides

   Copyright (C) 2020-2026 Andres Morales

   The guide lines of the views being moved, resized or added: they show when
   an edge or the center is in line with another view, or with the center of
   what holds them, and the view snaps to them.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The parts of a rectangle that are lined up, along each axis.
typedef NS_OPTIONS(NSUInteger, DSGuideParts) {
    DSGuideMin    = 1 << 0,    // left or bottom edge
    DSGuideCenter = 1 << 1,
    DSGuideMax    = 1 << 2,    // right or top edge
    DSGuideAll    = 7,
};

@interface DSGuides : NSObject

+ (BOOL)isOn;
+ (void)setOn:(BOOL)flag;

/// `others` are the rectangles of the views to line up with; `container`, of what holds them.
- (instancetype)initWithRects:(NSArray<NSValue *> *)others container:(NSRect)container;

/// How far those parts of `rect` have to move to reach the nearest lines; zero where none is near.
- (NSSize)offsetForRect:(NSRect)rect horizontal:(DSGuideParts)horizontal vertical:(DSGuideParts)vertical;

/// Finds the lines `rect` is on: -draw draws them.
- (void)showForRect:(NSRect)rect horizontal:(DSGuideParts)horizontal vertical:(DSGuideParts)vertical;
- (void)draw;

@end

NS_ASSUME_NONNULL_END

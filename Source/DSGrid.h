/*
   Project: Designer
   Module:  DSGrid

   Copyright (C) 2020-2026 Andres Morales

   The grid the views snap to and the Alignment panel, as in Interface Builder
   (Format ▸ Align). They are kept in the user's defaults.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The part of a view that goes on the grid, and on the line of a row or column.
typedef NS_ENUM(NSInteger, DSGridReference) {
    DSGridLeftBottom = 0,
    DSGridCenters,
    DSGridRightTop,
};

@interface DSGrid : NSObject

/// Whether views snap to the grid when they are moved, resized or added.
+ (BOOL)isOn;
+ (void)setOn:(BOOL)flag;
/// Whether the windows being edited show it.
+ (BOOL)isVisible;
+ (void)setVisible:(BOOL)flag;
+ (NSInteger)spacing;
+ (DSGridReference)reference;

/// The point of the grid nearest to `value`.
+ (CGFloat)snap:(CGFloat)value;
/// How far `rect` has to move for its reference point to be on the grid.
+ (NSSize)offsetForRect:(NSRect)rect;

/// Draws the points of the grid that are in `rect` and in none of `covered`.
+ (void)drawInRect:(NSRect)rect except:(nullable NSArray<NSValue *> *)covered;

+ (void)showPanel;

@end

NS_ASSUME_NONNULL_END

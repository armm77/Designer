/*
   Project: Designer
   Module:  DSGuides

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSGuides.h"

static NSString *const DSGuidesOffDefault = @"DSGuidesOff";

enum { kReach = 4 };                  // from how far a view snaps
static const CGFloat kBeyond = 6.0;   // how much a line goes past the views

// The same code serves both axes: x for the vertical lines, y for the horizontal.
static CGFloat DSLow(NSRect r, BOOL y)  { return y ? NSMinY(r) : NSMinX(r); }
static CGFloat DSHigh(NSRect r, BOOL y) { return y ? NSMaxY(r) : NSMaxX(r); }

static CGFloat DSPosition(NSRect r, DSGuideParts part, BOOL y) {
    if (part == DSGuideMin) return DSLow(r, y);
    if (part == DSGuideMax) return DSHigh(r, y);
    // Whole coordinates: an odd side leaves its center half a point off.
    return floor((DSLow(r, y) + DSHigh(r, y)) / 2);
}

static const DSGuideParts kParts[3] = { DSGuideMin, DSGuideMax, DSGuideCenter };

@implementation DSGuides {
    NSArray<NSValue *> *_others;
    NSRect _container;
    NSMutableArray<NSValue *> *_lines;
}

+ (BOOL)isOn { return ![[NSUserDefaults standardUserDefaults] boolForKey:DSGuidesOffDefault]; }

+ (void)setOn:(BOOL)flag {
    [[NSUserDefaults standardUserDefaults] setBool:!flag forKey:DSGuidesOffDefault];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (instancetype)initWithRects:(NSArray<NSValue *> *)others container:(NSRect)container {
    if ((self = [super init])) {
        _others = [others copy];
        _container = container;
        _lines = [NSMutableArray array];
    }
    return self;
}

// The nearest line, but more lines at once pull from farther: a field goes with
// the other fields of its row, and not with the sign between them.
- (CGFloat)_offsetForRect:(NSRect)rect parts:(DSGuideParts)parts y:(BOOL)y {
    enum { kSteps = 2 * kReach + 1 };
    int found[kSteps] = { 0 };
    for (int i = 0; i < 3; i++) {
        if (!(parts & kParts[i])) continue;
        CGFloat position = DSPosition(rect, kParts[i], y);
        for (NSUInteger n = 0; n <= [_others count]; n++) {
            BOOL last = n == [_others count];
            if (last && kParts[i] != DSGuideCenter) continue;
            NSRect other = last ? _container : [_others[n] rectValue];
            CGFloat offset = round(DSPosition(other, kParts[i], y) - position);
            if (fabs(offset) <= kReach) found[(int)(offset + kReach)]++;
        }
    }
    CGFloat best = 0, bestScore = -INFINITY;
    for (int step = 0; step < kSteps; step++) {
        if (!found[step]) continue;
        CGFloat offset = step - kReach, score = 2 * found[step] - fabs(offset);
        if (score > bestScore) {
            best = offset;
            bestScore = score;
        }
    }
    return best;
}

- (NSSize)offsetForRect:(NSRect)rect horizontal:(DSGuideParts)horizontal vertical:(DSGuideParts)vertical {
    return NSMakeSize([self _offsetForRect:rect parts:horizontal y:NO],
                      [self _offsetForRect:rect parts:vertical y:YES]);
}

- (void)_addLinesForRect:(NSRect)rect parts:(DSGuideParts)parts y:(BOOL)y {
    NSUInteger before = [_lines count];
    for (int i = 0; i < 3; i++) {
        DSGuideParts part = kParts[i];
        if (!(parts & part)) continue;
        // Between the lines of both edges the one of the center says nothing new.
        if (part == DSGuideCenter && [_lines count] == before + 2) continue;
        CGFloat position = DSPosition(rect, part, y);
        // Along the line: from the first to the last of the views that are on it.
        CGFloat from = DSLow(rect, !y), to = DSHigh(rect, !y);
        BOOL found = NO;
        for (NSValue *value in _others) {
            NSRect other = [value rectValue];
            if (fabs(DSPosition(other, part, y) - position) >= 0.5) continue;
            found = YES;
            from = MIN(from, DSLow(other, !y));
            to = MAX(to, DSHigh(other, !y));
        }
        from -= kBeyond;
        to += kBeyond;
        if (part == DSGuideCenter && fabs(DSPosition(_container, part, y) - position) < 0.5) {
            found = YES;
            from = DSLow(_container, !y);
            to = DSHigh(_container, !y);
        }
        if (!found) continue;
        // On the last points of the view, and not on the first ones after it.
        if (part == DSGuideMax) position -= 1;
        NSRect line = y ? NSMakeRect(from, position, to - from, 1) : NSMakeRect(position, from, 1, to - from);
        [_lines addObject:[NSValue valueWithRect:NSIntegralRect(line)]];
    }
}

- (void)showForRect:(NSRect)rect horizontal:(DSGuideParts)horizontal vertical:(DSGuideParts)vertical {
    [_lines removeAllObjects];
    [self _addLinesForRect:rect parts:horizontal y:NO];
    [self _addLinesForRect:rect parts:vertical y:YES];
}

- (void)draw {
    [[NSColor colorWithCalibratedRed:0.1 green:0.2 blue:0.9 alpha:1] set];
    for (NSValue *line in _lines) NSRectFill([line rectValue]);
}

@end

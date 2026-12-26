/*
   Project: Designer
   Module:  DSGrid

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSGrid.h"
#import "DSDocument.h"
#import "DSEditorOverlay.h"

static NSString *const DSGridOnDefault        = @"DSGridOn";
static NSString *const DSGridVisibleDefault   = @"DSGridVisible";
static NSString *const DSGridSpacingDefault   = @"DSGridSpacing";
static NSString *const DSGridReferenceDefault = @"DSGridReference";

static const NSInteger kDefaultSpacing = 8, kMinSpacing = 2, kMaxSpacing = 50;

// The sample of the grid in the panel.
@interface DSGridSample : NSView
@end

@implementation DSGridSample

- (BOOL)isOpaque { return YES; }

- (void)drawRect:(NSRect)dirty {
    NSDrawGrayBezel([self bounds], [self bounds]);
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *inside = [NSAffineTransform transform];
    [inside translateXBy:2 yBy:2];
    [inside concat];
    [DSGrid drawInRect:NSMakeRect(0, 0, NSWidth([self bounds]) - 4, NSHeight([self bounds]) - 4)
                except:nil];
    [NSGraphicsContext restoreGraphicsState];
}

@end

@implementation DSGrid

static NSPanel *gPanel;
static NSMatrix *gReference;
static DSGridSample *gSample;
static NSSlider *gSlider;
static NSTextField *gField;

static NSUserDefaults *DSDefaults(void) { return [NSUserDefaults standardUserDefaults]; }

+ (void)_changed {
    [DSDefaults() synchronize];
    [gSample setNeedsDisplay:YES];
    for (DSDocument *document in [[NSDocumentController sharedDocumentController] documents]) {
        for (NSWindow *window in [document windows]) {
            [[document overlayForWindow:window] setNeedsDisplay:YES];
        }
    }
}

+ (BOOL)isOn {
    // Before there was a menu for it, a spacing in the Preferences turned it on.
    if ([DSDefaults() objectForKey:DSGridOnDefault] == nil) {
        return [DSDefaults() integerForKey:DSGridSpacingDefault] > 1;
    }
    return [DSDefaults() boolForKey:DSGridOnDefault];
}

+ (void)setOn:(BOOL)flag {
    [DSDefaults() setBool:flag forKey:DSGridOnDefault];
    [self _changed];
}

+ (BOOL)isVisible { return [DSDefaults() boolForKey:DSGridVisibleDefault]; }

+ (void)setVisible:(BOOL)flag {
    [DSDefaults() setBool:flag forKey:DSGridVisibleDefault];
    [self _changed];
}

+ (NSInteger)spacing {
    NSInteger spacing = [DSDefaults() integerForKey:DSGridSpacingDefault];
    return spacing < kMinSpacing ? kDefaultSpacing : MIN(spacing, kMaxSpacing);
}

+ (DSGridReference)reference {
    NSInteger reference = [DSDefaults() integerForKey:DSGridReferenceDefault];
    return reference < DSGridLeftBottom || reference > DSGridRightTop ? DSGridLeftBottom : reference;
}

+ (CGFloat)snap:(CGFloat)value {
    CGFloat spacing = [self spacing];
    return round(value / spacing) * spacing;
}

+ (NSSize)offsetForRect:(NSRect)rect {
    NSPoint p = rect.origin;
    if ([self reference] == DSGridCenters) {
        // A view keeps whole coordinates: an odd side leaves its center half a point off.
        p.x += floor(NSWidth(rect) / 2);
        p.y += floor(NSHeight(rect) / 2);
    } else if ([self reference] == DSGridRightTop) {
        p = NSMakePoint(NSMaxX(rect), NSMaxY(rect));
    }
    return NSMakeSize([self snap:p.x] - p.x, [self snap:p.y] - p.y);
}

+ (void)drawInRect:(NSRect)rect except:(NSArray<NSValue *> *)covered {
    enum { kBatch = 256 };
    NSRect points[kBatch];
    NSInteger count = 0, spacing = [self spacing];
    [[NSColor darkGrayColor] set];
    for (CGFloat y = ceil(NSMinY(rect) / spacing) * spacing; y < NSMaxY(rect); y += spacing) {
        for (CGFloat x = ceil(NSMinX(rect) / spacing) * spacing; x < NSMaxX(rect); x += spacing) {
            BOOL hidden = NO;
            for (NSValue *value in covered) {
                if (NSPointInRect(NSMakePoint(x + 0.5, y + 0.5), [value rectValue])) {
                    hidden = YES;
                    break;
                }
            }
            if (hidden) continue;
            points[count++] = NSMakeRect(x, y, 1, 1);
            if (count == kBatch) {
                NSRectFillList(points, count);
                count = 0;
            }
        }
    }
    if (count) NSRectFillList(points, count);
}

#pragma mark - Panel

+ (void)_referenceChanged:(id)sender {
    [DSDefaults() setInteger:[gReference selectedRow] forKey:DSGridReferenceDefault];
    [self _changed];
}

+ (void)_spacingChanged:(id)sender {
    NSInteger spacing = MAX(kMinSpacing, MIN(kMaxSpacing, [sender integerValue]));
    // Asked before the spacing changes: see +isOn.
    BOOL on = [self isOn];
    [DSDefaults() setInteger:spacing forKey:DSGridSpacingDefault];
    [DSDefaults() setBool:on forKey:DSGridOnDefault];
    [gSlider setIntegerValue:spacing];
    [gField setIntegerValue:spacing];
    [self _changed];
}

+ (void)showPanel {
    if (!gPanel) {
        gPanel = [[NSPanel alloc] initWithContentRect:NSMakeRect(110, 370, 210, 235)
                                            styleMask:NSTitledWindowMask | NSClosableWindowMask
                                              backing:NSBackingStoreBuffered defer:NO];
        [gPanel setTitle:@"Alignment"];
        [gPanel setReleasedWhenClosed:NO];
        [gPanel setBecomesKeyOnlyIfNeeded:YES];
        NSView *content = [gPanel contentView];

        NSBox *align = [[NSBox alloc] initWithFrame:NSMakeRect(6, 153, 198, 77)];
        [align setTitle:@"Align"];
        [content addSubview:align];
        NSBox *grid = [[NSBox alloc] initWithFrame:NSMakeRect(6, 8, 198, 143)];
        [grid setTitle:@"Grid"];
        [content addSubview:grid];

        NSButtonCell *radio = [[NSButtonCell alloc] init];
        [radio setButtonType:NSRadioButton];
        [radio setBordered:NO];
        [radio setAlignment:NSLeftTextAlignment];
        gReference = [[NSMatrix alloc] initWithFrame:NSMakeRect(26, 157, 172, 57)
                                                mode:NSRadioModeMatrix prototype:radio
                                        numberOfRows:3 numberOfColumns:1];
        [gReference setCellSize:NSMakeSize(172, 19)];
        [gReference setIntercellSpacing:NSZeroSize];
        [[gReference cellAtRow:0 column:0] setTitle:@"Left edges / Bottom edges"];
        [[gReference cellAtRow:1 column:0] setTitle:@"Centers"];
        [[gReference cellAtRow:2 column:0] setTitle:@"Right edges / Top edges"];
        [gReference setTarget:self];
        [gReference setAction:@selector(_referenceChanged:)];
        [content addSubview:gReference];

        gSample = [[DSGridSample alloc] initWithFrame:NSMakeRect(27, 44, 152, 89)];
        [content addSubview:gSample];
        gSlider = [[NSSlider alloc] initWithFrame:NSMakeRect(28, 19, 108, 16)];
        [gSlider setMinValue:kMinSpacing];
        [gSlider setMaxValue:kMaxSpacing];
        [gSlider setContinuous:YES];
        [gSlider setTarget:self];
        [gSlider setAction:@selector(_spacingChanged:)];
        [content addSubview:gSlider];
        gField = [[NSTextField alloc] initWithFrame:NSMakeRect(139, 16, 40, 21)];
        [gField setTarget:self];
        [gField setAction:@selector(_spacingChanged:)];
        [content addSubview:gField];
    }
    [gReference selectCellAtRow:[self reference] column:0];
    [gSlider setIntegerValue:[self spacing]];
    [gField setIntegerValue:[self spacing]];
    [gPanel orderFront:nil];
}

@end

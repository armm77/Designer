/*
   Project: Designer
   Module:  DSClassesView

   Copyright (C) 2020-2026 Andres Morales

   The Classes view of the document window, drawn as Interface Builder 4.2
   does: an outline of the class hierarchy on the beige of the document
   window, a circle to open and close each class, and at the right the
   number of outlets and actions of each class; clicking those opens the
   list of outlets or actions under the class.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSClassesView.h"
#import "DSClassInfo.h"
#import "DSDocument.h"
#import "DSIcons.h"

static const CGFloat kRowHeight = 17.0;
static const CGFloat kIndent = 16.0;
static const CGFloat kCountsWidth = 70.0;

typedef NS_ENUM(NSInteger, DSClassRowKind) {
    DSClassRowClass,
    DSClassRowOutlet,
    DSClassRowAction,
};

@interface DSClassRow : NSObject
@property (nonatomic) DSClassRowKind kind;
@property (nonatomic, copy) NSString *name;        // class, outlet or action
@property (nonatomic, copy) NSString *className;   // the class of the row
@property (nonatomic) NSUInteger level;
@end

@implementation DSClassRow
@end

// ── The outline ──────────────────────────────────────────────────────────────

@interface DSClassOutline : NSView
@property (nonatomic, weak) DSDocument *document;
@property (nonatomic, copy, nullable) NSString *selectedClass;
@property (nonatomic, strong) NSMutableSet<NSString *> *expanded;
@property (nonatomic, strong) NSMutableSet<NSString *> *showingOutlets;
@property (nonatomic, strong) NSMutableSet<NSString *> *showingActions;
- (void)rebuild;
- (NSUInteger)rowOfClass:(NSString *)name;
@end

@implementation DSClassOutline {
    NSArray<DSClassRow *> *_rows;
}

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _expanded = [NSMutableSet setWithObject:@"NSObject"];
        _showingOutlets = [NSMutableSet set];
        _showingActions = [NSMutableSet set];
        _rows = @[];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (DSClassRow *)_rowKind:(DSClassRowKind)kind name:(NSString *)name
               className:(NSString *)className level:(NSUInteger)level {
    DSClassRow *row = [DSClassRow new];
    row.kind = kind;
    row.name = name;
    row.className = className;
    row.level = level;
    return row;
}

- (void)_addClass:(NSString *)name level:(NSUInteger)level to:(NSMutableArray *)rows {
    DSDocument *document = _document;
    [rows addObject:[self _rowKind:DSClassRowClass name:name className:name level:level]];
    if ([_showingOutlets containsObject:name]) {
        for (NSString *outlet in [DSClassInfo ownOutletsOfClass:name document:document]) {
            [rows addObject:[self _rowKind:DSClassRowOutlet name:outlet className:name level:level + 1]];
        }
    }
    if ([_showingActions containsObject:name]) {
        for (NSString *action in [DSClassInfo ownActionsOfClass:name document:document]) {
            [rows addObject:[self _rowKind:DSClassRowAction name:action className:name level:level + 1]];
        }
    }
    if ([_expanded containsObject:name]) {
        for (NSString *sub in [DSClassInfo subclassesOf:name document:document]) {
            [self _addClass:sub level:level + 1 to:rows];
        }
    }
}

- (void)rebuild {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSString *root in [DSClassInfo subclassesOf:nil document:_document]) {
        [self _addClass:root level:0 to:rows];
    }
    _rows = rows;
    NSScrollView *scroll = [self enclosingScrollView];
    NSSize visible = scroll ? [scroll contentSize] : [self frame].size;
    [self setFrameSize:NSMakeSize(visible.width, MAX(visible.height, [rows count] * kRowHeight))];
    [self setNeedsDisplay:YES];
}

- (NSUInteger)rowOfClass:(NSString *)name {
    for (NSUInteger i = 0; i < [_rows count]; i++) {
        if (_rows[i].kind == DSClassRowClass && [_rows[i].name isEqualToString:name]) return i;
    }
    return NSNotFound;
}

#pragma mark Geometry

- (NSRect)_rowRect:(NSUInteger)i {
    return NSMakeRect(0, i * kRowHeight, [self bounds].size.width, kRowHeight);
}

- (CGFloat)_countsX {
    return [self bounds].size.width - kCountsWidth;
}

- (NSRect)_circleRectForRow:(DSClassRow *)row inRect:(NSRect)r {
    return NSMakeRect(6 + row.level * kIndent, NSMidY(r) - 4.5, 9, 9);
}

- (NSRect)_outletIconRectInRect:(NSRect)r {
    return NSMakeRect([self _countsX] + 20, NSMidY(r) - 5, 10, 10);
}

- (NSRect)_actionIconRectInRect:(NSRect)r {
    return NSMakeRect([self _countsX] + 54, NSMidY(r) - 5, 10, 10);
}

#pragma mark Drawing

static void DSDrawArt(NSString *name, NSRect rect, CGFloat fraction, void (^fallback)(NSRect)) {
    NSImage *art = [DSIcons artworkNamed:name];
    if (art) {
        [art drawInRect:rect fromRect:NSZeroRect operation:NSCompositeSourceOver
               fraction:fraction respectFlipped:YES hints:nil];
    } else {
        fallback(rect);
    }
}

- (void)drawRect:(NSRect)dirty {
    DSDocument *document = _document;
    NSRect bounds = [self bounds];
    CGFloat countsX = [self _countsX];
    // The beige of the document window, and the grey column of the counts.
    [[NSColor colorWithCalibratedRed:0.84 green:0.72 blue:0.56 alpha:1] set];
    NSRectFill(NSMakeRect(0, 0, countsX, bounds.size.height));
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(NSMakeRect(countsX, 0, kCountsWidth, bounds.size.height));
    [[NSColor darkGrayColor] set];
    NSRectFill(NSMakeRect(countsX, 0, 1, bounds.size.height));

    NSFont *plain = [NSFont systemFontOfSize:12];
    NSFont *bold = [NSFont boldSystemFontOfSize:12];
    NSFont *small = [NSFont systemFontOfSize:10];
    void (^box)(NSRect) = ^(NSRect rect) {
        [[NSColor blackColor] set];
        NSFrameRect(rect);
    };
    for (NSUInteger i = 0; i < [_rows count]; i++) {
        NSRect r = [self _rowRect:i];
        if (!NSIntersectsRect(r, dirty)) continue;
        DSClassRow *row = _rows[i];
        if (row.kind != DSClassRowClass) {
            // An outlet or an action of the class above.
            NSString *art = row.kind == DSClassRowOutlet ? @"SymbolOutlet" : @"SymbolTarget";
            NSRect icon = NSMakeRect(8 + row.level * kIndent, NSMidY(r) - 5, 10, 10);
            DSDrawArt(art, icon, 1.0, box);
            [row.name drawAtPoint:NSMakePoint(NSMaxX(icon) + 5, NSMinY(r) + 2)
                   withAttributes:@{ NSFontAttributeName : small,
                                     NSForegroundColorAttributeName : [NSColor darkGrayColor] }];
            continue;
        }
        if ([row.name isEqualToString:_selectedClass]) {
            [[NSColor whiteColor] set];
            NSRectFill(r);
        }

        BOOL parent = [[DSClassInfo subclassesOf:row.name document:document] count] > 0;
        BOOL open = [_expanded containsObject:row.name];
        NSString *circle = !parent ? @"ccEmpty" : open ? @"ccExpanded" : @"ccCollapsed";
        DSDrawArt(circle, [self _circleRectForRow:row inRect:r], 1.0, ^(NSRect rect) {
            NSBezierPath *path = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(rect, 1, 1)];
            [(parent && !open ? [NSColor darkGrayColor] : [NSColor whiteColor]) set];
            [path fill];
            [[NSColor blackColor] set];
            [path stroke];
        });
        BOOL custom = [DSClassInfo isCustomClass:row.name document:document];
        [row.name drawAtPoint:NSMakePoint(6 + row.level * kIndent + 15, NSMinY(r) + 1)
               withAttributes:@{ NSFontAttributeName : custom ? bold : plain }];

        // Outlets and actions: count and symbol, dimmed when there are none.
        NSUInteger outlets = [[DSClassInfo ownOutletsOfClass:row.name document:document] count];
        NSUInteger actions = [[DSClassInfo ownActionsOfClass:row.name document:document] count];
        NSDictionary *countAttrs = @{ NSFontAttributeName : small };
        if (outlets) {
            NSString *n = [NSString stringWithFormat:@"%lu", (unsigned long)outlets];
            [n drawAtPoint:NSMakePoint(countsX + 17 - [small widthOfString:n], NSMinY(r) + 3)
            withAttributes:countAttrs];
        }
        if (actions) {
            NSString *n = [NSString stringWithFormat:@"%lu", (unsigned long)actions];
            [n drawAtPoint:NSMakePoint(countsX + 51 - [small widthOfString:n], NSMinY(r) + 3)
            withAttributes:countAttrs];
        }
        DSDrawArt(@"SymbolOutlet", [self _outletIconRectInRect:r], outlets ? 1.0 : 0.3, box);
        DSDrawArt(@"SymbolTarget", [self _actionIconRectInRect:r], actions ? 1.0 : 0.3, box);
    }
}

#pragma mark Events

- (void)mouseDown:(NSEvent *)event {
    [[self window] makeFirstResponder:self];
    DSDocument *document = _document;
    [document makeActive];
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    if (p.y < 0) return;
    NSUInteger i = (NSUInteger)floor(p.y / kRowHeight);
    if (i >= [_rows count]) return;
    DSClassRow *row = _rows[i];
    NSRect r = [self _rowRect:i];
    NSString *name = row.className;

    if (row.kind == DSClassRowClass) {
        NSMutableSet *toggle = nil;
        if (NSPointInRect(p, NSInsetRect([self _circleRectForRow:row inRect:r], -3, -3))) {
            toggle = _expanded;
        } else if (p.x >= [self _countsX] && p.x < [self _countsX] + kCountsWidth / 2) {
            toggle = _showingOutlets;
        } else if (p.x >= [self _countsX] + kCountsWidth / 2) {
            toggle = _showingActions;
        }
        if (toggle) {
            if ([toggle containsObject:name]) [toggle removeObject:name];
            else [toggle addObject:name];
            [self rebuild];
            return;
        }
    }
    self.selectedClass = name;
    [self setNeedsDisplay:YES];
    [document setSelection:@[ [DSClassRef refWithName:name] ]];
    if ([event clickCount] == 2) [NSApp sendAction:@selector(showInspector:) to:nil from:self];
}

@end

// ── The view ────────────────────────────────────────────────────────────────

@implementation DSClassesView {
    __weak DSDocument *_document;
    DSClassOutline *_outline;
}

- (instancetype)initWithFrame:(NSRect)frame document:(DSDocument *)document {
    if ((self = [super initWithFrame:frame])) {
        _document = document;
        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:[self bounds]];
        [scroll setHasVerticalScroller:YES];
        [scroll setBorderType:NSBezelBorder];
        [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        _outline = [[DSClassOutline alloc] initWithFrame:
            NSMakeRect(0, 0, [scroll contentSize].width, [scroll contentSize].height)];
        _outline.document = document;
        [_outline setAutoresizingMask:NSViewWidthSizable];
        [scroll setDocumentView:_outline];
        [self addSubview:scroll];
    }
    return self;
}

- (NSString *)selectedClass {
    return _outline.selectedClass;
}

- (void)reload {
    [_outline rebuild];
}

- (void)revealClass:(NSString *)className {
    NSString *c = [DSClassInfo superclassOf:className document:_document];
    for (int depth = 0; c && depth < 64; depth++) {
        [_outline.expanded addObject:c];
        c = [DSClassInfo superclassOf:c document:_document];
    }
    _outline.selectedClass = className;
    [_outline rebuild];
    NSUInteger row = [_outline rowOfClass:className];
    if (row != NSNotFound) {
        [_outline scrollRectToVisible:NSMakeRect(0, row * kRowHeight, 10, kRowHeight * 3)];
    }
}

@end

/*
   Project: Designer
   Module:  DSConnectionTracker

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSConnectionTracker.h"
#import "DSDocument.h"
#import "DSEditorOverlay.h"
#import "DSObjectsView.h"
#import "DSInspectorController.h"
#import "DSXWindow.h"
#import <GNUstepGUI/GSDisplayServer.h>

static const CGFloat kMarkWidth = 2.0;

// A thin black window for the marks. It is override-redirect: the window
// manager would otherwise give it a minimum size of 5 pixels.
static NSWindow *DSMarkWindow(NSColor *color) {
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1, 1)
                                              styleMask:NSBorderlessWindowMask
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    GSDisplayServer *server = GSCurrentServer();
    DSXSetOverrideRedirect([server serverDevice],
                           (unsigned long)[server windowDevice:(int)[w windowNumber]]);
    BOOL white = [[color colorUsingColorSpaceName:NSCalibratedWhiteColorSpace] whiteComponent] > 0.5;
    DSXSetBackground([server serverDevice],
                     (unsigned long)[server windowDevice:(int)[w windowNumber]], white);
    [w setReleasedWhenClosed:NO];
    [w setBackgroundColor:color];
    [w setLevel:NSStatusWindowLevel];
    [w setExcludedFromWindowsMenu:YES];
    if ([w respondsToSelector:@selector(setIgnoresMouseEvents:)]) {
        [w setIgnoresMouseEvents:YES];
    }
    return w;
}

// Shows a mark and paints it at once, at its new size.
static void DSShowMark(NSWindow *w) {
    [w orderFront:nil];
    GSDisplayServer *server = GSCurrentServer();
    DSXRaise([server serverDevice], (unsigned long)[server windowDevice:(int)[w windowNumber]]);
    // Fill it with its colour: -display leaves a borderless window of this
    // kind unpainted.
    NSView *view = [w contentView];
    [view lockFocus];
    [[w backgroundColor] set];
    NSRectFill([view bounds]);
    [view unlockFocus];
    [w flushWindow];
}

// ── A frame on screen ─────────────────────────────────────────────────────────
// Four thin borderless windows, so that the framed object stays visible
// without a compositing window manager.

@interface DSScreenFrame : NSObject
- (instancetype)initWithColor:(NSColor *)color;
- (void)showAroundRect:(NSRect)rect;
- (void)hide;
@end

@implementation DSScreenFrame {
    NSArray<NSWindow *> *_sides;
    NSRect _shown;
}

- (instancetype)initWithColor:(NSColor *)color {
    if ((self = [super init])) {
        NSMutableArray *sides = [NSMutableArray array];
        for (int i = 0; i < 4; i++) [sides addObject:DSMarkWindow(color)];
        _sides = sides;
    }
    return self;
}

- (void)showAroundRect:(NSRect)rect {
    if (NSIsEmptyRect(rect)) {
        [self hide];
        return;
    }
    rect = NSInsetRect(NSIntegralRect(rect), -kMarkWidth, -kMarkWidth);
    if (NSEqualRects(rect, _shown) && [_sides[0] isVisible]) return;
    _shown = rect;
    NSRect frames[4] = {
        NSMakeRect(NSMinX(rect), NSMinY(rect), NSWidth(rect), kMarkWidth),
        NSMakeRect(NSMinX(rect), NSMaxY(rect) - kMarkWidth, NSWidth(rect), kMarkWidth),
        NSMakeRect(NSMinX(rect), NSMinY(rect), kMarkWidth, NSHeight(rect)),
        NSMakeRect(NSMaxX(rect) - kMarkWidth, NSMinY(rect), kMarkWidth, NSHeight(rect)),
    };
    for (int i = 0; i < 4; i++) {
        [_sides[i] setFrame:frames[i] display:YES];
        DSShowMark(_sides[i]);
    }
}

- (void)hide {
    _shown = NSZeroRect;
    for (NSWindow *w in _sides) [w orderOut:nil];
}

@end

// ── The connection line on screen ─────────────────────────────────────────────
// As in Interface Builder the line crosses the screen, over and between the
// windows: two thin borderless windows, across and then up or down.

@interface DSScreenLine : NSObject
- (void)showFrom:(NSPoint)from to:(NSPoint)to;
- (void)hide;
@end

@implementation DSScreenLine {
    NSArray<NSWindow *> *_segments;
    NSPoint _from, _to;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSMutableArray *segments = [NSMutableArray array];
        for (int i = 0; i < 2; i++) [segments addObject:DSMarkWindow([NSColor blackColor])];
        _segments = segments;
    }
    return self;
}

- (void)showFrom:(NSPoint)from to:(NSPoint)to {
    from = NSMakePoint(floor(from.x), floor(from.y));
    to = NSMakePoint(floor(to.x), floor(to.y));
    if (NSEqualPoints(from, _from) && NSEqualPoints(to, _to) &&
        ([_segments[0] isVisible] || [_segments[1] isVisible])) {
        return;
    }
    _from = from;
    _to = to;
    CGFloat half = kMarkWidth / 2.0;
    // Across at the height of the source, then up or down to the destination.
    NSRect across = NSMakeRect(MIN(from.x, to.x) - half, from.y - half,
                               fabs(to.x - from.x) + kMarkWidth, kMarkWidth);
    NSRect upDown = NSMakeRect(to.x - half, MIN(from.y, to.y) - half,
                               kMarkWidth, fabs(to.y - from.y) + kMarkWidth);
    NSRect frames[2] = { across, upDown };
    BOOL needed[2] = { fabs(to.x - from.x) >= 1.0, fabs(to.y - from.y) >= 1.0 };
    for (int i = 0; i < 2; i++) {
        if (needed[i]) {
            [_segments[i] setFrame:frames[i] display:YES];
            DSShowMark(_segments[i]);
        } else {
            [_segments[i] orderOut:nil];
        }
    }
}

- (void)hide {
    _from = _to = NSMakePoint(-1, -1);
    for (NSWindow *w in _segments) [w orderOut:nil];
}

@end

// ── Tracker ───────────────────────────────────────────────────────────────────

static DSScreenFrame *gSourceFrame, *gDestinationFrame;
// Interface Builder frames a view, but an icon of the document window (File's
// Owner...) gets no frame: the line goes to its centre and ends in a dot.
@interface DSScreenDot : NSObject
- (void)showAtPoint:(NSPoint)point;
- (void)hide;
@end

// The dot: black, on a white disc so that it shows on a dark icon. Two round
// X windows of their own, painted by the X server.
@implementation DSScreenDot {
    unsigned long _ring, _core;
}

static const int kRingSide = 11, kCoreSide = 7;

- (instancetype)init {
    if ((self = [super init])) {
        void *display = [GSCurrentServer() serverDevice];
        _ring = DSXCreateDisc(display, kRingSide, 1);
        _core = DSXCreateDisc(display, kCoreSide, 0);
    }
    return self;
}

- (void)showAtPoint:(NSPoint)point {
    void *display = [GSCurrentServer() serverDevice];
    DSXShowDisc(display, _ring, (int)floor(point.x - kRingSide / 2.0),
                (int)floor(point.y - kRingSide / 2.0), kRingSide);
    DSXShowDisc(display, _core, (int)floor(point.x - kCoreSide / 2.0),
                (int)floor(point.y - kCoreSide / 2.0), kCoreSide);
}

- (void)hide {
    void *display = [GSCurrentServer() serverDevice];
    DSXHideDisc(display, _ring);
    DSXHideDisc(display, _core);
}
@end

static DSScreenDot *gSourceDot, *gDestinationDot;
static DSScreenLine *gLine;

// While dragging: the line runs from the source to the mouse.
static __weak DSDocument *gDragDocument;
static __weak id gDragSource;
static NSPoint gDragPoint;
static BOOL gDragging;

@implementation DSConnectionTracker

+ (void)initialize {
    if (self != [DSConnectionTracker class]) return;
    gSourceFrame = [[DSScreenFrame alloc] initWithColor:[NSColor blackColor]];
    gDestinationFrame = [[DSScreenFrame alloc] initWithColor:[NSColor blackColor]];
    gLine = [[DSScreenLine alloc] init];
    gSourceDot = [[DSScreenDot alloc] init];
    gDestinationDot = [[DSScreenDot alloc] init];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    for (NSString *name in @[ DSConnectionsDidChangeNotification,
                              DSActiveDocumentDidChangeNotification,
                              DSObjectDidChangeNotification,
                              DSDocumentContentsDidChangeNotification ]) {
        [nc addObserver:self selector:@selector(_somethingChanged:) name:name object:nil];
    }
    [nc addObserver:self selector:@selector(_somethingChanged:)
               name:NSWindowDidMoveNotification object:nil];
    [nc addObserver:self selector:@selector(_somethingChanged:)
               name:NSWindowDidResizeNotification object:nil];
    [nc addObserver:self selector:@selector(_applicationHid:)
               name:NSApplicationWillHideNotification object:nil];
}

+ (void)_somethingChanged:(NSNotification *)note {
    if (!gDragging) [self updateMarks];
}

+ (void)_applicationHid:(NSNotification *)note {
    [gSourceFrame hide];
    [gDestinationFrame hide];
    [gSourceDot hide];
    [gDestinationDot hide];
    [gLine hide];
}

// A frame around a view or window, or a dot at the centre of an icon.
+ (void)_mark:(id)object rect:(NSRect)rect document:(DSDocument *)document
        frame:(DSScreenFrame *)frame dot:(DSScreenDot *)dot {
    if (!object || NSIsEmptyRect(rect)) {
        [frame hide];
        [dot hide];
    } else if ([document isObjectShownAsIcon:object]) {
        [frame hide];
        [dot showAtPoint:NSMakePoint(NSMidX(rect), NSMidY(rect))];
    } else {
        [dot hide];
        [frame showAroundRect:rect];
    }
}

+ (void)updateMarks {
    DSDocument *document = [DSDocument activeDocument];
    id source = document.pendingSource, destination = document.pendingDestination;
    if (source && destination) {
        [self _mark:source rect:[document screenRectForObject:source] document:document
              frame:gSourceFrame dot:gSourceDot];
        [self _mark:destination rect:[document screenRectForObject:destination]
           document:document frame:gDestinationFrame dot:gDestinationDot];
    } else {
        [self _mark:nil rect:NSZeroRect document:document frame:gSourceFrame dot:gSourceDot];
        [self _mark:nil rect:NSZeroRect document:document frame:gDestinationFrame
                dot:gDestinationDot];
    }
    [self _showLine];
}

static NSPoint DSCenter(NSRect r) { return NSMakePoint(NSMidX(r), NSMidY(r)); }

// Interface Builder 4.2 draws the connection as an elbow: across from the
// source, then up or down to the edge of the destination.
+ (void)_showLine {
    NSPoint from, to;
    NSRect target = NSZeroRect;
    if (gDragging) {
        DSDocument *document = gDragDocument;
        id source = gDragSource;
        if (!document || !source) {
            [gLine hide];
            return;
        }
        NSRect sourceRect = [document screenRectForObject:source];
        if (NSIsEmptyRect(sourceRect)) {
            [gLine hide];
            return;
        }
        from = DSCenter(sourceRect);
        to = gDragPoint;
    } else {
        DSDocument *document = [DSDocument activeDocument];
        if (!document.pendingSource || !document.pendingDestination) {
            [gLine hide];
            return;
        }
        NSRect sourceRect = [document screenRectForObject:document.pendingSource];
        target = [document screenRectForObject:document.pendingDestination];
        // One end is out of sight (a hidden tab, a closed window): no line.
        if (NSIsEmptyRect(sourceRect) || NSIsEmptyRect(target)) {
            [gLine hide];
            return;
        }
        from = DSCenter(sourceRect);
        to = DSCenter(target);
        // To an icon the line runs to its centre, where the dot is.
        if (!NSPointInRect(from, target) &&
            ![document isObjectShownAsIcon:document.pendingDestination]) {
            if (from.x >= NSMinX(target) && from.x <= NSMaxX(target)) {
                to.x = from.x;                       // straight up or down
            }
            to.y = from.y < NSMinY(target) ? NSMinY(target)
                 : from.y > NSMaxY(target) ? NSMaxY(target) : from.y;
            if (to.y == from.y) to.x = from.x < NSMinX(target) ? NSMinX(target) : NSMaxX(target);
        }
    }
    [gLine showFrom:from to:to];
}

+ (void)trackConnectionFrom:(id)source document:(DSDocument *)document event:(NSEvent *)event {
    [document setSelection:@[ source ]];
    [document setPendingConnectionFrom:nil to:nil];
    gDragDocument = document;
    gDragSource = source;
    gDragging = YES;
    [self _mark:source rect:[document screenRectForObject:source] document:document
          frame:gSourceFrame dot:gSourceDot];

    NSWindow *eventWindow = [event window];
    id destination = nil;
    NSEvent *current = event;
    while (YES) {
        gDragPoint = [eventWindow convertBaseToScreen:[current locationInWindow]];
        NSRect rect = NSZeroRect;
        id hit = [document objectAtScreenPoint:gDragPoint rect:&rect];
        // A view cannot be connected to itself, nor to the window it is in
        // by dropping on that window's empty area by accident.
        destination = (hit == source) ? nil : hit;
        [self _mark:destination rect:rect document:document
              frame:gDestinationFrame dot:gDestinationDot];
        [self _showLine];

        if ([current type] == NSLeftMouseUp) break;
        current = [NSApp nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask
                                     untilDate:[NSDate distantFuture]
                                        inMode:NSEventTrackingRunLoopMode
                                       dequeue:YES];
    }
    gDragging = NO;
    gDragSource = nil;
    gDragDocument = nil;

    if (destination) {
        [document setPendingConnectionFrom:source to:destination];
        [[DSInspectorController sharedController] showPane:DSInspectorConnections];
    } else {
        [document setPendingConnectionFrom:nil to:nil];
    }
    [self updateMarks];
}

@end

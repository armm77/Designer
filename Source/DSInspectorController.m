/*
   Project: Designer
   Module:  DSInspectorController

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSInspectorController.h"
#import "DSFormatters.h"
#import "DSIcons.h"
#import <DesktopKit/NXTNumericField.h>
#import "DSInspectorSpecs.h"
#import "DSDocument.h"
#import "DSClassInfo.h"
#import "DSListView.h"
#import "DSPlaceholders.h"
#import "DSResourcesView.h"
#import "DSWaveformView.h"
#import <GNUstepGUI/GSGormLoading.h>   // GSWindowMinXMargin...

static const CGFloat kPanelWidth  = 272.0;   // Interface Builder 4.2
static const CGFloat kPanelHeight = 408.0;   // IB 4.2: 431 with the title bar
static const CGFloat kRowHeight   = 24.0;

@interface DSFlippedView : NSView
@end
@implementation DSFlippedView
- (BOOL)isFlipped { return YES; }
@end

// ── Autosizing editor ─────────────────────────────────────────────────────────
// The outer square is the superview, the inner one the view. Each of the four
// margins and the two inner dimensions is a straight line when fixed and a
// spring when it grows with the superview; a click toggles it.

@interface DSAutosizeView : NSView
@property (nonatomic) NSUInteger mask;
@property (nonatomic, copy) void (^onChange)(NSUInteger mask);
/// A window on the screen, as Interface Builder's window Size inspector: the
/// inner square is a small window and only the four margins change.
@property (nonatomic) BOOL windowMode;
@end

@implementation DSAutosizeView {
    // The strut clicked last: Interface Builder frames it with a dotted line.
    NSUInteger _focus;
}

// A click toggles a strut even when the inspector is not the key window.
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (NSRect)_inner {
    NSRect b = NSInsetRect([self bounds], 4, 4);
    if (_windowMode) {   // IB: a window of 79 by 63 in the middle of the screen
        return NSMakeRect(floor(NSMidX(b) - 39.5), floor(NSMidY(b) - 31.5), 79, 63);
    }
    return NSInsetRect(b, b.size.width * 0.28, b.size.height * 0.28);
}

// Interface Builder's spring and bar images, stretched between a and b.
static BOOL DSDrawStrutArt(NSPoint a, NSPoint b, BOOL spring, BOOL middle) {
    BOOL horizontal = fabs(a.y - b.y) < 0.5;
    NSString *name = [NSString stringWithFormat:@"%@%@%@_nib", horizontal ? @"horiz" : @"vertic",
                      middle ? @"middle" : @"", spring ? @"coil" : @"bar"];
    NSImage *art = [DSIcons artworkNamed:name];
    if (!art) return NO;
    NSSize size = [art size];
    NSRect r = horizontal
        ? NSMakeRect(MIN(a.x, b.x), a.y - size.height / 2, fabs(b.x - a.x), size.height)
        : NSMakeRect(a.x - size.width / 2, MIN(a.y, b.y), size.width, fabs(b.y - a.y));
    [art drawInRect:NSIntegralRect(r) fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];
    return YES;
}

static void DSDrawStrut(NSPoint a, NSPoint b, BOOL spring) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path setLineWidth:1.0];
    if (!spring) {
        [path moveToPoint:a];
        [path lineToPoint:b];
        [path stroke];
        // end ticks
        BOOL horizontal = fabs(a.y - b.y) < 0.5;
        NSPoint ends[2] = { a, b };
        for (int i = 0; i < 2; i++) {
            NSBezierPath *tick = [NSBezierPath bezierPath];
            [tick moveToPoint:horizontal ? NSMakePoint(ends[i].x, ends[i].y - 3)
                                         : NSMakePoint(ends[i].x - 3, ends[i].y)];
            [tick lineToPoint:horizontal ? NSMakePoint(ends[i].x, ends[i].y + 3)
                                         : NSMakePoint(ends[i].x + 3, ends[i].y)];
            [tick stroke];
        }
        return;
    }
    // zig-zag spring
    int n = 6;
    CGFloat dx = (b.x - a.x) / (2 * n), dy = (b.y - a.y) / (2 * n);
    BOOL horizontal = fabs(dy) < fabs(dx);
    [path moveToPoint:a];
    for (int i = 1; i < 2 * n; i++) {
        CGFloat off = (i % 2) ? 3 : -3;
        [path lineToPoint:NSMakePoint(a.x + dx * i + (horizontal ? 0 : off),
                                      a.y + dy * i + (horizontal ? off : 0))];
    }
    [path lineToPoint:b];
    [path stroke];
}

static void DSStrut(NSPoint a, NSPoint b, BOOL spring, BOOL middle) {
    if (!DSDrawStrutArt(a, b, spring, middle)) DSDrawStrut(a, b, spring);
}

- (void)drawRect:(NSRect)dirty {
    NSRect outer = NSInsetRect([self bounds], 4, 4);
    NSRect inner = [self _inner];
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(outer);
    [[NSColor blackColor] set];
    NSFrameRect(outer);
    if (_windowMode) {
        // IB's screen is sunken: black at the top and left, white below and right.
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(NSMinX(outer), NSMinY(outer), NSWidth(outer), 1));
        NSRectFill(NSMakeRect(NSMaxX(outer) - 1, NSMinY(outer), 1, NSHeight(outer)));
    }
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(inner);
    [[NSColor blackColor] set];
    NSFrameRect(inner);

    NSUInteger m = _mask;
    if (_windowMode) {
        // The small window: grey, with a black title bar and its close box.
        NSRect bar = NSMakeRect(NSMinX(inner), NSMaxY(inner) - 13, NSWidth(inner), 13);
        [[NSColor blackColor] set];
        NSRectFill(bar);
        NSRect box = NSMakeRect(NSMaxX(bar) - 11, NSMinY(bar) + 2, 9, 9);
        [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
        NSRectFill(box);
        [[NSColor whiteColor] set];
        NSFrameRect(box);
        NSBezierPath *cross = [NSBezierPath bezierPath];
        [cross moveToPoint:NSMakePoint(NSMinX(box) + 2, NSMinY(box) + 2)];
        [cross lineToPoint:NSMakePoint(NSMaxX(box) - 2, NSMaxY(box) - 2)];
        [cross moveToPoint:NSMakePoint(NSMinX(box) + 2, NSMaxY(box) - 2)];
        [cross lineToPoint:NSMakePoint(NSMaxX(box) - 2, NSMinY(box) + 2)];
        [[NSColor blackColor] set];
        [cross setLineWidth:1];
        [cross stroke];
        [[NSColor blackColor] set];
        NSFrameRect(inner);
    }
    DSStrut(NSMakePoint(NSMinX(outer), NSMidY(inner)), NSMakePoint(NSMinX(inner), NSMidY(inner)),
                (m & NSViewMinXMargin) != 0, NO);
    DSStrut(NSMakePoint(NSMaxX(inner), NSMidY(inner)), NSMakePoint(NSMaxX(outer), NSMidY(inner)),
                (m & NSViewMaxXMargin) != 0, NO);
    DSStrut(NSMakePoint(NSMidX(inner), NSMinY(outer)), NSMakePoint(NSMidX(inner), NSMinY(inner)),
                (m & NSViewMinYMargin) != 0, NO);
    DSStrut(NSMakePoint(NSMidX(inner), NSMaxY(inner)), NSMakePoint(NSMidX(inner), NSMaxY(outer)),
                (m & NSViewMaxYMargin) != 0, NO);
    if (!_windowMode) {
        DSStrut(NSMakePoint(NSMinX(inner) + 1, NSMidY(inner)),
                    NSMakePoint(NSMaxX(inner) - 1, NSMidY(inner)), (m & NSViewWidthSizable) != 0, YES);
        DSStrut(NSMakePoint(NSMidX(inner), NSMinY(inner) + 1),
                    NSMakePoint(NSMidX(inner), NSMaxY(inner) - 1), (m & NSViewHeightSizable) != 0, YES);
    }

    // The strut clicked last, in a dotted frame 17 pixels across, as IB.
    NSRect focus = NSZeroRect;
    switch (_focus) {
        case NSViewMinXMargin: focus = NSMakeRect(NSMinX(outer) + 1, NSMidY(inner) - 8,
                                                  NSMinX(inner) - NSMinX(outer) - 1, 17); break;
        case NSViewMaxXMargin: focus = NSMakeRect(NSMaxX(inner), NSMidY(inner) - 8,
                                                  NSMaxX(outer) - NSMaxX(inner) - 1, 17); break;
        case NSViewMinYMargin: focus = NSMakeRect(NSMidX(inner) - 8, NSMinY(outer) + 1,
                                                  17, NSMinY(inner) - NSMinY(outer) - 1); break;
        case NSViewMaxYMargin: focus = NSMakeRect(NSMidX(inner) - 8, NSMaxY(inner),
                                                  17, NSMaxY(outer) - NSMaxY(inner) - 1); break;
        case NSViewWidthSizable: focus = NSMakeRect(NSMinX(inner) + 1, NSMidY(inner) - 8,
                                                    NSWidth(inner) - 2, 17); break;
        case NSViewHeightSizable: focus = NSMakeRect(NSMidX(inner) - 8, NSMinY(inner) + 1,
                                                     17, NSHeight(inner) - 2); break;
    }
    if (!NSIsEmptyRect(focus)) {
        NSBezierPath *dots = [NSBezierPath bezierPathWithRect:NSInsetRect(focus, 0.5, 0.5)];
        CGFloat dash[2] = { 1, 1 };
        [dots setLineDash:dash count:2 phase:0];
        [dots setLineWidth:1];
        [[NSColor blackColor] set];
        [dots stroke];
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    NSRect outer = NSInsetRect([self bounds], 4, 4);
    NSRect inner = [self _inner];
    NSUInteger bit = 0;
    if (_windowMode && NSPointInRect(p, inner)) return;
    if (NSPointInRect(p, inner)) {
        bit = fabs(p.y - (NSMidY(inner))) < fabs(p.x - (NSMidX(inner)))
              ? NSViewWidthSizable : NSViewHeightSizable;
    } else if (p.x < NSMinX(inner) && p.y > NSMinY(inner) && p.y < NSMaxY(inner)) {
        bit = NSViewMinXMargin;
    } else if (p.x > NSMaxX(inner) && p.y > NSMinY(inner) && p.y < NSMaxY(inner)) {
        bit = NSViewMaxXMargin;
    } else if (p.y < NSMinY(inner) && p.x > NSMinX(inner) && p.x < NSMaxX(inner)) {
        bit = NSViewMinYMargin;
    } else if (p.y > NSMaxY(inner) && p.x > NSMinX(inner) && p.x < NSMaxX(inner) &&
               p.y < NSMaxY(outer)) {
        bit = NSViewMaxYMargin;
    }
    if (!bit) return;
    _mask ^= bit;
    _focus = bit;
    [self setNeedsDisplay:YES];
    if (_onChange) _onChange(_mask);
}

@end

// ── Inspector ─────────────────────────────────────────────────────────────────

@implementation DSInspectorController {
    NSPanel *_panel;
    NSPopUpButton *_panePopUp;
    NSTextField *_titleField;
    NSScrollView *_scroll;
    DSInspectorPane _pane;

    __weak DSDocument *_document;
    id _object;                                   // inspected object
    NSMapTable *_specForControl;                  // control → DSAttributeSpec
    NSMutableArray *_valueControls;               // controls refreshed on change
    NSMutableArray<NSTextField *> *_sizeFields;   // x, y, w, h (+ min/max)
    DSAutosizeView *_autosize;
    DSFormatterView *_formatterView;

    // Connections pane
    DSListView *_outletList, *_actionList, *_connectionList;
    NSArray<DSConnection *> *_listedConnections;
    NSString *_selectedOutlet, *_selectedAction;
    NSButton *_connectButton, *_disconnectButton;
    id _connectionsSource;
    // Custom Class pane
    DSListView *_classList;
    // Help pane
    DSListView *_helpList;
    NSTextField *_helpStatus;
    NSButton *_helpButton;
    NSString *_selectedTopic;
    // Sound inspector
    NSSound *_sound;
    BOOL _applyingText;
}

+ (instancetype)sharedController {
    static DSInspectorController *shared;
    if (!shared) shared = [[self alloc] init];
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _specForControl = DSIdentityMapTable();
        _valueControls = [NSMutableArray array];
        _sizeFields = [NSMutableArray array];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(_selectionChanged:)
                   name:DSSelectionDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(_selectionChanged:)
                   name:DSActiveDocumentDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(_objectChanged:)
                   name:DSObjectDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(_connectionsChanged:)
                   name:DSConnectionsDidChangeNotification object:nil];
    }
    return self;
}

- (void)_buildPanel {
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    NSRect content = NSMakeRect(NSMaxX(screen) - kPanelWidth - 90, screen.origin.y + 40,
                                kPanelWidth, kPanelHeight);
    _panel = [[NSPanel alloc] initWithContentRect:content
                                        styleMask:NSTitledWindowMask | NSClosableWindowMask
                                          backing:NSBackingStoreBuffered
                                            defer:NO];
    [_panel setTitle:@"Inspector"];
    [_panel setFloatingPanel:YES];
    [_panel setBecomesKeyOnlyIfNeeded:YES];
    [_panel setHidesOnDeactivate:YES];
    [_panel setFrameAutosaveName:@"DesignerInspector"];
    // Fixed size, as Interface Builder (no resize bar): a frame saved by an
    // older Designer keeps only its position.
    NSRect saved = [_panel frame];
    [_panel setContentSize:NSMakeSize(kPanelWidth, kPanelHeight)];
    [_panel setFrameTopLeftPoint:NSMakePoint(NSMinX(saved), NSMaxY(saved))];
    [_panel setMinSize:NSMakeSize(kPanelWidth, 250)];
    NSView *contentView = [_panel contentView];

    _panePopUp = [[NSPopUpButton alloc] initWithFrame:
        NSMakeRect((kPanelWidth - 112) / 2, kPanelHeight - 22, 112, 20) pullsDown:NO];
    [_panePopUp addItemsWithTitles:@[ @"Attributes", @"Connections", @"Size", @"Help", @"Custom Class" ]];
    [[_panePopUp itemAtIndex:0] setKeyEquivalent:@"1"];
    [[_panePopUp itemAtIndex:1] setKeyEquivalent:@"2"];
    [[_panePopUp itemAtIndex:2] setKeyEquivalent:@"3"];
    [[_panePopUp itemAtIndex:3] setKeyEquivalent:@"4"];
    [[_panePopUp itemAtIndex:4] setKeyEquivalent:@"5"];
    [_panePopUp setTarget:self];
    [_panePopUp setAction:@selector(_paneChanged:)];
    [_panePopUp setAutoresizingMask:NSViewMinYMargin | NSViewMinXMargin | NSViewMaxXMargin];
    [contentView addSubview:_panePopUp];

    _titleField = [[NSTextField alloc] initWithFrame:
        NSMakeRect(8, kPanelHeight - 58, kPanelWidth - 16, 18)];
    [_titleField setEditable:NO];
    [_titleField setSelectable:NO];
    [_titleField setBezeled:NO];
    [_titleField setDrawsBackground:NO];
    [_titleField setAlignment:NSCenterTextAlignment];
    [_titleField setFont:[NSFont boldSystemFontOfSize:12]];
    [_titleField setAutoresizingMask:NSViewMinYMargin | NSViewWidthSizable];
    // The title goes in the window title, as in Interface Builder.

    // IB's groove line under the pop-up, across the inspector.
    NSBox *rule = [[NSBox alloc] initWithFrame:NSMakeRect(0, kPanelHeight - 30, kPanelWidth, 2)];
    [rule setBoxType:NSBoxSeparator];
    [rule setAutoresizingMask:NSViewMinYMargin | NSViewWidthSizable];
    [contentView addSubview:rule];

    _scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, kPanelWidth,
                                                             kPanelHeight - 28)];
    // The scroller is there only for a pane that does not fit: see -_inspect. That
    // of GNUstep that hides itself does not settle when the pane has its width.
    [_scroll setBorderType:NSNoBorder];
    [_scroll setDrawsBackground:NO];
    [_scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [contentView addSubview:_scroll];
}

- (void)showPanel:(id)sender {
    if (!_panel) [self _buildPanel];
    [self _inspect];
    [_panel orderFront:nil];
}

- (void)showPane:(DSInspectorPane)pane {
    if (!_panel) [self _buildPanel];
    _pane = pane;
    [self _inspect];
    [_panel orderFront:nil];
}

- (void)_paneChanged:(id)sender {
    _pane = [_panePopUp indexOfSelectedItem];
    [self _inspect];
}

#pragma mark - Notifications

- (void)_selectionChanged:(NSNotification *)note {
    if (_panel) [self _inspect];
}

- (void)_objectChanged:(NSNotification *)note {
    if (!_panel || [[note userInfo][DSChangedObjectKey] self] != _object) return;
    if (([DSFormatters formatterOfObject:_object] != nil) != ([_panePopUp numberOfItems] > DSInspectorFormatter)) {
        // It got or lost its formatter, maybe from the pane that shows it.
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_inspect) object:nil];
        [self performSelector:@selector(_inspect) withObject:nil afterDelay:0];
    }
    [self _refreshValues];
}

#pragma mark - Building

// A text being typed when the selection changes belongs to the object it was
// typed for: it is applied before the pane is built again.
- (void)_applyPendingText {
    if (_applyingText || !_object || ![[_panel firstResponder] isKindOfClass:[NSText class]]) return;
    if (![_document containsObject:_object] && ![_object isKindOfClass:[DSClassRef class]]) return;
    _applyingText = YES;
    [_panel makeFirstResponder:nil];
    _applyingText = NO;
}

- (void)_inspect {
    [self _applyPendingText];
    DSDocument *document = [DSDocument activeDocument];
    NSArray *selection = [document selection];
    _document = document;
    _object = [selection count] == 1 ? selection[0] : nil;

    [_specForControl removeAllObjects];
    [_valueControls removeAllObjects];
    [_sound stop];
    _sound = nil;
    [_sizeFields removeAllObjects];
    _autosize = nil;
    _formatterView = nil;
    _outletList = _actionList = _connectionList = _classList = nil;
    _helpList = nil;
    _helpStatus = nil;
    _helpButton = nil;
    _connectButton = _disconnectButton = nil;
    if (_object != _connectionsSource) {
        _selectedOutlet = _selectedAction = nil;
        _selectedTopic = nil;
        _connectionsSource = _object;
    }

    DSFlippedView *pane = [[DSFlippedView alloc] initWithFrame:
        NSMakeRect(0, 0, NSWidth([_scroll bounds]), 10)];
    CGFloat y = 8;

    // The Formatter pane is there only for an object that has one, as in
    // Interface Builder; if it was chosen, it comes back with the next.
    BOOL formatted = [DSFormatters formatterOfObject:_object] != nil;
    if (formatted && [_panePopUp numberOfItems] <= DSInspectorFormatter) {
        [_panePopUp addItemWithTitle:@"Formatter"];
    } else if (!formatted && [_panePopUp numberOfItems] > DSInspectorFormatter) {
        [_panePopUp selectItemAtIndex:0];
        [_panePopUp removeItemAtIndex:DSInspectorFormatter];
    }
    DSInspectorPane shown = _pane == DSInspectorFormatter && !formatted ? DSInspectorAttributes : _pane;
    [_panePopUp selectItemAtIndex:shown];
    if (!document || [selection count] == 0) {
        [_panel setTitle:@"Inspector"];
    } else if (!_object) {
        [_panel setTitle:@"Multiple Selection Inspector"];
    } else {
        [_panel setTitle:[DSInspectorSpecs inspectorTitleForObject:_object
                                                                     document:document]];
        if ([_object isKindOfClass:[DSClassRef class]] && shown != DSInspectorAttributes) {
            y = [self _notApplicableIn:pane y:y];
        } else
        if ([_object isKindOfClass:[DSResourceRef class]]) {
            // A sound or an image has only its inspector, as Interface Builder;
            // the pane chosen comes back with the next object.
            [_panePopUp selectItemAtIndex:DSInspectorAttributes];
            y = ((DSResourceRef *)_object).sound ? [self _buildSoundIn:pane] : [self _buildImageIn:pane];
        } else
        switch (shown) {
            case DSInspectorAttributes: {
                CGFloat top = y;
                y = [self _buildAttributesIn:pane y:top];
                if (y + 8 <= NSHeight([_scroll bounds])) break;
                // It does not fit: again, with room for the scroller.
                for (NSView *view in [[pane subviews] copy]) [view removeFromSuperview];
                [_specForControl removeAllObjects];
                [_valueControls removeAllObjects];
                NSSize inside = [NSScrollView contentSizeForFrameSize:[_scroll frame].size hasHorizontalScroller:NO
                                                  hasVerticalScroller:YES borderType:NSNoBorder];
                [pane setFrameSize:NSMakeSize(inside.width, 10)];
                y = [self _buildAttributesIn:pane y:top];
                break;
            }
            case DSInspectorConnections: y = [self _buildConnectionsIn:pane y:y]; break;
            case DSInspectorSize:        y = [self _buildSizeIn:pane y:y]; break;
            case DSInspectorHelp:        y = [self _buildHelpIn:pane y:y]; break;
            case DSInspectorCustomClass: y = [self _buildCustomClassIn:pane y:y]; break;
            case DSInspectorFormatter:
                _formatterView = [[DSFormatterView alloc] initWithObject:_object document:document
                                                                   width:[pane frame].size.width];
                [pane addSubview:_formatterView];
                y = NSMaxY([_formatterView frame]) - 8;
                break;
        }
    }
    [pane setFrameSize:NSMakeSize(NSWidth([pane frame]), MAX(y + 8, NSHeight([_scroll bounds])))];
    [_scroll setHasVerticalScroller:NSHeight([pane frame]) > NSHeight([_scroll bounds])];
    [_scroll setDocumentView:pane];
    [self _refreshValues];
}

// Interface Builder's "Not Applicable", large and centered in the pane.
- (CGFloat)_notApplicableIn:(NSView *)pane y:(CGFloat)y {
    NSTextField *none = [self _labelWithText:@"Not Applicable"
                                       frame:NSMakeRect(8, y + 60, [pane frame].size.width - 16, 22)];
    [none setFont:[NSFont systemFontOfSize:16]];
    [none setTextColor:[NSColor darkGrayColor]];
    [none setAlignment:NSCenterTextAlignment];
    [pane addSubview:none];
    return y + 100;
}

- (NSTextField *)_labelWithText:(NSString *)text frame:(NSRect)frame {
    NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
    [label setStringValue:text];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBezeled:NO];
    [label setDrawsBackground:NO];
    [label setAlignment:NSRightTextAlignment];
    [label setFont:[NSFont systemFontOfSize:11]];
    return label;
}

// A label for a field at the left of a row: "Title:", right aligned.
- (void)_addFieldLabel:(NSString *)text in:(NSView *)pane x:(CGFloat)x y:(CGFloat)y width:(CGFloat)width {
    NSString *label = [text hasSuffix:@":"] ? text : [text stringByAppendingString:@":"];
    [pane addSubview:[self _labelWithText:label frame:NSMakeRect(x, y, width, 16)]];
}

// A titled box behind controls laid out on the pane (the box is added below
// them, so they stay on top and get the clicks).
- (NSBox *)_groupBoxTitled:(NSString *)title frame:(NSRect)frame in:(NSView *)pane {
    NSBox *box = [[NSBox alloc] initWithFrame:frame];
    [box setTitle:title];
    [box setTitleFont:[NSFont systemFontOfSize:12]];
    [box setBorderType:NSGrooveBorder];
    [pane addSubview:box positioned:NSWindowBelow relativeTo:nil];
    return box;
}

// The options of `spec` as a radio matrix of buttons with Interface Builder's art.
- (NSMatrix *)_imageMatrixForSpec:(DSAttributeSpec *)spec origin:(NSPoint)origin {
    NSUInteger count = [spec.options count];
    NSInteger columns = spec.columns > 0 ? spec.columns : (NSInteger)count;
    NSInteger rows = (count + columns - 1) / columns;
    NSButtonCell *prototype = [[NSButtonCell alloc] init];
    [prototype setButtonType:NSPushOnPushOffButton];
    [prototype setImagePosition:NSImageOnly];
    [prototype setBordered:YES];
    NSSize cell = NSMakeSize(26, 26), gap = NSMakeSize(0, 0);
    NSRect frame = NSMakeRect(origin.x, origin.y, columns * cell.width + (columns - 1) * gap.width,
                              rows * cell.height + (rows - 1) * gap.height);
    NSMatrix *matrix = [[NSMatrix alloc] initWithFrame:frame mode:NSRadioModeMatrix
                                             prototype:prototype numberOfRows:rows
                                       numberOfColumns:columns];
    [matrix setCellSize:cell];
    [matrix setIntercellSpacing:gap];
    [matrix setAllowsEmptySelection:NO];
    for (NSInteger i = 0; i < rows * columns; i++) {
        NSButtonCell *button = [matrix cellAtRow:i / columns column:i % columns];
        if ((NSUInteger)i < count) {
            [button setImage:[DSIcons artworkNamed:spec.images[i]]];
            [button setTitle:spec.options[i][0]];
            [button setTag:i];
        } else {
            [button setEnabled:NO];
            [button setTransparent:YES];
        }
    }
    return matrix;
}

// A control of the pane for `spec`: refreshed from it and applied to it.
- (void)_bindControl:(NSControl *)control toSpec:(DSAttributeSpec *)spec in:(NSView *)pane {
    [control setTarget:self];
    [control setAction:@selector(_controlChanged:)];
    if (!spec.setter) [control setEnabled:NO];
    [pane addSubview:control];
    [_specForControl setObject:spec forKey:control];
    [_valueControls addObject:control];
}

// A switch with its label at the left, right aligned, as Interface Builder
// shows them in a window's attributes; `right` is the right edge of the box.
- (NSButton *)_leftLabelSwitch:(DSAttributeSpec *)spec right:(CGFloat)right y:(CGFloat)y
                         width:(CGFloat)width in:(NSView *)pane {
    NSButton *check = [[NSButton alloc] initWithFrame:NSMakeRect(right - width, y, width, 18)];
    [check setButtonType:NSSwitchButton];
    [check setImagePosition:NSImageRight];
    [check setAlignment:NSRightTextAlignment];
    [check setTitle:spec.label];
    [check setFont:[NSFont systemFontOfSize:12]];
    [self _bindControl:check toSpec:spec in:pane];
    return check;
}

// A window's attributes laid out as Interface Builder 4.2, measured on it
// (pane coordinates, from the top): Title; the Backing and Controls boxes
// side by side, their lines 94 down and 68 apart; Options below, 134 high,
// a row each 17. Designer's Name goes in the room IB leaves above Title.
- (CGFloat)_buildWindowAttributesIn:(NSView *)pane specs:(NSArray<DSAttributeSpec *> *)specs {
    NSMutableDictionary<NSString *, DSAttributeSpec *> *spec = [NSMutableDictionary dictionary];
    for (DSAttributeSpec *s in specs) if (s.label) spec[s.label] = s;

    CGFloat y = 28;
    for (NSString *label in @[ @"Name", @"Title" ]) {
        DSAttributeSpec *s = spec[label];
        if (!s) continue;
        NSTextField *text = [self _labelWithText:[label stringByAppendingString:@":"]
                                           frame:NSMakeRect(0, y + 2, 40, 16)];
        [text setFont:[NSFont systemFontOfSize:12]];
        [pane addSubview:text];
        NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(42, y, 220, 20)];
        [field setFont:[NSFont systemFontOfSize:12]];
        [field setDelegate:self];
        if (!s.setter) [field setEditable:NO];
        [self _bindControl:field toSpec:s in:pane];
        y += 32;
    }

    // Backing: a column of radio buttons.
    CGFloat line = 94;
    [self _boxTitled:@"Backing" x:13 width:121 line:line height:68 in:pane];
    DSAttributeSpec *backing = spec[@"Backing"];
    if (backing) {
        NSButtonCell *radio = [[NSButtonCell alloc] init];
        [radio setButtonType:NSRadioButton];
        [radio setFont:[NSFont systemFontOfSize:12]];
        NSMatrix *matrix = [[NSMatrix alloc] initWithFrame:NSMakeRect(32, line + 10, 100, 57)
                                                      mode:NSRadioModeMatrix
                                                 prototype:radio
                                              numberOfRows:[backing.options count]
                                           numberOfColumns:1];
        [matrix setCellSize:NSMakeSize(100, 19)];
        [matrix setIntercellSpacing:NSZeroSize];
        for (NSUInteger i = 0; i < [backing.options count]; i++) {
            NSButtonCell *cell = [matrix cellAtRow:i column:0];
            [cell setTitle:backing.options[i][0]];
            [cell setTag:i];
        }
        [self _bindControl:matrix toSpec:backing in:pane];
    }

    // Controls: label, then the switch.
    [self _boxTitled:@"Controls" x:142 width:120 line:line height:68 in:pane];
    CGFloat row = line + 11;
    for (NSString *label in @[ @"Miniaturize", @"Close", @"Resize bar" ]) {
        if (spec[label]) [self _leftLabelSwitch:spec[label] right:244 y:row width:100 in:pane];
        row += 19;
    }

    // Options.
    line = 176;
    [self _boxTitled:@"Options" x:13 width:249 line:line height:134 in:pane];
    row = line + 13;
    for (NSString *label in @[ @"Release when closed", @"Hide on deactivate",
                               @"Visible at launch time", @"Deferred", @"One shot",
                               @"Dynamic depth limit", @"Not in Windows menu" ]) {
        if (spec[label]) [self _leftLabelSwitch:spec[label] right:204 y:row width:190 in:pane];
        row += 17;
    }
    return line + 134 + 8;
}

- (CGFloat)_buildAttributesIn:(NSView *)pane y:(CGFloat)y {
    CGFloat width = [pane frame].size.width;
    NSArray<DSAttributeSpec *> *specs = [DSInspectorSpecs attributesForObject:_object document:_document];
    if ([_object isKindOfClass:[NSWindow class]]) {
        return [self _buildWindowAttributesIn:pane specs:specs];
    }
    // The owner, custom objects and custom views: their class, chosen in a
    // list as Interface Builder; Designer's Name field above it.
    if (_object == _document.owner || [_object isKindOfClass:[DSObjectProxy class]] ||
        [_object isKindOfClass:[DSCustomView class]]) {
        CGFloat top = 25;
        for (DSAttributeSpec *s in specs) {
            if (![s.label isEqualToString:@"Name"]) continue;
            NSTextField *text = [self _labelWithText:@"Name:" frame:NSMakeRect(0, 30, 52, 16)];
            [text setFont:[NSFont systemFontOfSize:12]];
            [pane addSubview:text];
            NSTextField *field = [[NSTextField alloc] initWithFrame:
                NSMakeRect(54, 28, width - 54 - floor((width - 218) / 2), 20)];
            [field setFont:[NSFont systemFontOfSize:12]];
            [field setDelegate:self];
            [self _bindControl:field toSpec:s in:pane];
            top = 60;
        }
        return [self _buildClassListIn:pane top:top height:350 - top];
    }
    NSDictionary *switchFont = @{ NSFontAttributeName : [NSFont systemFontOfSize:11] };
    // The labels of the fields share one column, as wide as the longest.
    CGFloat labelColumn = 30;
    for (DSAttributeSpec *spec in specs) {
        if (spec.type == DSAttributeHeading || spec.type == DSAttributeBool || spec.images) continue;
        NSString *label = [spec.label stringByAppendingString:@":"];
        labelColumn = MAX(labelColumn, ceil([label sizeWithAttributes:switchFont].width) + 8);
    }

    // The open box of a heading: its top and title; rows go between left and right.
    NSString *boxTitle = nil;
    CGFloat boxTop = 0;
    CGFloat left = 8, right = width - 8;
    // A row of boxes of images, side by side, centered when complete.
    NSMutableArray<NSView *> *imageRow = [NSMutableArray array];
    __block CGFloat imageRight = 0;
    CGFloat imageBottom = 0;
    y += 6;

    void (^closeImageRow)(void) = ^{
        if (![imageRow count]) return;
        CGFloat shift = floor((width - (imageRight - 8)) / 2) - 8;
        for (NSView *view in imageRow) {
            NSRect frame = [view frame];
            frame.origin.x += shift;
            [view setFrame:frame];
        }
        [imageRow removeAllObjects];
    };

    for (NSUInteger index = 0; index < [specs count]; index++) {
        DSAttributeSpec *spec = specs[index];
        BOOL images = spec.type == DSAttributeEnum && spec.images;

        // A heading or a set of images closes the open box.
        if (spec.type == DSAttributeHeading || images) {
            if (boxTitle) {
                [self _groupBoxTitled:boxTitle frame:NSMakeRect(8, boxTop, width - 16, y - boxTop + 6)
                                   in:pane];
                y += 14;
                boxTitle = nil;
                left = 8;
                right = width - 8;
            }
        }
        if (!images && [imageRow count]) {
            closeImageRow();
            y = imageBottom + 8;
        }

        if (spec.type == DSAttributeHeading) {
            boxTitle = spec.label;
            boxTop = y;
            y += 22;
            left = 18;
            right = width - 18;
            continue;
        }

        NSControl *control = nil;
        CGFloat labelWidth = MIN(labelColumn, floor((right - left) * 0.45));
        CGFloat fieldX = left + labelWidth + 6;
        CGFloat fieldW = right - fieldX;

        if (images) {
            NSInteger columns = spec.columns > 0 ? spec.columns : (NSInteger)[spec.options count];
            NSInteger rows = ([spec.options count] + columns - 1) / columns;
            CGFloat matrixW = columns * 26, matrixH = rows * 26;
            CGFloat boxW = MAX(matrixW + 12, [spec.label sizeWithAttributes:switchFont].width + 30);
            CGFloat boxH = matrixH + 34;
            CGFloat x = [imageRow count] ? imageRight + 6 : 8;
            if ([imageRow count] && x + boxW > width - 4) {
                closeImageRow();
                y = imageBottom + 8;
                x = 8;
            }
            CGFloat top = [imageRow count] ? NSMinY([[imageRow firstObject] frame]) : y;
            NSBox *box = [self _groupBoxTitled:spec.label frame:NSMakeRect(x, top, boxW, boxH) in:pane];
            NSMatrix *matrix = [self _imageMatrixForSpec:spec
                origin:NSMakePoint(x + floor((boxW - matrixW) / 2), top + 22)];
            [imageRow addObject:box];
            [imageRow addObject:matrix];
            imageRight = x + boxW;
            imageBottom = MAX([imageRow count] > 2 ? imageBottom : 0, top + boxH);
            control = matrix;
        } else switch (spec.type) {
            case DSAttributeBool: {
                // Two switches a row when both names fit.
                CGFloat half = floor((right - left) / 2);
                DSAttributeSpec *next = index + 1 < [specs count] ? specs[index + 1] : nil;
                BOOL pair = next && next.type == DSAttributeBool && !next.images &&
                            [spec.label sizeWithAttributes:switchFont].width < half - 24 &&
                            [next.label sizeWithAttributes:switchFont].width < half - 24;
                CGFloat x = boxTitle ? left : left + 20;
                NSArray *row = pair ? @[ spec, next ] : @[ spec ];
                for (NSUInteger i = 0; i < [row count]; i++) {
                    DSAttributeSpec *s = row[i];
                    NSButton *check = [[NSButton alloc] initWithFrame:
                        NSMakeRect(x + i * half, y, pair ? half : right - x, 20)];
                    [check setButtonType:NSSwitchButton];
                    [check setTitle:s.label];
                    [check setFont:[NSFont systemFontOfSize:11]];
                    [check setTarget:self];
                    [check setAction:@selector(_controlChanged:)];
                    if (!s.setter) [check setEnabled:NO];
                    [pane addSubview:check];
                    [_specForControl setObject:s forKey:check];
                    [_valueControls addObject:check];
                }
                if (pair) index++;
                y += 22;
                continue;
            }
            case DSAttributeEnum: {
                [self _addFieldLabel:spec.label in:pane x:left y:y + 3 width:labelWidth];
                NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame:
                    NSMakeRect(fieldX, y, fieldW, 22) pullsDown:NO];
                [popUp setFont:[NSFont systemFontOfSize:11]];
                for (NSArray *option in spec.options) {
                    [popUp addItemWithTitle:option[0]];
                    [[popUp lastItem] setRepresentedObject:option[1]];
                }
                control = popUp;
                y += kRowHeight;
                break;
            }
            case DSAttributeColor: {
                [self _addFieldLabel:spec.label in:pane x:left y:y + 5 width:labelWidth];
                control = [[NSColorWell alloc] initWithFrame:NSMakeRect(fieldX, y, 44, 24)];
                y += kRowHeight + 2;
                break;
            }
            case DSAttributeText: {
                [self _addFieldLabel:spec.label in:pane x:left y:y + 3 width:labelWidth];
                NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:
                    NSMakeRect(fieldX, y, fieldW, 70)];
                [scroll setHasVerticalScroller:YES];
                [scroll setBorderType:NSBezelBorder];
                NSTextView *text = [[NSTextView alloc] initWithFrame:
                    NSMakeRect(0, 0, [scroll contentSize].width, [scroll contentSize].height)];
                [text setFont:[NSFont systemFontOfSize:11]];
                [text setDelegate:self];
                [text setRichText:NO];
                if (!spec.setter) [text setEditable:NO];
                [scroll setDocumentView:text];
                [pane addSubview:scroll];
                [_specForControl setObject:spec forKey:text];
                [_valueControls addObject:text];
                y += 76;
                continue;
            }
            default: {
                [self _addFieldLabel:spec.label in:pane x:left y:y + 3 width:labelWidth];
                NSTextField *field = [[NSTextField alloc] initWithFrame:
                    NSMakeRect(fieldX, y, fieldW, 21)];
                [field setFont:[NSFont systemFontOfSize:11]];
                [field setDelegate:self];
                if (!spec.setter) [field setEditable:NO];
                control = field;
                y += kRowHeight;
                break;
            }
        }
        [control setTarget:self];
        [control setAction:@selector(_controlChanged:)];
        if (!spec.setter) [control setEnabled:NO];
        [pane addSubview:control];
        [_specForControl setObject:spec forKey:control];
        [_valueControls addObject:control];
    }

    if ([imageRow count]) {
        closeImageRow();
        y = imageBottom + 8;
    }
    if (boxTitle) {
        [self _groupBoxTitled:boxTitle frame:NSMakeRect(8, boxTop, width - 16, y - boxTop + 6) in:pane];
        y += 14;
    }
    return y;
}

// A titled box of Interface Builder's Size inspector, centered in the pane.
// Its content view is not flipped: rows are counted from its top.
// A titled box whose top line is `line` down the pane and `height` long to
// its bottom line, as measured on Interface Builder.
- (NSBox *)_sizeBoxTitled:(NSString *)title in:(NSView *)pane line:(CGFloat)line
                   height:(CGFloat)height {
    return [self _sizeBoxTitled:title in:pane y:line - 7 height:height + 8];
}

- (NSBox *)_sizeBoxTitled:(NSString *)title in:(NSView *)pane y:(CGFloat)y height:(CGFloat)height {
    CGFloat width = 182;   // IB 4.2
    return [self _boxTitled:title x:floor(([pane frame].size.width - width) / 2) width:width
                       line:y + 7 height:height - 8 in:pane];
}

// A titled box at `x`, `width` wide, its top line `line` down the pane and
// `height` long to its bottom line, as measured on Interface Builder.
- (NSBox *)_boxTitled:(NSString *)title x:(CGFloat)x width:(CGFloat)width
                 line:(CGFloat)line height:(CGFloat)height in:(NSView *)pane {
    NSBox *box = [[NSBox alloc] initWithFrame:NSMakeRect(x, line - 7, width, height + 8)];
    [box setTitle:title];
    [box setTitleFont:[NSFont systemFontOfSize:12]];
    [box setBorderType:NSGrooveBorder];
    [box setContentViewMargins:NSMakeSize(4, 4)];
    [pane addSubview:box];
    return box;
}

// "x:" and its numeric field (62 by 20, IB's size) with its top left at p.
- (NXTNumericField *)_sizeField:(NSString *)label at:(NSPoint)p in:(NSView *)pane {
    [pane addSubview:[self _labelWithText:label frame:NSMakeRect(p.x - 20, p.y + 2, 18, 16)]];
    NXTNumericField *field = [[NXTNumericField alloc] initWithFrame:NSMakeRect(p.x, p.y, 62, 20)];
    [field setAlignment:NSLeftTextAlignment];   // as Interface Builder
    [field setFont:[NSFont systemFontOfSize:11]];
    [field setTarget:self];
    [field setAction:@selector(_sizeChanged:)];
    [field setDelegate:self];
    [pane addSubview:field];
    return field;
}

- (CGFloat)_buildSizeIn:(NSView *)pane y:(CGFloat)y {
    BOOL isWindow = [_object isKindOfClass:[NSWindow class]];
    if (!isWindow && ![_object isKindOfClass:[NSView class]]) {
        return [self _notApplicableIn:pane y:y];
    }
    // Measured on Interface Builder 4.2 (pane coordinates, from the top):
    // boxes 182 wide, the Frame box line 30 down and 64 high, Minimum Size
    // 15 below it and 62 high, then the picture, 182 by 169.
    const CGFloat boxX = floor(([pane frame].size.width - 182) / 2);   // 26 down: see -_buildPanel
    CGFloat line = 26;

    // Frame: x and y at the left, w and h at the right (for a window too:
    // its frame, title bar included).
    [self _sizeBoxTitled:@"Frame" in:pane line:line height:64];
    NXTNumericField *fx = [self _sizeField:@"x:" at:NSMakePoint(boxX + 26, line + 13) in:pane];
    NXTNumericField *fy = [self _sizeField:@"y:" at:NSMakePoint(boxX + 26, line + 37) in:pane];
    NXTNumericField *fw = [self _sizeField:@"w:" at:NSMakePoint(boxX + 111, line + 13) in:pane];
    NXTNumericField *fh = [self _sizeField:@"h:" at:NSMakePoint(boxX + 111, line + 37) in:pane];
    [fw setMinimumValue:0];
    [fh setMinimumValue:0];
    [_sizeFields addObjectsFromArray:@[ fx, fy, fw, fh ]];
    line += 64 + 15;

    if (isWindow) {
        // Minimum Size with "Current", then the picture of the window on the
        // screen. As IB there is no maximum size here: the window keeps its own.
        [self _sizeBoxTitled:@"Minimum Size" in:pane line:line height:62];
        NXTNumericField *w = [self _sizeField:@"w:" at:NSMakePoint(boxX + 28, line + 12) in:pane];
        NXTNumericField *h = [self _sizeField:@"h:" at:NSMakePoint(boxX + 28, line + 36) in:pane];
        [w setMinimumValue:0];
        [h setMinimumValue:0];
        [_sizeFields addObjectsFromArray:@[ w, h ]];
        NSButton *current = [[NSButton alloc] initWithFrame:
            NSMakeRect(boxX + 108, line + 22, 59, 22)];
        [current setTitle:@"Current"];
        [current setTag:0];
        [current setTarget:self];
        [current setAction:@selector(_currentSize:)];
        [pane addSubview:current];
        line += 62 + 16;
        return [self _buildAutoPositionIn:pane y:line];
    }
    y = line - 8;

    NSBox *springs = [self _sizeBoxTitled:@"Autosizing" in:pane y:y height:170];
    NSView *content = [springs contentView];
    NSSize area = [content bounds].size;
    _autosize = [[DSAutosizeView alloc] initWithFrame:
        NSMakeRect(floor((area.width - 140) / 2), floor((area.height - 140) / 2), 140, 140)];
    __weak DSInspectorController *weakSelf = self;
    _autosize.onChange = ^(NSUInteger mask) {
        DSInspectorController *s = weakSelf;
        if (!s) return;
        [(NSView *)s->_object setAutoresizingMask:mask];
        [s->_document objectDidChange:s->_object];
    };
    [content addSubview:_autosize];
    return y + 178;
}

// The window's auto-position: IB's picture of a window on the screen, a
// spring where the margin grows when the screen size changes.
static NSUInteger DSViewMaskFromWindowMask(NSUInteger m) {
    return ((m & GSWindowMinXMargin) ? NSViewMinXMargin : 0) |
           ((m & GSWindowMaxXMargin) ? NSViewMaxXMargin : 0) |
           ((m & GSWindowMinYMargin) ? NSViewMinYMargin : 0) |
           ((m & GSWindowMaxYMargin) ? NSViewMaxYMargin : 0);
}

static NSUInteger DSWindowMaskFromViewMask(NSUInteger m) {
    return ((m & NSViewMinXMargin) ? GSWindowMinXMargin : 0) |
           ((m & NSViewMaxXMargin) ? GSWindowMaxXMargin : 0) |
           ((m & NSViewMinYMargin) ? GSWindowMinYMargin : 0) |
           ((m & NSViewMaxYMargin) ? GSWindowMaxYMargin : 0);
}

- (CGFloat)_buildAutoPositionIn:(NSView *)pane y:(CGFloat)y {
    // IB: 176 by 165, framed in black, below the Minimum Size box.
    _autosize = [[DSAutosizeView alloc] initWithFrame:
        NSMakeRect(floor(([pane frame].size.width - 190) / 2), y - 4, 190, 177)];
    _autosize.windowMode = YES;
    __weak DSInspectorController *weakSelf = self;
    _autosize.onChange = ^(NSUInteger mask) {
        DSInspectorController *s = weakSelf;
        if (!s) return;
        [s->_document setDesignValue:@(DSWindowMaskFromViewMask(mask)) forKey:@"autoPosition"
                            ofWindow:(NSWindow *)s->_object];
    };
    [pane addSubview:_autosize];
    return y + 169;
}

// "Current": the window's present content size becomes its minimum size.
- (void)_currentSize:(id)sender {
    if (![_object isKindOfClass:[NSWindow class]] || [_sizeFields count] < 6) return;
    NSSize size = [[(NSWindow *)_object contentView] frame].size;
    NSUInteger first = 4;
    [_sizeFields[first] setDoubleValue:size.width];
    [_sizeFields[first + 1] setDoubleValue:size.height];
    [self _sizeChanged:sender];
}

#pragma mark - Values

- (void)_refreshValues {
    if (!_object || !_document) return;
    [_formatterView refresh];
    NSResponder *first = [_panel firstResponder];
    for (id control in _valueControls) {
        DSAttributeSpec *spec = [_specForControl objectForKey:control];
        // Leave the field being typed in alone.
        if ([first isKindOfClass:[NSTextView class]] &&
            ((id)[(NSTextView *)first delegate] == control || first == control)) {
            continue;
        }
        id value = spec.getter(_object, _document);
        switch (spec.type) {
            case DSAttributeBool:
                [control setState:[value boolValue] ? NSOnState : NSOffState];
                break;
            case DSAttributeEnum: {
                if ([control isKindOfClass:[NSMatrix class]]) {
                    for (NSUInteger i = 0; i < [spec.options count]; i++) {
                        if ([spec.options[i][1] isEqual:value]) [(NSMatrix *)control selectCellWithTag:i];
                    }
                    break;
                }
                NSInteger index = [control indexOfItemWithRepresentedObject:value];
                if (index < 0) {
                    for (NSInteger i = 0; i < [control numberOfItems]; i++) {
                        if ([[[control itemAtIndex:i] representedObject] isEqual:value]) index = i;
                    }
                }
                if (index >= 0) [control selectItemAtIndex:index];
                break;
            }
            case DSAttributeColor:
                if ([value isKindOfClass:[NSColor class]]) [control setColor:value];
                break;
            case DSAttributeText:
                [control setString:value ?: @""];
                break;
            case DSAttributeFont:
                [control setStringValue:value ? [NSString stringWithFormat:@"%@ %g",
                                                 [value fontName], [value pointSize]] : @""];
                break;
            default:
                [control setStringValue:value ? [value description] : @""];
                break;
        }
    }

    if ([_sizeFields count] >= 4) {
        NSRect r;
        if ([_object isKindOfClass:[NSWindow class]]) {
            NSWindow *w = _object;
            r = [w frame];
            if ([_sizeFields count] >= 6) {
                NSSize min = [w contentMinSize];
                [_sizeFields[4] setDoubleValue:min.width];
                [_sizeFields[5] setDoubleValue:min.height];
            }
        } else {
            r = [(NSView *)_object frame];
        }
        [_sizeFields[0] setDoubleValue:r.origin.x];
        [_sizeFields[1] setDoubleValue:r.origin.y];
        [_sizeFields[2] setDoubleValue:r.size.width];
        [_sizeFields[3] setDoubleValue:r.size.height];
    }
    if (_autosize.windowMode) {
        _autosize.mask = DSViewMaskFromWindowMask(
            [[_document designValueForKey:@"autoPosition" ofWindow:_object] unsignedIntValue]);
    } else if (_autosize) {
        _autosize.mask = [(NSView *)_object autoresizingMask];
    }
    [_autosize setNeedsDisplay:YES];
}

- (id)_valueOfControl:(id)control spec:(DSAttributeSpec *)spec {
    switch (spec.type) {
        case DSAttributeBool:    return @([control state] == NSOnState);
        case DSAttributeEnum:
            if ([control isKindOfClass:[NSMatrix class]]) {
                NSInteger i = [[control selectedCell] tag];
                return i >= 0 && (NSUInteger)i < [spec.options count] ? spec.options[i][1] : nil;
            }
            return [[control selectedItem] representedObject];
        case DSAttributeColor:   return [control color];
        case DSAttributeInteger: return @([control integerValue]);
        case DSAttributeDouble:  return @([control doubleValue]);
        case DSAttributeText:    return [[control string] copy];
        case DSAttributeFont: {
            NSString *text = [[control stringValue] stringByTrimmingCharactersInSet:
                              [NSCharacterSet whitespaceCharacterSet]];
            NSRange space = [text rangeOfString:@" " options:NSBackwardsSearch];
            if (space.location == NSNotFound) return nil;
            CGFloat size = [[text substringFromIndex:space.location + 1] doubleValue];
            NSString *name = [text substringToIndex:space.location];
            return size > 0 ? [NSFont fontWithName:name size:size] : nil;
        }
        default:                 return [control stringValue];
    }
}

- (void)_applyControl:(id)control {
    DSAttributeSpec *spec = [_specForControl objectForKey:control];
    if (!spec || !spec.setter || !_object) return;
    id value = [self _valueOfControl:control spec:spec];
    if (spec.type == DSAttributeFont && !value) {
        NSBeep();
        [self _refreshValues];
        return;
    }
    id object = _object;
    DSDocument *document = _document;
    // Leaving a field as it was changes nothing.
    if (value && [value isEqual:spec.getter(object, document)]) return;
    @try {
        spec.setter(object, value, document);
    } @catch (NSException *e) {
        NSLog(@"Designer: could not set %@: %@", spec.label, [e reason]);
        NSBeep();
    }
    // The setter may have replaced the object (a window's style).
    if (([[document selection] count] == 1 && [document selection][0] == object) ||
        (_applyingText && [document containsObject:object])) {
        [document objectDidChange:object];
    }
    [self _refreshValues];
}

- (void)_controlChanged:(id)sender {
    [self _applyControl:sender];
}

- (void)textDidEndEditing:(NSNotification *)note {
    id text = [note object];
    if ([_specForControl objectForKey:text]) [self _applyControl:text];
}

// Tabbing out of a field applies it, like pressing Return.
- (void)controlTextDidEndEditing:(NSNotification *)note {
    id field = [note object];
    if ([_sizeFields indexOfObjectIdenticalTo:field] != NSNotFound) {
        [self _sizeChanged:field];
    } else if ([_specForControl objectForKey:field]) {
        [self _applyControl:field];
    }
}

- (void)_sizeChanged:(id)sender {
    if (!_object || [_sizeFields count] < 4) return;
    NSRect r = NSMakeRect([_sizeFields[0] doubleValue], [_sizeFields[1] doubleValue],
                          MAX(1, [_sizeFields[2] doubleValue]), MAX(1, [_sizeFields[3] doubleValue]));
    if ([_object isKindOfClass:[NSWindow class]]) {
        NSWindow *w = _object;
        if ([_sizeFields count] >= 6) {
            [w setContentMinSize:NSMakeSize([_sizeFields[4] doubleValue], [_sizeFields[5] doubleValue])];
        }
        [w setFrame:r display:YES];
    } else {
        NSView *view = _object;
        [[view superview] setNeedsDisplayInRect:[view frame]];
        [view setFrame:r];
    }
    [_document objectDidChange:_object];
}

#pragma mark - Sound and Image inspectors

// Interface Builder 4.2's Image Inspector, measured on it: the image at its
// size (scaled down if larger) in a frame, its size in pixels below.
- (CGFloat)_buildImageIn:(NSView *)pane {
    DSResourceRef *resource = _object;
    NSImage *image = [resource image];
    NSBox *frame = [[NSBox alloc] initWithFrame:NSMakeRect(20, 63, 232, 224)];
    [frame setTitlePosition:NSNoTitle];
    [frame setBorderType:NSBezelBorder];
    [frame setContentViewMargins:NSZeroSize];
    NSImageView *view = [[NSImageView alloc] initWithFrame:[[frame contentView] bounds]];
    [view setImageFrameStyle:NSImageFrameNone];
    [view setImageScaling:NSScaleProportionally];   // only down: at most its size
    [view setImageAlignment:NSImageAlignCenter];
    [view setEditable:NO];
    [view setImage:image];
    [frame setContentView:view];
    [pane addSubview:frame];

    // The size in pixels of its first bitmap, else in points.
    NSSize size = image ? [image size] : NSZeroSize;
    for (NSImageRep *rep in [image representations]) {
        if ([rep pixelsWide] > 0) {
            size = NSMakeSize([rep pixelsWide], [rep pixelsHigh]);
            break;
        }
    }
    NSString *texts[2] = { [NSString stringWithFormat:@"Width:  %.0f", size.width],
                           [NSString stringWithFormat:@"Height:  %.0f", size.height] };
    CGFloat xs[2] = { 53, 154 };
    for (int i = 0; i < 2; i++) {
        NSTextField *label = [self _labelWithText:texts[i] frame:NSMakeRect(xs[i], 290, 95, 16)];
        [label setFont:[NSFont systemFontOfSize:12]];
        [label setAlignment:NSLeftTextAlignment];
        [pane addSubview:label];
    }
    return 312;
}

// The pictures of the Sound Inspector's buttons, drawn as Interface
// Builder's: an outline, etched.
static NSImage *DSSoundButtonImage(NSString *kind, BOOL enabled) {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(24, 24)];
    [image lockFocus];
    for (int pass = 0; pass < 2; pass++) {
        NSBezierPath *path = [NSBezierPath bezierPath];
        CGFloat o = pass == 0 ? 0.5 : -0.5;   // the white line, then the dark one
        if ([kind isEqualToString:@"Stop"]) {
            [path appendBezierPathWithRect:NSMakeRect(3.5 + o, 3.5 - o, 16, 16)];
        } else if ([kind isEqualToString:@"Play"]) {
            [path moveToPoint:NSMakePoint(4.5 + o, 2.5 - o)];
            [path lineToPoint:NSMakePoint(21.5 + o, 11.5 - o)];
            [path lineToPoint:NSMakePoint(4.5 + o, 20.5 - o)];
            [path closePath];
        } else if ([kind isEqualToString:@"Pause"]) {
            [path appendBezierPathWithRect:NSMakeRect(4.5 + o, 3.5 - o, 6, 16)];
            [path appendBezierPathWithRect:NSMakeRect(13.5 + o, 3.5 - o, 6, 16)];
        } else {
            [path appendBezierPathWithOvalInRect:NSMakeRect(3.5 + o, 3.5 - o, 16, 16)];
        }
        if (pass == 0) [[NSColor whiteColor] set];
        else [enabled ? [NSColor blackColor] : [NSColor colorWithCalibratedWhite:0.33 alpha:1] set];
        [path setLineWidth:1];
        [path stroke];
    }
    [image unlockFocus];
    return image;
}

// Interface Builder 4.2's Sound Inspector, measured on it: the sound drawn,
// a meter, the Stop, Play, Pause and Record buttons, and Revert and OK.
// Designer plays sounds; it does not record or edit them.
- (CGFloat)_buildSoundIn:(NSView *)pane {
    DSResourceRef *resource = _object;
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(29, 58, 215, 137)];
    [scroll setHasHorizontalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    DSWaveformView *wave = [[DSWaveformView alloc] initWithFrame:
        NSMakeRect(0, 0, [scroll contentSize].width, [scroll contentSize].height)];
    [scroll setDocumentView:wave];
    [wave setSoundData:[resource dataInDocument:_document]];
    [pane addSubview:scroll];

    NSBox *meter = [[NSBox alloc] initWithFrame:NSMakeRect(29, 205, 216, 22)];
    [meter setTitlePosition:NSNoTitle];
    [meter setBorderType:NSBezelBorder];
    [meter setBoxType:NSBoxCustom];
    [meter setFillColor:[NSColor colorWithCalibratedWhite:0.33 alpha:1]];
    [pane addSubview:meter];

    NSArray *kinds = @[ @"Stop", @"Play", @"Pause", @"Record" ];
    SEL actions[4] = { @selector(_stopSound:), @selector(_playSound:), @selector(_pauseSound:), NULL };
    for (NSUInteger i = 0; i < 4; i++) {
        BOOL enabled = actions[i] != NULL;
        CGFloat x = 29 + i * 56;
        NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(x, 235, 49, 31)];
        [button setImagePosition:NSImageOnly];
        [button setImage:DSSoundButtonImage(kinds[i], enabled)];
        [button setTarget:self];
        [button setAction:actions[i]];
        [button setEnabled:enabled];
        [pane addSubview:button];
        NSTextField *label = [self _labelWithText:kinds[i] frame:NSMakeRect(x - 4, 267, 57, 15)];
        [label setFont:[NSFont systemFontOfSize:12]];
        [label setAlignment:NSCenterTextAlignment];
        if (!enabled) [label setTextColor:[NSColor darkGrayColor]];
        [pane addSubview:label];
    }
    CGFloat xs[2] = { 24, 145 };
    NSArray *titles = @[ @"Revert", @"OK" ];
    for (int i = 0; i < 2; i++) {
        NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(xs[i], 337, 104, 24)];
        [button setTitle:titles[i]];
        [button setEnabled:NO];   // nothing recorded to keep or undo
        [pane addSubview:button];
    }
    return 370;
}

- (void)_playSound:(id)sender {
    if (![_object isKindOfClass:[DSResourceRef class]]) return;
    if (_sound && ![_sound isPlaying] && [_sound resume]) return;   // after Pause
    [_sound stop];
    _sound = [(DSResourceRef *)_object soundInDocument:_document];
    if (![_sound play]) NSBeep();
}

- (void)_stopSound:(id)sender {
    [_sound stop];
    _sound = nil;
}

- (void)_pauseSound:(id)sender {
    if ([_sound isPlaying]) [_sound pause];
}

#pragma mark - Help pane

// The help files of the interface: the .rtf and .rtfd of the Help folder
// next to it (English.lproj/Help for English.lproj/Main.gorm), as Interface
// Builder lists those of the project.
- (NSArray<NSString *> *)_helpTopics {
    NSString *path = [[_document fileURL] path];
    if (!path) return @[];
    NSString *dir = [path stringByDeletingLastPathComponent];
    NSString *parent = [dir stringByDeletingLastPathComponent];
    NSMutableOrderedSet *topics = [NSMutableOrderedSet orderedSet];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *help in @[ [dir stringByAppendingPathComponent:@"Help"],
                              [parent stringByAppendingPathComponent:@"Help"],
                              [parent stringByAppendingPathComponent:@"English.lproj/Help"] ]) {
        NSDirectoryEnumerator *files = [fm enumeratorAtPath:help];
        for (NSString *file in files) {
            NSString *ext = [[file pathExtension] lowercaseString];
            if ([ext isEqualToString:@"rtfd"]) [files skipDescendents];
            if ([ext isEqualToString:@"rtf"] || [ext isEqualToString:@"rtfd"]) [topics addObject:file];
        }
    }
    NSString *current = [_document helpTopicForObject:_object];
    if (current) [topics addObject:current];
    return [[topics array] sortedArrayUsingSelector:@selector(compare:)];
}

// Interface Builder 4.2's Help inspector, measured on it: the tool tip, the
// list of help topics, and the topic connected with its button below.
- (CGFloat)_buildHelpIn:(NSView *)pane y:(CGFloat)y {
    id object = _object;
    if (![object isKindOfClass:[NSView class]] && ![object isKindOfClass:[NSWindow class]] &&
        ![object isKindOfClass:[NSMenuItem class]]) {
        return [self _notApplicableIn:pane y:y];
    }
    CGFloat width = [pane frame].size.width;
    BOOL tips = [object respondsToSelector:@selector(setToolTip:)];
    DSAttributeSpec *tip = [DSAttributeSpec label:@"Tool Tip" type:DSAttributeString
        getter:^id(id o, DSDocument *d) {
            return [o respondsToSelector:@selector(toolTip)] ? [o toolTip] : nil;
        }
        setter:tips ? ^(id o, id v, DSDocument *d) { [o setToolTip:[v length] ? v : nil]; } : nil];
    NSTextField *label = [self _labelWithText:@"Tool Tip:" frame:NSMakeRect(4, 12, 54, 16)];
    [label setFont:[NSFont systemFontOfSize:12]];
    if (!tips) [label setTextColor:[NSColor darkGrayColor]];
    [pane addSubview:label];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(62, 10, width - 70, 20)];
    [field setFont:[NSFont systemFontOfSize:12]];
    [field setDelegate:self];
    if (!tips) [field setEditable:NO];
    [self _bindControl:field toSpec:tip in:pane];

    __weak DSInspectorController *weakSelf = self;
    _helpList = [[DSListView alloc] initWithFrame:NSMakeRect(6, 35, width - 12, 290)
                                            title:@"Help Topics"];
    _helpList.onSelect = ^(NSString *item) {
        DSInspectorController *s = weakSelf;
        if (!s) return;
        s->_selectedTopic = item;
        [s _refreshHelp];
    };
    _helpList.onDoubleClick = ^(NSString *item) { [weakSelf _connectHelp:nil]; };
    [pane addSubview:_helpList];

    _helpStatus = [self _labelWithText:@"" frame:NSMakeRect(6, 336, width - 96, 16)];
    [_helpStatus setFont:[NSFont systemFontOfSize:12]];
    [_helpStatus setAlignment:NSLeftTextAlignment];
    [[_helpStatus cell] setLineBreakMode:NSLineBreakByTruncatingMiddle];
    [pane addSubview:_helpStatus];
    _helpButton = [[NSButton alloc] initWithFrame:NSMakeRect(width - 84, 332, 78, 24)];
    [_helpButton setTarget:self];
    [_helpButton setAction:@selector(_connectHelp:)];
    [pane addSubview:_helpButton];

    _helpList.items = [self _helpTopics];
    if (!_selectedTopic) _selectedTopic = [_document helpTopicForObject:object];
    [self _refreshHelp];
    return 366;
}

- (void)_refreshHelp {
    if (!_helpList) return;
    NSString *connected = [_document helpTopicForObject:_object];
    _helpList.selectedItem = _selectedTopic;
    if (connected) {
        [_helpStatus setStringValue:[@"Connected to:  " stringByAppendingString:
                                     [connected lastPathComponent]]];
    } else {
        [_helpStatus setStringValue:[_helpList.items count] ? @"Not connected"
                                                            : @"No help files in Help"];
    }
    BOOL disconnect = connected && (!_selectedTopic || [_selectedTopic isEqualToString:connected]);
    [_helpButton setTitle:disconnect ? @"Disconnect" : @"Connect"];
    [_helpButton setEnabled:disconnect || _selectedTopic != nil];
}

- (void)_connectHelp:(id)sender {
    NSString *connected = [_document helpTopicForObject:_object];
    BOOL disconnect = connected && (!_selectedTopic || [_selectedTopic isEqualToString:connected]);
    if (disconnect) {
        [_document setHelpTopic:nil forObject:_object];
        _selectedTopic = nil;
    } else if (_selectedTopic) {
        [_document setHelpTopic:_selectedTopic forObject:_object];
    }
    [self _refreshHelp];
}

#pragma mark - Connections pane

- (NSString *)_describe:(id)object {
    NSString *name = [_document displayNameForObject:object];
    NSString *cls = [_document classNameForObject:object];
    // An unnamed view shows its class, as Interface Builder: "NSTextField".
    if ([name isEqualToString:cls] || [cls hasSuffix:name]) return cls;
    return [NSString stringWithFormat:@"%@ (%@)", name, cls];
}

- (CGFloat)_buildConnectionsIn:(NSView *)pane y:(CGFloat)y {
    CGFloat width = [pane frame].size.width;
    __weak DSInspectorController *weakSelf = self;
    // Measured on Interface Builder 4.2: lists 4 pixels from the edges, the
    // outlets and actions 221 high, the connections 96, and two buttons of
    // 105 centred below them.
    y -= 6;
    CGFloat half = floor((width - 10) / 2);

    _outletList = [[DSListView alloc] initWithFrame:NSMakeRect(4, y, half, 221) title:@"Outlets"];
    _outletList.showsMarkers = YES;
    _outletList.onSelect = ^(NSString *item) { [weakSelf _outletSelected:item]; };
    _outletList.onDoubleClick = ^(NSString *item) { [weakSelf _connect:nil]; };
    [pane addSubview:_outletList];

    _actionList = [[DSListView alloc] initWithFrame:NSMakeRect(6 + half, y, width - 10 - half, 221)
                                              title:@""];
    _actionList.showsMarkers = YES;
    _actionList.onSelect = ^(NSString *item) { [weakSelf _actionSelected:item]; };
    _actionList.onDoubleClick = ^(NSString *item) { [weakSelf _connect:nil]; };
    [pane addSubview:_actionList];
    y += 234;

    // As Interface Builder: the list of connections, then the buttons.
    _connectionList = [[DSListView alloc] initWithFrame:NSMakeRect(4, y, width - 8, 96)
                                                  title:@"Connections" secondTitle:@""];
    _connectionList.onSelect = ^(NSString *item) { [weakSelf _connectionSelected:item]; };
    [pane addSubview:_connectionList];
    y += 102;

    CGFloat mid = floor(width / 2);
    _disconnectButton = [[NSButton alloc] initWithFrame:NSMakeRect(mid - 113, y, 105, 24)];
    [_disconnectButton setTitle:@"Revert"];
    [_disconnectButton setTarget:self];
    [_disconnectButton setAction:@selector(_revert:)];
    [pane addSubview:_disconnectButton];
    _connectButton = [[NSButton alloc] initWithFrame:NSMakeRect(mid + 9, y, 105, 24)];
    [_connectButton setTitle:@"Connect"];
    [_connectButton setTarget:self];
    [_connectButton setAction:@selector(_connectOrDisconnect:)];
    [pane addSubview:_connectButton];
    y += 30;

    [self _refreshConnections];
    return y;
}

- (void)_refreshConnections {
    DSDocument *doc = _document;
    id source = _object;
    if (!_outletList || !doc || !source) return;

    NSArray *outlets = [DSClassInfo outletsOfClass:[doc classNameForObject:source] document:doc];
    NSMutableSet *connectedOutlets = [NSMutableSet set];
    for (DSConnection *c in [doc connectionsFromObject:source]) {
        [connectedOutlets addObject:c.isAction ? DSTargetOutlet : c.label];
    }
    id destination = doc.pendingDestination;
    if (!_selectedOutlet && destination && [outlets containsObject:DSTargetOutlet]) {
        _selectedOutlet = DSTargetOutlet;
    }
    _outletList.items = outlets;
    _outletList.markedItems = connectedOutlets;
    _outletList.selectedItem = _selectedOutlet;

    BOOL target = [_selectedOutlet isEqualToString:DSTargetOutlet];
    DSConnection *action = [doc actionConnectionFrom:source];
    NSArray *actions = @[];
    NSSet *connectedActions = [NSSet set];
    if (target) {
        id actionTarget = destination ?: action.destination;
        if (actionTarget) {
            actions = [DSClassInfo actionsOfClass:[doc classNameForObject:actionTarget] document:doc];
        }
        if (action && action.destination == actionTarget) {
            connectedActions = [NSSet setWithObject:action.label];
            if (!_selectedAction) _selectedAction = action.label;
        }
    }
    // As Interface Builder: the list has a title only for the target's actions.
    [_actionList setTitle:target ? @"Actions" : @""];
    _actionList.items = actions;
    _actionList.markedItems = connectedActions;
    _actionList.selectedItem = _selectedAction;

    DSConnection *outlet = (_selectedOutlet && !target)
        ? [doc outletConnectionFrom:source outlet:_selectedOutlet] : nil;
    if (destination) {
        [_connectButton setToolTip:[NSString stringWithFormat:@"Destination: %@",
                                           [self _describe:destination]]];
    } else if (outlet) {
        [_connectButton setToolTip:[NSString stringWithFormat:@"Connected to: %@",
                                           [self _describe:outlet.destination]]];
    } else {
        [_connectButton setToolTip:@"Control-drag from the object to the destination "
                                          @"to make a connection."];
    }
    // Interface Builder: one button, Connect for a new destination, Disconnect
    // for the connection already made; Revert drops the new destination.
    DSConnection *current = target ? action : outlet;
    BOOL canConnect = destination && _selectedOutlet && (!target || _selectedAction) &&
        (!current || current.destination != destination ||
         (target && ![_selectedAction isEqualToString:current.label]));
    BOOL canDisconnect = !canConnect && current != nil &&
        (!target || !_selectedAction || [_selectedAction isEqualToString:current.label]);
    [_connectButton setTitle:canDisconnect ? @"Disconnect" : @"Connect"];
    [_connectButton setEnabled:canConnect || canDisconnect];
    [_disconnectButton setEnabled:destination != nil && (!current || current.destination != destination)];

    NSMutableArray *items = [NSMutableArray array];
    NSMutableArray *listed = [NSMutableArray array];
    for (DSConnection *c in [doc connectionsFromObject:source]) {
        [items addObject:[NSString stringWithFormat:@"%@\t%@", c.label, [self _describe:c.destination]]];
        [listed addObject:c];
    }
    for (DSConnection *c in [doc connectionsToObject:source]) {
        [items addObject:[NSString stringWithFormat:@"\u2190 %@\t%@", c.label, [self _describe:c.source]]];
        [listed addObject:c];
    }
    _listedConnections = listed;
    _connectionList.items = items;
}

// Shows where an existing connection goes, unless the user dragged a new
// destination that has not been used yet.
- (void)_browseDestination:(id)destination {
    DSDocument *doc = _document;
    if (destination == doc.pendingDestination) return;
    [doc setPendingConnectionFrom:_object to:destination];
}

- (void)_outletSelected:(NSString *)outlet {
    _selectedOutlet = [outlet copy];
    _selectedAction = nil;
    DSDocument *doc = _document;
    if (outlet && !doc.pendingDestination) {
        DSConnection *c = [outlet isEqualToString:DSTargetOutlet]
            ? [doc actionConnectionFrom:_object] : [doc outletConnectionFrom:_object outlet:outlet];
        if (c) {
            [self _browseDestination:c.destination];
            return;
        }
    }
    [self _refreshConnections];
}

- (void)_actionSelected:(NSString *)action {
    _selectedAction = [action copy];
    [self _refreshConnections];
}

- (void)_connectionSelected:(NSString *)item {
    NSUInteger index = item ? [[_connectionList items] indexOfObject:item] : NSNotFound;
    if (index == NSNotFound || index >= [_listedConnections count]) return;
    DSConnection *c = _listedConnections[index];
    DSDocument *doc = _document;
    if (c.source != _object) {
        // An incoming connection: inspect its source.
        [doc setSelection:@[ c.source ]];
    }
    _connectionsSource = c.source;
    _selectedOutlet = c.isAction ? DSTargetOutlet : c.label;
    _selectedAction = c.isAction ? c.label : nil;
    [doc setPendingConnectionFrom:c.source to:c.destination];
    if (_object != c.source) [self _inspect];
}

- (void)_connect:(id)sender {
    DSDocument *doc = _document;
    id destination = doc.pendingDestination;
    if (!destination || !_selectedOutlet || !_object) {
        NSBeep();
        return;
    }
    if ([_selectedOutlet isEqualToString:DSTargetOutlet]) {
        if (!_selectedAction) {
            NSBeep();
            return;
        }
        [doc connectAction:_selectedAction from:_object to:destination];
    } else {
        [doc connectOutlet:_selectedOutlet from:_object to:destination];
    }
}

- (void)_connectOrDisconnect:(id)sender {
    if ([[_connectButton title] isEqualToString:@"Disconnect"]) [self _disconnect:sender];
    else [self _connect:sender];
}

- (void)_revert:(id)sender {
    DSDocument *doc = _document;
    DSConnection *c = nil;
    if (_selectedOutlet) {
        c = [_selectedOutlet isEqualToString:DSTargetOutlet]
            ? [doc actionConnectionFrom:_object] : [doc outletConnectionFrom:_object outlet:_selectedOutlet];
    }
    if (c) {
        [doc setPendingConnectionFrom:_object to:c.destination];
        if (c.isAction) _selectedAction = c.label;
    } else {
        [doc setPendingConnectionFrom:nil to:nil];
    }
    [self _refreshConnections];
}

- (void)_disconnect:(id)sender {
    DSDocument *doc = _document;
    DSConnection *c = [_selectedOutlet isEqualToString:DSTargetOutlet]
        ? [doc actionConnectionFrom:_object]
        : [doc outletConnectionFrom:_object outlet:_selectedOutlet];
    if (!c) {
        NSBeep();
        return;
    }
    [doc removeConnection:c];
}

- (void)_connectionsChanged:(NSNotification *)note {
    if (!_panel || [note object] != _document) return;
    if (_pane == DSInspectorConnections && _outletList) [self _refreshConnections];
}

#pragma mark - Custom Class pane

- (NSString *)_baseClassOf:(id)object {
    DSDocument *doc = _document;
    if (object == doc.firstResponder || ([DSDocument isPart:object] && ![object isKindOfClass:[NSView class]])) return nil;
    if (object == doc.owner || [object isKindOfClass:[DSObjectProxy class]]) return @"NSObject";
    if ([object isKindOfClass:[DSCustomView class]]) return @"NSView";
    return NSStringFromClass([object class]);
}

- (CGFloat)_buildCustomClassIn:(NSView *)pane y:(CGFloat)y {
    if (![self _baseClassOf:_object]) return [self _notApplicableIn:pane y:y];
    return [self _buildClassListIn:pane top:25 height:325];
}

// Interface Builder's list of the classes the object can be, 218 wide and
// centered, `top` down the pane. A new class is made with Classes > Subclass.
- (CGFloat)_buildClassListIn:(NSView *)pane top:(CGFloat)top height:(CGFloat)height {
    CGFloat width = [pane frame].size.width;
    __weak DSInspectorController *weakSelf = self;
    _classList = [[DSListView alloc] initWithFrame:
        NSMakeRect(floor((width - 218) / 2), top, 218, height) title:@"Class"];
    _classList.onSelect = ^(NSString *item) {
        DSInspectorController *s = weakSelf;
        if (!s || !item) return;
        [s->_document setCustomClass:item forObject:s->_object];
        [s->_panel setTitle:[DSInspectorSpecs inspectorTitleForObject:s->_object
                                                                         document:s->_document]];
    };
    [pane addSubview:_classList];
    [self _refreshClassList];
    return top + height + 8;
}

- (void)_refreshClassList {
    NSString *base = [self _baseClassOf:_object];
    if (!_classList || !base) return;
    NSMutableArray *classes = [[DSClassInfo classesKindOf:base document:_document] mutableCopy];
    if ([base isEqualToString:@"NSObject"]) {
        // Objects and the owner are not views or windows.
        for (NSString *name in [classes copy]) {
            if ([DSClassInfo isClass:name kindOf:@"NSView" document:_document] ||
                [DSClassInfo isClass:name kindOf:@"NSWindow" document:_document]) {
                [classes removeObject:name];
            }
        }
    }
    else if (![_object isKindOfClass:[DSCustomView class]]) {
        // A window cannot be read back as a panel, nor a button as a pop-up
        // button: only the class of the object and those of the document made from it.
        for (NSString *name in [classes copy]) {
            NSString *c = name;
            while ([DSClassInfo isCustomClass:c document:_document]) c = [DSClassInfo superclassOf:c document:_document];
            if (![c isEqualToString:base]) [classes removeObject:name];
        }
    }
    NSString *current = [_document classNameForObject:_object];
    if (_object == _document.owner && ![classes containsObject:@"NSApplication"]) {
        [classes insertObject:@"NSApplication" atIndex:1];
    }
    if (current && ![classes containsObject:current]) [classes addObject:current];
    [classes sortUsingSelector:@selector(compare:)];   // as Interface Builder
    _classList.items = classes;
    _classList.selectedItem = current;
}


@end

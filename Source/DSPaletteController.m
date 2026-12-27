/*
   Project: Designer
   Module:  DSPaletteController

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSPaletteController.h"
#import "DSPaletteItems.h"
#import "DSIcons.h"
#import "DSDocument.h"

// Interface Builder 4.2: a 272-point window, buttons of 52 x 46 with a
// scroller under them, and a 262 x 152 palette.
static const NSSize kPaletteSize = { 262, 152 };
static const NSSize kSelectorCell = { 52, 46 };
static const CGFloat kSelectorGap = 14.0;
static const CGFloat kWindowWidth = 272.0;

// ── Palette content ───────────────────────────────────────────────────────────
// Shows the palette's objects: real views for view items, icons with a title
// for the others. It receives every click and starts a drag with the item.

@interface DSPaletteView : NSView
- (instancetype)initWithPalette:(NSString *)palette;
@end

// The delegate of the browser sample of the palette: no rows, a title.
@interface DSSampleBrowserDelegate : NSObject <NSBrowserDelegate>
+ (instancetype)shared;
@end

@implementation DSSampleBrowserDelegate
+ (instancetype)shared {
    static DSSampleBrowserDelegate *shared;
    if (!shared) shared = [[self alloc] init];
    return shared;
}
- (NSInteger)browser:(NSBrowser *)browser numberOfRowsInColumn:(NSInteger)column {
    return 0;
}
- (void)browser:(NSBrowser *)browser willDisplayCell:(id)cell atRow:(NSInteger)row
         column:(NSInteger)column {
}
- (NSString *)browser:(NSBrowser *)browser titleOfColumn:(NSInteger)column {
    return column == 0 ? @"Browser" : @"";
}
@end

@implementation DSPaletteView {
    NSString *_palette;
    NSString *_draggedItem;
}

- (instancetype)initWithPalette:(NSString *)palette {
    if ((self = [super initWithFrame:NSMakeRect(0, 0, kPaletteSize.width, kPaletteSize.height)])) {
        _palette = [palette copy];
        for (NSString *item in [DSPaletteItems itemsForPalette:palette]) {
            if (![DSPaletteItems isViewItem:item]) continue;
            NSView *view = [DSPaletteItems createObjectForItem:item];
            [view setFrame:[DSPaletteItems paletteFrameForItem:item]];
            if ([view isKindOfClass:[NSMatrix class]]) {
                NSMatrix *m = (NSMatrix *)view;
                NSSize gap = [m intercellSpacing];
                NSInteger rows = MAX(1, [m numberOfRows]);
                [m setCellSize:NSMakeSize([view frame].size.width,
                    ([view frame].size.height - gap.height * (rows - 1)) / rows)];
            }
            if ([item isEqualToString:@"Title"]) [(NSTextField *)view setFont:[NSFont systemFontOfSize:16]];
            if ([view isKindOfClass:[NSImageView class]]) {
                [(NSImageView *)view setImage:[DSIcons artworkNamed:@"sampleImage_nib"]];
            }
            if ([view isKindOfClass:[NSBrowser class]]) {
                // Only this sample: it says "Browser" as in Interface Builder.
                [(NSBrowser *)view setDelegate:[DSSampleBrowserDelegate shared]];
                [(NSBrowser *)view setMaxVisibleColumns:2];
                [(NSBrowser *)view setSeparatesColumns:YES];
                [(NSBrowser *)view loadColumnZero];
            }
            if ([view isKindOfClass:[NSScrollView class]] &&
                [[(NSScrollView *)view documentView] isKindOfClass:[NSTableView class]]) {
                for (NSTableColumn *column in [[(NSScrollView *)view documentView] tableColumns]) {
                    [[column headerCell] setStringValue:@""];
                }
            }
            [self addSubview:view];
        }
    }
    return self;
}

- (NSView *)hitTest:(NSPoint)point {
    return NSPointInRect([self convertPoint:point fromView:[self superview]], [self bounds])
           ? self : nil;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)drawRect:(NSRect)dirty {
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(dirty);
    NSDictionary *attrs = @{ NSFontAttributeName : [NSFont systemFontOfSize:11] };
    for (NSString *item in [DSPaletteItems itemsForPalette:_palette]) {
        if ([DSPaletteItems isViewItem:item]) continue;
        BOOL labelled = ![item isEqualToString:DSPaletteItemWindow] &&
                        ![item isEqualToString:DSPaletteItemPanel];   // the art has it
        NSRect frame = [DSPaletteItems paletteFrameForItem:item];
        [[DSPaletteItems iconForItem:item] drawInRect:frame fromRect:NSZeroRect
                                            operation:NSCompositeSourceOver fraction:1.0];
        if (!labelled) continue;
        NSString *title = [DSPaletteItems titleForItem:item];
        NSSize size = [title sizeWithAttributes:attrs];
        [title drawAtPoint:NSMakePoint(NSMidX(frame) - size.width / 2.0,
                                       frame.origin.y - size.height - 2)
            withAttributes:attrs];
    }
}

- (NSString *)_itemAtPoint:(NSPoint)point {
    for (NSString *item in [[DSPaletteItems itemsForPalette:_palette] reverseObjectEnumerator]) {
        if (NSPointInRect(point, NSInsetRect([DSPaletteItems paletteFrameForItem:item], -2, -2))) {
            return item;
        }
    }
    return nil;
}

// The art backend reads the wrong place of the window, also out of its memory,
// for a flipped view as a button is, and for a rectangle that is not at the
// origin. So the whole palette is read, and the piece is taken from it.
- (NSBitmapImageRep *)_pixelsInRect:(NSRect)rect {
    NSBitmapImageRep *all = [self bitmapImageRepForCachingDisplayInRect:[self bounds]];
    if (!all || [all isPlanar] || [all bitsPerSample] != 8) return nil;
    rect = NSIntegralRect(rect);
    NSInteger width = NSWidth(rect), height = NSHeight(rect), size = [all samplesPerPixel];
    NSInteger x = NSMinX(rect), y = [all pixelsHigh] - NSMaxY(rect);    // the rows go from the top
    if ([all bitsPerPixel] != size * 8 || x < 0 || y < 0 || width < 1 || height < 1 ||
        x + width > [all pixelsWide] || y + height > [all pixelsHigh]) return nil;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height
        bitsPerSample:8 samplesPerPixel:size hasAlpha:[all hasAlpha] isPlanar:NO
        colorSpaceName:[all colorSpaceName] bytesPerRow:width * size bitsPerPixel:size * 8];
    for (NSInteger row = 0; row < height; row++) {
        memcpy([rep bitmapData] + row * width * size,
               [all bitmapData] + (y + row) * [all bytesPerRow] + x * size, width * size);
    }
    return rep;
}

- (NSImage *)_dragImageForItem:(NSString *)item {
    NSRect frame = [DSPaletteItems paletteFrameForItem:item];
    if (![DSPaletteItems isViewItem:item]) return [DSPaletteItems iconForItem:item];
    for (NSView *view in [self subviews]) {
        if (!NSEqualRects([view frame], frame)) continue;
        NSBitmapImageRep *rep = [self _pixelsInRect:frame];
        if (rep) {
            NSImage *image = [[NSImage alloc] initWithSize:frame.size];
            [image addRepresentation:rep];
            return image;
        }
    }
    NSImage *image = [[NSImage alloc] initWithSize:frame.size];
    [image lockFocus];
    [[NSColor darkGrayColor] set];
    NSFrameRect(NSMakeRect(0, 0, frame.size.width, frame.size.height));
    [image unlockFocus];
    return image;
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    NSString *item = [self _itemAtPoint:p];
    if (!item) return;

    // Start the drag only once the mouse moves.
    NSEvent *drag = [[self window] nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask];
    if ([drag type] == NSLeftMouseUp) return;

    NSPasteboard *pb = [NSPasteboard pasteboardWithName:NSDragPboard];
    [pb declareTypes:@[ DSPaletteItemPboardType ] owner:nil];
    [pb setString:item forType:DSPaletteItemPboardType];

    NSRect frame = [DSPaletteItems paletteFrameForItem:item];
    _draggedItem = item;
    [self dragImage:[self _dragImageForItem:item]
                 at:frame.origin
             offset:NSZeroSize
              event:event
         pasteboard:pb
             source:self
          slideBack:YES];
}

- (NSDragOperation)draggingSourceOperationMaskForLocal:(BOOL)isLocal {
    return NSDragOperationCopy;
}

// A window or panel dropped outside Designer's windows is created there,
// with its top-left corner at the drop point.
- (void)draggedImage:(NSImage *)image endedAt:(NSPoint)screenPoint
           operation:(NSDragOperation)operation {
    NSString *item = _draggedItem;
    _draggedItem = nil;
    if (operation != NSDragOperationNone || !item) return;
    if (![item isEqualToString:DSPaletteItemWindow] && ![item isEqualToString:DSPaletteItemPanel]) {
        return;
    }
    DSDocument *document = [DSDocument activeDocument];
    if (!document) return;
    NSWindow *window = [DSPaletteItems createWindowOfKind:item];
    NSRect frame = [window frame];
    [window setFrameTopLeftPoint:NSMakePoint(screenPoint.x, screenPoint.y + frame.size.height)];
    [document addTopLevelObject:window];
    [document setSelection:@[ window ]];
    [document showWindow:window];
}

@end

// ── Palettes panel ────────────────────────────────────────────────────────────

@implementation DSPaletteController {
    NSPanel *_panel;
    NSMatrix *_selector;
    NSView *_container;
    NSMutableDictionary<NSString *, DSPaletteView *> *_views;
}

+ (instancetype)sharedController {
    static DSPaletteController *shared;
    if (!shared) shared = [[self alloc] init];
    return shared;
}

- (void)_buildPanel {
    NSArray *palettes = [DSPaletteItems palettes];
    CGFloat selectorHeight = kSelectorCell.height + [NSScroller scrollerWidth] + 8;
    // Measured on Interface Builder 4.2: the palette box 80 below the title,
    // the selector above it, and a resize bar at the bottom.
    NSRect content = NSMakeRect(0, 0, kWindowWidth, kPaletteSize.height + selectorHeight + 21);
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    content.origin = NSMakePoint(NSMaxX(screen) - content.size.width - 90,
                                 NSMaxY(screen) - content.size.height - 40);
    _panel = [[NSPanel alloc] initWithContentRect:content
                                        styleMask:NSTitledWindowMask | NSClosableWindowMask |
                                                  NSResizableWindowMask
                                          backing:NSBackingStoreBuffered
                                            defer:NO];
    [_panel setFloatingPanel:YES];
    [_panel setBecomesKeyOnlyIfNeeded:YES];
    [_panel setHidesOnDeactivate:YES];
    // IB's resize bar, on a window of fixed size.
    [_panel setMinSize:[_panel frame].size];
    [_panel setMaxSize:[_panel frame].size];
    [_panel setFrameAutosaveName:@"DesignerPalettes"];

    NSButtonCell *proto = [[NSButtonCell alloc] init];
    [proto setButtonType:NSOnOffButton];
    [proto setImagePosition:NSImageOnly];
    [proto setBordered:YES];
    NSUInteger count = [palettes count];
    CGFloat width = count * kSelectorCell.width + (count - 1) * kSelectorGap + 2 * kSelectorGap / 2;
    _selector = [[NSMatrix alloc] initWithFrame:NSMakeRect(0, 0, width, kSelectorCell.height + 4)
                                           mode:NSRadioModeMatrix
                                      prototype:proto
                                   numberOfRows:1
                                numberOfColumns:count];
    [_selector setCellSize:kSelectorCell];
    [_selector setIntercellSpacing:NSMakeSize(kSelectorGap, 0)];
    [_selector sizeToCells];
    [palettes enumerateObjectsUsingBlock:^(NSString *palette, NSUInteger i, BOOL *stop) {
        NSButtonCell *cell = [self->_selector cellAtRow:0 column:i];
        [cell setImage:[DSPaletteItems iconForPalette:palette]];
        [cell setTag:i];
    }];
    [_selector setTarget:self];
    [_selector setAction:@selector(_selectPalette:)];
    // The selector scrolls sideways when there are more than four palettes.
    NSView *strip = [[NSView alloc] initWithFrame:
        NSMakeRect(0, 0, MAX(width + kSelectorGap, kWindowWidth - 4), kSelectorCell.height + 6)];
    // 6 pixels between the buttons and the scroller, as Interface Builder.
    [_selector setFrameOrigin:NSMakePoint(kSelectorGap / 2 + 1, 6)];
    [strip addSubview:_selector];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:
        NSMakeRect(2, kPaletteSize.height + 15, kWindowWidth - 4, selectorHeight)];
    [scroll setHasHorizontalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setDrawsBackground:NO];
    [scroll setDocumentView:strip];
    // No arrows: the scroller is all knob and track, as Interface Builder.
    [[scroll horizontalScroller] setArrowsPosition:NSScrollerArrowsNone];
    [[_panel contentView] addSubview:scroll];

    NSBox *box = [[NSBox alloc] initWithFrame:NSMakeRect(3, 2, kPaletteSize.width + 4,
                                                         kPaletteSize.height + 11)];
    [box setTitlePosition:NSNoTitle];
    [box setBorderType:NSGrooveBorder];
    [box setContentViewMargins:NSZeroSize];
    [[_panel contentView] addSubview:box];
    _container = [box contentView];

    _views = [NSMutableDictionary dictionary];
    NSUInteger views = [palettes indexOfObject:DSPaletteViews];
    [_selector selectCellAtRow:0 column:views];
    [self _showPalette:palettes[views]];
}

- (void)_selectPalette:(id)sender {
    NSInteger i = [[_selector selectedCell] tag];
    NSArray *palettes = [DSPaletteItems palettes];
    if (i >= 0 && i < (NSInteger)[palettes count]) [self _showPalette:palettes[i]];
}

- (void)_showPalette:(NSString *)palette {
    DSPaletteView *view = _views[palette];
    if (!view) {
        view = [[DSPaletteView alloc] initWithPalette:palette];
        _views[palette] = view;
    }
    for (NSView *subview in [[_container subviews] copy]) [subview removeFromSuperview];
    [view setFrameOrigin:NSMakePoint(0, 2)];   // IB's gap above the items
    [_container addSubview:view];
    [_container setNeedsDisplay:YES];
    [_panel setTitle:[DSPaletteItems titleForPalette:palette]];
}

- (void)reloadPalettes {
    BOOL visible = [_panel isVisible];
    [_panel orderOut:nil];
    _panel = nil;
    [self _buildPanel];
    if (visible) [_panel orderFront:nil];
}

- (void)showPanel:(id)sender {
    if (!_panel) [self _buildPanel];
    [_panel orderFront:nil];
}

@end

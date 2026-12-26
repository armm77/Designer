/*
   Project: Designer
   Module:  DSDocumentWindowController

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSDocumentWindowController.h"
#import <DesktopKit/NXTTabView.h>
#import <DesktopKit/NXTTabViewItem.h>
#import <DesktopKit/Utilities.h>
#import "DSDocument.h"
#import "DSObjectsView.h"
#import "DSClassesView.h"
#import "DSResourcesView.h"
#import "DSConnectionTracker.h"
#import "DSIcons.h"

// The images of Interface Builder's mode buttons: an icon over its name, or
// the lines of a list.
static NSImage *DSModeImage(BOOL list) {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(12, 12)];
    [image lockFocus];
    [[NSColor blackColor] set];
    if (list) {
        for (int y = 2; y < 12; y += 3) {
            NSRectFill(NSMakeRect(1, y, 2, 1));
            NSRectFill(NSMakeRect(4, y, 7, 1));
        }
    } else {
        NSRectFill(NSMakeRect(3, 5, 6, 5));
        NSRectFill(NSMakeRect(1, 2, 10, 1));
    }
    [image unlockFocus];
    return image;
}

/// The Instances scroll view of Interface Builder: the two mode buttons sit
/// at the top of the scroller, which takes the rest of the side.
@interface DSModeScrollView : NSScrollView
@property (nonatomic, copy) NSArray<NSButton *> *modeButtons;
@end

@implementation DSModeScrollView
- (void)tile {
    [super tile];
    NSScroller *scroller = [self verticalScroller];
    if (!scroller || [_modeButtons count] == 0) return;
    NSRect f = [scroller frame];
    CGFloat side = f.size.width;
    CGFloat reserved = side * [_modeButtons count];
    NSUInteger i = 0;
    for (NSButton *button in _modeButtons) {
        CGFloat y = [self isFlipped] ? NSMinY(f) + i * side : NSMaxY(f) - (i + 1) * side;
        [button setFrame:NSMakeRect(NSMinX(f), y, side, side)];
        i++;
    }
    f.size.height -= reserved;
    if ([self isFlipped]) f.origin.y += reserved;
    [scroller setFrame:f];
}
@end

// The tabs of DesktopKit. Until its version 0.6 the views of the tabs cover the
// tabs themselves, and its images are looked for in the application (that is why
// they are in Resources): this one gives the views the room under the tabs.
@interface DSTabView : NXTTabView
@end

@implementation DSTabView

- (NSRect)contentRect {
    CGFloat height = NSHeight([self frame]) - [self topTabOffset] - _tabHeight;
    return NSMakeRect(1, 2, MAX(NSWidth([self frame]) - 3, 0), MAX(height - 3, 0));
}

- (void)_placeView {
    NSView *view = [[self selectedTabViewItem] view];
    if ([view superview] == self) [view setFrame:[self contentRect]];
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize { [self _placeView]; }

- (void)selectTabViewItem:(NSTabViewItem *)item {
    [super selectTabViewItem:item];
    [self _placeView];
}

@end

@implementation DSDocumentWindowController {
    NXTTabView *_tabs;
    DSResourcesView *_imagesView, *_soundsView;
    NSArray<NSButton *> *_modeButtons;
}

- (instancetype)init {
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    NSRect frame = NSMakeRect(screen.origin.x + 20, screen.origin.y + 40, 376, 214);   // IB 4.2: 380 wide
    NSWindow *window = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSTitledWindowMask | NSClosableWindowMask |
                            NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing:NSBackingStoreBuffered
                      defer:NO];
    [window setMinSize:NSMakeSize(200, 120)];
    if ((self = [super initWithWindow:window])) {
        [window setDelegate:self];
        [self setShouldCascadeWindows:YES];
    }
    return self;
}

- (void)setDocument:(NSDocument *)document {
    [super setDocument:document];
    if (!document || _objectsView) return;

    NSWindow *window = [self window];
    NSView *content = [window contentView];
    NSRect bounds = [content bounds];

    // DesktopKit's NeXT tabs: equal widths, overlapping, dark when not selected.
    // The tabs start just below the title bar, as Interface Builder.
    NXTTabView *tabs = [[DSTabView alloc] initWithFrame:
        NSMakeRect(4, 4, bounds.size.width - 8, bounds.size.height - 6)];
    tabs.unselectedBackgroundColor = [NSColor darkGrayColor];
    tabs.selectedBackgroundColor = [NSColor lightGrayColor];
    [tabs setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

    NXTTabViewItem *instances = [[NXTTabViewItem alloc] initWithIdentifier:@"Instances"];
    [instances setLabel:@"Instances"];

    NSRect inner = [tabs contentRect];
    DSModeScrollView *scroll = [[DSModeScrollView alloc] initWithFrame:inner];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    _objectsView = [[DSObjectsView alloc] initWithFrame:NSMakeRect(0, 0, [scroll contentSize].width,
                                                                   [scroll contentSize].height)
                                               document:(DSDocument *)document];
    [_objectsView setAutoresizingMask:NSViewWidthSizable];
    [scroll setDocumentView:_objectsView];
    // Two small buttons at the top of the scroller choose icons or the list.
    NSView *instancesView = [[NSView alloc] initWithFrame:inner];
    [instancesView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [scroll setFrame:NSMakeRect(0, 0, inner.size.width, inner.size.height)];
    [instancesView addSubview:scroll];
    NSMutableArray *modeButtons = [NSMutableArray array];
    for (int i = 0; i < 2; i++) {
        NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        [button setButtonType:NSPushOnPushOffButton];
        [button setRefusesFirstResponder:YES];
        [button setImagePosition:NSImageOnly];
        // Interface Builder's own images; drawn ones when the artwork is missing.
        NSImage *art = [DSIcons artworkNamed:i == 1 ? @"OutlineView_nib" : @"IconView_nib"];
        [button setImage:art ?: DSModeImage(i == 1)];
        [button setState:i == 0 ? NSOnState : NSOffState];
        [button setTag:i];
        [button setTarget:self];
        [button setAction:@selector(_setInstancesMode:)];
        [scroll addSubview:button];
        [modeButtons addObject:button];
    }
    scroll.modeButtons = modeButtons;
    _modeButtons = modeButtons;
    [scroll tile];
    [instances setView:instancesView];
    [tabs addTabViewItem:instances];
    NSRect tabRect = inner;
    _classesView = [[DSClassesView alloc] initWithFrame:tabRect document:(DSDocument *)document];
    [_classesView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    NXTTabViewItem *classes = [[NXTTabViewItem alloc] initWithIdentifier:@"Classes"];
    [classes setLabel:@"Classes"];
    [classes setView:_classesView];
    [tabs addTabViewItem:classes];
    NXTTabViewItem *sounds = [[NXTTabViewItem alloc] initWithIdentifier:@"Sounds"];
    [sounds setLabel:@"Sounds"];
    [sounds setView:[self _resourceScrollWithFrame:tabRect sounds:YES]];
    [tabs addTabViewItem:sounds];
    NXTTabViewItem *images = [[NXTTabViewItem alloc] initWithIdentifier:@"Images"];
    [images setLabel:@"Images"];
    [images setView:[self _resourceScrollWithFrame:tabRect sounds:NO]];
    [tabs addTabViewItem:images];
    [tabs setDelegate:(id)self];
    _tabs = tabs;
    [content addSubview:tabs];
    [_classesView reload];
    [_imagesView reload];
    [_soundsView reload];
    [_objectsView reloadObjects];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(_contentsChanged:)
               name:DSDocumentContentsDidChangeNotification object:document];
    [nc addObserver:self selector:@selector(_redisplay:)
               name:DSSelectionDidChangeNotification object:document];
    [nc addObserver:self selector:@selector(_redisplay:)
               name:DSObjectDidChangeNotification object:document];
}

- (NSScrollView *)_resourceScrollWithFrame:(NSRect)frame sounds:(BOOL)sounds {
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    DSResourcesView *view = [[DSResourcesView alloc] initWithFrame:
        NSMakeRect(0, 0, [scroll contentSize].width, [scroll contentSize].height)
                                                   document:(DSDocument *)[self document]
                                                     sounds:sounds];
    [view setAutoresizingMask:NSViewWidthSizable];
    [scroll setDocumentView:view];
    if (sounds) _soundsView = view; else _imagesView = view;
    return scroll;
}

- (void)_setInstancesMode:(id)sender {
    for (NSButton *button in _modeButtons) {
        [button setState:button == sender ? NSOnState : NSOffState];
    }
    [_objectsView setListMode:[sender tag] == 1];
}

// Interface Builder's title: "User.nib — ...Admin/UserManager.app/English.lproj",
// the folder shortened at the left to fit the title bar.
- (NSString *)windowTitleForDocumentDisplayName:(NSString *)displayName {
    NSString *path = [[[self document] fileURL] path] ?: [(DSDocument *)[self document] importedPath];
    if (!path) return displayName;
    NSString *file = [path lastPathComponent];
    NSString *folder = [[path stringByDeletingLastPathComponent] stringByAbbreviatingWithTildeInPath];
    NSFont *font = [NSFont titleBarFontOfSize:0] ?: [NSFont boldSystemFontOfSize:0];
    NSString *head = [file stringByAppendingString:@" \u2014 "];
    CGFloat room = [[self window] frame].size.width - 60 - [font widthOfString:head];
    if ([font widthOfString:folder] > room) {
        folder = NXTShortenString(folder, MAX(room, 40), font, NXPathElement, NXTDotsAtLeft);
    }
    return [head stringByAppendingString:folder];
}

- (void)windowDidResize:(NSNotification *)note {
    [self synchronizeWindowTitleWithDocumentName];
}

- (void)showInstances {
    [_tabs selectTabViewItemWithIdentifier:@"Instances"];
}

- (void)showClasses {
    [_tabs selectTabViewItemWithIdentifier:@"Classes"];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)_contentsChanged:(NSNotification *)note {
    [_classesView reload];
    [_imagesView reload];
    [_soundsView reload];
    [_objectsView reloadObjects];
}

- (void)_redisplay:(NSNotification *)note {
    [_objectsView setNeedsDisplay:YES];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [(DSDocument *)[self document] makeActive];
}


// The File's Owner and the other icons come and go with the Instances tab,
// and so does the line of a connection that starts or ends at one of them.
- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item {
    [DSConnectionTracker updateMarks];
}

@end

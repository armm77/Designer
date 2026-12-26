/*
   Project: Designer
   Module:  DSMenuEditor

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSMenuEditor.h"
#import "DSDocument.h"
#import "DSPaletteItems.h"
#import "DSConnectionTracker.h"

static const CGFloat kItemHeight = 20.0;
static const CGFloat kPopUpItemHeight = 21.0;
static const CGFloat kTitleHeight = 23.0;
static const CGFloat kCloseSide = 15.0;
static const CGFloat kMinColumnWidth = 80.0;

@class DSMenuEditorView;

@interface DSMenuEditor ()
@property (nonatomic, readonly) DSDocument *document;
/// Closes the submenus to the right of a view and opens that of the item.
- (void)openSubmenuOf:(NSMenuItem *)item fromView:(DSMenuEditorView *)view;
/// Closes a submenu, or the editor.
- (void)closeView:(DSMenuEditorView *)view;
@end

// ── The view ──────────────────────────────────────────────────────────────────

@interface DSMenuEditorView : NSView <NSTextFieldDelegate>
/// The menu has a title with a close button, but not the items of a pop-up
/// button.
- (instancetype)initWithEditor:(DSMenuEditor *)editor menu:(NSMenu *)menu;
@property (nonatomic, readonly) NSMenu *shownMenu;
/// The submenu open to the right of this one.
@property (nonatomic, weak) NSMenu *openSubmenu;
- (NSSize)preferredSize;
- (nullable id)objectAtPoint:(NSPoint)point;
- (NSRect)rectForItem:(NSMenuItem *)item;
- (void)endTitleEditing;
@end

@implementation DSMenuEditorView {
    __weak DSMenuEditor *_editor;
    NSTextField *_titleEditor;
    NSMenuItem *_editedItem;
    CGFloat _titleHeight, _itemHeight, _border;
    BOOL _closePressed;
    NSInteger _dropIndex;    // drop indicator, or -1
}

- (instancetype)initWithEditor:(DSMenuEditor *)editor menu:(NSMenu *)menu {
    if ((self = [super initWithFrame:NSMakeRect(0, 0, kMinColumnWidth, kItemHeight)])) {
        _editor = editor;
        _shownMenu = menu;
        _titleHeight = editor.popUpButton ? 0 : kTitleHeight;
        _itemHeight = editor.popUpButton ? kPopUpItemHeight : kItemHeight;
        _border = editor.popUpButton ? 0 : 1;
        _dropIndex = -1;
        [self registerForDraggedTypes:@[ DSPaletteItemPboardType ]];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

static NSDictionary *DSItemAttributes(void) {
    return @{ NSFontAttributeName : [NSFont menuFontOfSize:0] ?: [NSFont systemFontOfSize:12] };
}

static NSString *DSKeyLabel(NSMenuItem *item) {
    NSString *key = [item keyEquivalent];
    if (![key length]) return @"";
    return key;
}

static NSDictionary *DSTitleAttributes(void) {
    return @{ NSFontAttributeName : [NSFont boldSystemFontOfSize:0],
              NSForegroundColorAttributeName : [NSColor whiteColor] };
}

- (CGFloat)_itemWidth {
    NSPopUpButton *popUp = _editor.popUpButton;
    CGFloat width = popUp ? ceil(NSWidth([popUp frame])) : kMinColumnWidth;
    NSDictionary *attrs = DSItemAttributes();
    for (NSMenuItem *item in [_shownMenu itemArray]) {
        CGFloat w = [[item title] sizeWithAttributes:attrs].width + 23 +
                    MAX([DSKeyLabel(item) sizeWithAttributes:attrs].width, 9);
        width = MAX(width, ceil(w));
    }
    if (_titleHeight > 0) {
        width = MAX(width, ceil([[_shownMenu title] sizeWithAttributes:DSTitleAttributes()].width) + 10 +
                           NSWidth([self _closeRect]) + 6);
    }
    return width;
}

// The close button, at the right of the title.
- (NSRect)_closeRect {
    return NSMakeRect(NSWidth([self bounds]) - _border - kCloseSide - 3,
                      floor((_titleHeight - kCloseSide) / 2), kCloseSide, kCloseSide);
}

- (NSSize)preferredSize {
    return NSMakeSize([self _itemWidth] + 2 * _border,
                      _titleHeight + MAX(1, [_shownMenu numberOfItems]) * _itemHeight + _border);
}

- (NSRect)_rectOfIndex:(NSInteger)index {
    return NSMakeRect(_border, _titleHeight + index * _itemHeight, [self _itemWidth], _itemHeight);
}

- (NSRect)rectForItem:(NSMenuItem *)item {
    NSInteger index = [_shownMenu indexOfItem:item];
    return index >= 0 ? [self _rectOfIndex:index] : NSZeroRect;
}

// Negative in the title.
- (NSInteger)_indexAtPoint:(NSPoint)point {
    return (NSInteger)floor((point.y - _titleHeight) / _itemHeight);
}

- (id)objectAtPoint:(NSPoint)point {
    if (!NSPointInRect(point, [self bounds])) return nil;
    NSInteger index = [self _indexAtPoint:point];
    if (index >= 0 && index < [_shownMenu numberOfItems]) return [_shownMenu itemAtIndex:index];
    return nil;
}

#pragma mark Drawing

- (void)drawRect:(NSRect)dirty {
    // The title and the border.
    [[NSColor blackColor] set];
    NSRectFill([self bounds]);
    if (_titleHeight > 0) {
        NSRect t = NSMakeRect(_border, _border, NSWidth([self bounds]) - 2 * _border,
                              _titleHeight - 2 * _border);
        [[NSColor lightGrayColor] set];
        NSRectFill(NSMakeRect(NSMinX(t), NSMinY(t), NSWidth(t), 1));
        NSRectFill(NSMakeRect(NSMinX(t), NSMinY(t), 1, NSHeight(t)));
        [[NSColor darkGrayColor] set];
        NSRectFill(NSMakeRect(NSMinX(t), NSMaxY(t) - 1, NSWidth(t), 1));
        NSRectFill(NSMakeRect(NSMaxX(t) - 1, NSMinY(t), 1, NSHeight(t)));
        NSDictionary *ta = DSTitleAttributes();
        NSSize size = [[_shownMenu title] sizeWithAttributes:ta];
        [[_shownMenu title] drawAtPoint:NSMakePoint(NSMinX(t) + 5, floor(NSMidY(t) - size.height / 2))
                    withAttributes:ta];
        NSImage *close = [NSImage imageNamed:_closePressed ? @"common_CloseH" : @"common_Close"];
        NSRect b = [self _closeRect];
        [[NSColor lightGrayColor] set];
        NSRectFill(b);
        [(_closePressed ? [NSColor darkGrayColor] : [NSColor whiteColor]) set];
        NSRectFill(NSMakeRect(NSMinX(b), NSMinY(b), NSWidth(b), 1));
        NSRectFill(NSMakeRect(NSMinX(b), NSMinY(b), 1, NSHeight(b)));
        [(_closePressed ? [NSColor whiteColor] : [NSColor darkGrayColor]) set];
        NSRectFill(NSMakeRect(NSMinX(b), NSMaxY(b) - 1, NSWidth(b), 1));
        NSRectFill(NSMakeRect(NSMaxX(b) - 1, NSMinY(b), 1, NSHeight(b)));
        NSSize cs = [close size];
        NSRect cr = NSMakeRect(NSMinX(b) + floor((NSWidth(b) - cs.width) / 2),
                               NSMinY(b) + floor((NSHeight(b) - cs.height) / 2), cs.width, cs.height);
        [close drawInRect:cr fromRect:NSZeroRect operation:NSCompositeSourceOver
                 fraction:1.0 respectFlipped:YES hints:nil];
    }
    DSDocument *document = _editor.document;
    NSArray *selection = [document selection];
    NSDictionary *attrs = DSItemAttributes();
    NSImage *arrow = [NSImage imageNamed:@"NSMenuArrow"];

    for (NSInteger i = 0; i < [_shownMenu numberOfItems]; i++) {
        NSMenuItem *item = [_shownMenu itemAtIndex:i];
        NSRect r = [self _rectOfIndex:i];
        BOOL selected = [selection indexOfObjectIdenticalTo:item] != NSNotFound;
        BOOL opened = _openSubmenu && [item submenu] == _openSubmenu;
        [(selected || opened ? [NSColor whiteColor] : [NSColor lightGrayColor]) set];
        NSRectFill(r);
        // NeXT bezel: light top-left, dark bottom-right
        [[NSColor whiteColor] set];
        NSRectFill(NSMakeRect(NSMinX(r), NSMinY(r), NSWidth(r), 1));
        NSRectFill(NSMakeRect(NSMinX(r), NSMinY(r), 1, NSHeight(r)));
        [[NSColor darkGrayColor] set];
        NSRectFill(NSMakeRect(NSMinX(r), NSMaxY(r) - 1, NSWidth(r), 1));
        NSRectFill(NSMakeRect(NSMaxX(r) - 1, NSMinY(r), 1, NSHeight(r)));

        NSDictionary *a = attrs;
        // In a menu that enables its items itself, their state now is that in
        // Designer: it says nothing about the application.
        if (![item isEnabled] && ![_shownMenu autoenablesItems]) {
            NSMutableDictionary *d = [attrs mutableCopy];
            d[NSForegroundColorAttributeName] = [NSColor darkGrayColor];
            a = d;
        }
        NSSize ts = [[item title] sizeWithAttributes:a];
        [[item title] drawAtPoint:NSMakePoint(NSMinX(r) + 5, NSMidY(r) - ts.height / 2) withAttributes:a];
        if ([item submenu]) {
            NSSize as = arrow ? [arrow size] : NSMakeSize(8, 8);
            NSRect ar = NSMakeRect(NSMaxX(r) - as.width - 5, NSMidY(r) - as.height / 2,
                                   as.width, as.height);
            if (arrow) {
                [arrow drawInRect:ar fromRect:NSZeroRect operation:NSCompositeSourceOver
                         fraction:1.0 respectFlipped:YES hints:nil];
            } else {
                [[NSColor blackColor] set];
                NSRectFill(NSInsetRect(ar, 2, 2));
            }
        } else {
            NSString *key = DSKeyLabel(item);
            NSSize ks = [key sizeWithAttributes:a];
            [key drawAtPoint:NSMakePoint(NSMaxX(r) - ks.width - 6, NSMidY(r) - ks.height / 2)
              withAttributes:a];
        }
    }
    if ([_shownMenu numberOfItems] == 0) {
        NSRect r = [self _rectOfIndex:0];
        [[NSColor lightGrayColor] set];
        NSRectFill(r);
        [@"(empty)" drawAtPoint:NSMakePoint(NSMinX(r) + 5, NSMinY(r) + 3) withAttributes:attrs];
    }

    if (_dropIndex >= 0) {
        NSRect r = [self _rectOfIndex:_dropIndex];
        [[NSColor blackColor] set];
        NSRectFill(NSMakeRect(NSMinX(r), NSMinY(r) - 1, NSWidth(r), 2));
    }
}

#pragma mark Events

- (void)mouseDown:(NSEvent *)event {
    [self endTitleEditing];
    [[self window] makeFirstResponder:self];
    DSDocument *document = _editor.document;
    [document makeActive];
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    if (_titleHeight > 0 && NSPointInRect(p, [self _closeRect])) {
        [self _trackClose];
        return;
    }
    NSMenuItem *item = [self objectAtPoint:p];
    if (!item) {
        id owner = [_editor objectAtWindowPoint:[event locationInWindow] inWindow:[self window]];
        if (!_editor.popUpButton) [document setSelection:@[ owner ]];
        if (p.y < _titleHeight) [self _dragWindow:event];
        return;
    }
    if ([event modifierFlags] & NSControlKeyMask) {
        [DSConnectionTracker trackConnectionFrom:item document:document event:event];
        return;
    }
    [document setSelection:@[ item ]];
    [_editor openSubmenuOf:item fromView:self];
    if ([event clickCount] == 2) {
        [self _beginTitleEditing:item];
        return;
    }
    [self _dragItem:item from:p];
}

- (void)_trackClose {
    NSEvent *e = nil;
    BOOL inside = YES;
    do {
        inside = !e || NSPointInRect([self convertPoint:[e locationInWindow] fromView:nil],
                                     [self _closeRect]);
        if (inside != _closePressed) {
            _closePressed = inside;
            [self display];
            [[self window] flushWindow];
        }
        e = [NSApp nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask
                               untilDate:[NSDate distantFuture]
                                  inMode:NSEventTrackingRunLoopMode dequeue:YES];
    } while ([e type] != NSLeftMouseUp);
    _closePressed = NO;
    [self setNeedsDisplay:YES];
    if (inside) [_editor closeView:self];
}

// The title moves the menu, with its submenus.
- (void)_dragWindow:(NSEvent *)event {
    NSWindow *window = _editor.window;
    NSPoint start = [NSEvent mouseLocation];
    NSPoint origin = [window frame].origin;
    NSEvent *e;
    do {
        e = [NSApp nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask
                               untilDate:[NSDate distantFuture]
                                  inMode:NSEventTrackingRunLoopMode dequeue:YES];
        NSPoint now = [NSEvent mouseLocation];
        NSPoint to = NSMakePoint(origin.x + now.x - start.x, origin.y + now.y - start.y);
        if (!NSEqualPoints(to, [window frame].origin)) [window setFrameOrigin:to];
    } while ([e type] != NSLeftMouseUp);
}

// Dragging an item up or down moves it in its menu.
- (void)_dragItem:(NSMenuItem *)item from:(NSPoint)start {
    BOOL moved = NO;
    while (YES) {
        NSEvent *e = [NSApp nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask
                                        untilDate:[NSDate distantFuture]
                                           inMode:NSEventTrackingRunLoopMode dequeue:YES];
        NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
        if (fabs(p.y - start.y) > 3) moved = YES;
        if (moved) {
            NSInteger target = [self _indexAtPoint:p];
            target = MAX(0, MIN(target, [_shownMenu numberOfItems] - 1));
            if (target != [_shownMenu indexOfItem:item]) {
                [_editor.document moveItem:item toIndex:target];
            }
        }
        if ([e type] == NSLeftMouseUp) break;
    }
}

- (void)keyDown:(NSEvent *)event {
    NSString *chars = [event charactersIgnoringModifiers];
    unichar c = [chars length] ? [chars characterAtIndex:0] : 0;
    if (c == NSDeleteCharacter || c == NSBackspaceCharacter || c == NSDeleteFunctionKey) {
        [self delete:nil];
    } else if (c == NSCarriageReturnCharacter || c == NSEnterCharacter) {
        NSArray *selection = [_editor.document selection];
        if ([selection count] == 1 && [selection[0] isKindOfClass:[NSMenuItem class]]) {
            [self _beginTitleEditing:selection[0]];
        }
    } else {
        [super keyDown:event];
    }
}

- (void)delete:(id)sender {
    DSDocument *document = _editor.document;
    NSMutableArray *items = [NSMutableArray array];
    for (id object in [document selection]) {
        if ([object isKindOfClass:[NSMenuItem class]]) [items addObject:object];
    }
    if (![items count]) {
        NSBeep();
        return;
    }
    [document removeObjects:items];
}

#pragma mark Title editing

- (void)_beginTitleEditing:(NSMenuItem *)item {
    [self endTitleEditing];
    NSRect r = NSInsetRect([self rectForItem:item], 1, 1);
    if (NSIsEmptyRect(r)) return;
    _editedItem = item;
    _titleEditor = [[NSTextField alloc] initWithFrame:r];
    [_titleEditor setStringValue:[item title]];
    [_titleEditor setFont:[NSFont menuFontOfSize:0]];
    [_titleEditor setDelegate:self];
    [_titleEditor setTarget:self];
    [_titleEditor setAction:@selector(_titleEdited:)];
    [self addSubview:_titleEditor];
    [[self window] makeFirstResponder:_titleEditor];
    [_titleEditor selectText:nil];
}

- (void)_titleEdited:(id)sender {
    [self endTitleEditing];
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
    [self endTitleEditing];
}

- (void)endTitleEditing {
    if (!_titleEditor) return;
    NSTextField *field = _titleEditor;
    NSMenuItem *item = _editedItem;
    _titleEditor = nil;
    _editedItem = nil;
    NSString *title = [field stringValue];
    [field removeFromSuperview];
    [[self window] makeFirstResponder:self];
    if (item && [title length] && ![title isEqualToString:[item title]]) {
        [item setTitle:title];
        if ([item submenu]) [[item submenu] setTitle:title];
        [_editor.document objectDidChange:item];
    }
    [_editor reload];
}

#pragma mark Palette drops

- (BOOL)_dropTargetForDrag:(id<NSDraggingInfo>)sender index:(NSInteger *)index {
    NSString *item = [[sender draggingPasteboard] stringForType:DSPaletteItemPboardType];
    if (![DSPaletteItems isMenuItem:item]) return NO;
    // A pop-up button has no submenus.
    if (_editor.popUpButton && [[DSPaletteItems createMenuItemForItem:item actions:[NSMutableArray array]] submenu]) return NO;
    NSPoint p = [self convertPoint:[sender draggingLocation] fromView:nil];
    if (!NSPointInRect(p, [self bounds])) return NO;
    NSInteger i = (NSInteger)floor((p.y - _titleHeight) / _itemHeight + 0.5);
    *index = MAX(0, MIN(i, [_shownMenu numberOfItems]));
    return YES;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return [self draggingUpdated:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    NSInteger index;
    if (![self _dropTargetForDrag:sender index:&index]) {
        _dropIndex = -1;
        [self setNeedsDisplay:YES];
        return NSDragOperationNone;
    }
    if (index != _dropIndex) {
        _dropIndex = index;
        [self setNeedsDisplay:YES];
    }
    return NSDragOperationCopy;
}

- (void)draggingExited:(id<NSDraggingInfo>)sender {
    _dropIndex = -1;
    [self setNeedsDisplay:YES];
}

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
    return YES;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSInteger index;
    BOOL ok = [self _dropTargetForDrag:sender index:&index];
    _dropIndex = -1;
    if (!ok) return NO;
    NSString *paletteItem = [[sender draggingPasteboard] stringForType:DSPaletteItemPboardType];
    NSMutableArray *actions = [NSMutableArray array];
    NSMenuItem *item = [DSPaletteItems createMenuItemForItem:paletteItem actions:actions];
    if (!item) return NO;
    DSDocument *document = _editor.document;
    [document insertItem:item inMenu:_shownMenu atIndex:index];
    for (NSArray *pair in actions) {
        [document connectAction:pair[1] from:pair[0] to:document.firstResponder];
    }
    [document setSelection:@[ item ]];
    [_editor openSubmenuOf:item fromView:self];
    return YES;
}

@end

// ── The editor ────────────────────────────────────────────────────────────────

// The menus are in windows without a title bar, which must become key to type a
// title: they draw a title as that of a menu.
@interface DSMenuItemsPanel : NSPanel
@end
@implementation DSMenuItemsPanel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

@implementation DSMenuEditor {
    __weak DSDocument *_document;
    NSPanel *_panel;
    // The menus shown, left to right: the edited menu and its open submenus,
    // each in a panel of its own.
    NSMutableArray<DSMenuEditorView *> *_views;
    NSMutableArray<NSPanel *> *_panels;
}

- (instancetype)initWithMenu:(NSMenu *)menu popUpButton:(NSPopUpButton *)popUp
                    document:(DSDocument *)document {
    if ((self = [super init])) {
        _menu = menu;
        _document = document;
        _popUpButton = popUp;
        DSMenuEditorView *view = [[DSMenuEditorView alloc] initWithEditor:self menu:menu];
        NSRect screen = [[NSScreen mainScreen] visibleFrame];
        NSSize size = [view preferredSize];
        _panel = [[DSMenuItemsPanel alloc] initWithContentRect:
                      NSMakeRect(NSMinX(screen) + 8, NSMaxY(screen) - size.height - 260,
                                 size.width, size.height)
                                            styleMask:NSBorderlessWindowMask
                                              backing:NSBackingStoreBuffered
                                                defer:NO];
        [_panel setReleasedWhenClosed:NO];
        [_panel setHidesOnDeactivate:YES];
        [_panel setBecomesKeyOnlyIfNeeded:NO];
        [_panel setContentView:view];
        _views = [NSMutableArray arrayWithObject:view];
        _panels = [NSMutableArray arrayWithObject:_panel];
        [_panel setDelegate:self];
        if (popUp) {
            [_panel setLevel:NSFloatingWindowLevel];
            [_panel setExcludedFromWindowsMenu:YES];
            for (NSString *name in @[ NSWindowDidMoveNotification, NSWindowDidResizeNotification,
                                      NSWindowDidMiniaturizeNotification ]) {
                [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_popUpMoved:)
                                                             name:name object:nil];
            }
        }
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        for (NSString *name in @[ DSSelectionDidChangeNotification, DSObjectDidChangeNotification,
                                  DSDocumentContentsDidChangeNotification ]) {
            [nc addObserver:self selector:@selector(_documentChanged:) name:name object:document];
        }
        [self reload];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (DSDocument *)document { return _document; }
- (NSWindow *)window { return _panel; }

// Undo in the menu's window is the document's.
- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window {
    return [_document undoManager];
}

- (void)_popUpMoved:(NSNotification *)note {
    if ([_panel isVisible] && [note object] == [_popUpButton window]) [self close];
}

- (void)_documentChanged:(NSNotification *)note {
    if (_popUpButton) {
        if (![_panel isVisible]) return;
        BOOL inside = NO;
        for (id object in [_document selection]) {
            if ([object isKindOfClass:[NSMenuItem class]] && [object menu] == _menu) inside = YES;
        }
        // Deleting the item selected keeps it open.
        if (!inside && ![[note name] isEqualToString:DSDocumentContentsDidChangeNotification] &&
            [[_document selection] count]) {
            [self close];
            return;
        }
    }
    [self reload];
}

#pragma mark Submenus

- (void)_closeSubmenusFrom:(NSUInteger)first {
    while ([_panels count] > first) {
        [[_views lastObject] endTitleEditing];
        [[_panels lastObject] setDelegate:nil];
        [[_panels lastObject] orderOut:nil];
        [_panels removeLastObject];
        [_views removeLastObject];
    }
    [_views lastObject].openSubmenu = nil;
}

- (void)_openSubmenu:(NSMenu *)menu {
    DSMenuEditorView *view = [[DSMenuEditorView alloc] initWithEditor:self menu:menu];
    NSSize size = [view preferredSize];
    NSPanel *panel = [[DSMenuItemsPanel alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
                                                         styleMask:NSBorderlessWindowMask
                                                           backing:NSBackingStoreBuffered
                                                             defer:NO];
    [panel setReleasedWhenClosed:NO];
    [panel setHidesOnDeactivate:YES];
    [panel setBecomesKeyOnlyIfNeeded:NO];
    [panel setExcludedFromWindowsMenu:YES];
    [panel setLevel:[_panel level]];
    [panel setContentView:view];
    [panel setDelegate:self];
    [_views lastObject].openSubmenu = menu;
    [_views addObject:view];
    [_panels addObject:panel];
}

- (void)openSubmenuOf:(NSMenuItem *)item fromView:(DSMenuEditorView *)view {
    NSUInteger index = [_views indexOfObjectIdenticalTo:view];
    if (index == NSNotFound) return;
    NSMenu *submenu = _popUpButton ? nil : [item submenu];
    if (!submenu || view.openSubmenu != submenu) {
        [self _closeSubmenusFrom:index + 1];
        if (submenu) [self _openSubmenu:submenu];
    } else {
        [self _closeSubmenusFrom:index + 2];
    }
    [self reload];
}

// Each submenu is to the right of its menu, with the tops aligned.
- (void)_placeSubmenus {
    for (NSUInteger i = 1; i < [_panels count]; i++) {
        NSRect parent = [_panels[i - 1] frame];
        NSSize size = [_views[i] preferredSize];
        NSRect frame = NSMakeRect(NSMaxX(parent) - 1, NSMaxY(parent) - size.height,
                                  size.width, size.height);
        if (!NSEqualRects(frame, [_panels[i] frame])) [_panels[i] setFrame:frame display:YES];
    }
}

- (void)_showSubmenus {
    if (![_panel isVisible]) return;
    for (NSUInteger i = 1; i < [_panels count]; i++) {
        if (![_panels[i] isVisible]) [_panels[i] orderFront:nil];
    }
}

- (void)windowDidMove:(NSNotification *)note {
    if ([note object] == _panel) [self _placeSubmenus];
}

// The menu and its submenus come to the front together.
- (void)windowDidBecomeKey:(NSNotification *)note {
    if (![_panel isVisible]) return;
    for (NSPanel *panel in [_panels copy]) [panel orderFront:nil];
}

- (void)closeView:(DSMenuEditorView *)view {
    NSUInteger index = [_views indexOfObjectIdenticalTo:view];
    if (index == NSNotFound) return;
    if (index == 0) {
        [self close];
    } else {
        [self _closeSubmenusFrom:index];
        [self reload];
    }
}

- (void)reload {
    // Forget submenus that were removed.
    for (NSUInteger i = 1; i < [_views count]; i++) {
        if ([_views[i - 1].shownMenu indexOfItemWithSubmenu:_views[i].shownMenu] < 0) {
            [self _closeSubmenusFrom:i];
            break;
        }
    }
    NSString *name = [_document displayNameForObject:_menu];
    [_panel setTitle:[name length] ? name : [_menu title]];
    NSSize size = [_views[0] preferredSize];
    NSRect frame = [_panel frame];
    NSRect content = [NSWindow contentRectForFrameRect:frame styleMask:[_panel styleMask]];
    if (!NSEqualSizes(content.size, size)) {
        content.origin.y = NSMaxY(content) - size.height;   // keep the top edge
        content.size = size;
        [_panel setFrame:[NSWindow frameRectForContentRect:content styleMask:[_panel styleMask]]
                 display:YES];
    }
    [self _placeSubmenus];
    for (DSMenuEditorView *view in _views) {
        NSSize s = [view preferredSize];
        [view setFrame:NSMakeRect(0, 0, s.width, s.height)];
        [view setNeedsDisplay:YES];
    }
    [self _showSubmenus];
}

- (void)show {
    NSPopUpButton *popUp = _popUpButton;
    if (popUp) {
        // The item it shows goes over the button.
        [self reload];
        NSRect button = [popUp convertRect:[popUp bounds] toView:nil];
        button.origin = [[popUp window] convertBaseToScreen:button.origin];
        NSInteger index = [popUp pullsDown] ? 0 : MAX(0, [popUp indexOfSelectedItem]);
        CGFloat top = NSMidY(button) + kPopUpItemHeight / 2.0 + index * kPopUpItemHeight;
        NSSize size = [_panel frame].size;
        NSRect screen = [([[popUp window] screen] ?: [NSScreen mainScreen]) frame];
        top = MAX(MIN(top, NSMaxY(screen)), NSMinY(screen) + size.height);
        [_panel setFrameTopLeftPoint:NSMakePoint(floor(NSMinX(button)), floor(top))];
        [_panel makeKeyAndOrderFront:nil];
        [_panel makeFirstResponder:_views[0]];
        return;
    }
    [_panel orderFront:nil];
    [self _showSubmenus];
}

- (void)close {
    [_views[0] endTitleEditing];
    [self _closeSubmenusFrom:1];
    [_panel orderOut:nil];
}

- (NSArray<NSWindow *> *)windows { return [_panels copy]; }

- (id)objectAtWindowPoint:(NSPoint)point inWindow:(NSWindow *)window {
    NSUInteger index = [_panels indexOfObjectIdenticalTo:(NSPanel *)window];
    if (index == NSNotFound) return nil;
    DSMenuEditorView *view = _views[index];
    id item = [view objectAtPoint:[view convertPoint:point fromView:nil]];
    if (item) return item;
    if (_popUpButton) return _popUpButton;
    if (index == 0) return _menu;
    // The title of a submenu: the item that opens it.
    NSMenu *parent = _views[index - 1].shownMenu;
    NSInteger owner = [parent indexOfItemWithSubmenu:view.shownMenu];
    return owner >= 0 ? (id)[parent itemAtIndex:owner] : _menu;
}

- (NSRect)screenRectForObject:(id)object {
    for (NSUInteger i = 0; i < [_views count]; i++) {
        if (![_panels[i] isVisible]) continue;
        DSMenuEditorView *view = _views[i];
        NSRect r = NSZeroRect;
        if (object == view.shownMenu) {
            r = [view bounds];
        } else if ([object isKindOfClass:[NSMenuItem class]]) {
            r = [view rectForItem:object];
        }
        if (NSIsEmptyRect(r)) continue;
        r = [view convertRect:r toView:nil];
        r.origin = [_panels[i] convertBaseToScreen:r.origin];
        return r;
    }
    return NSZeroRect;
}

- (void)revealObject:(id)object {
    if (![object isKindOfClass:[NSMenuItem class]]) return;
    NSMutableArray *path = [NSMutableArray array];
    NSMenu *menu = [object menu];
    while (menu && menu != _menu) {
        [path insertObject:menu atIndex:0];
        menu = [menu supermenu];
    }
    if (menu != _menu) return;
    [self _closeSubmenusFrom:1];
    for (NSMenu *submenu in path) [self _openSubmenu:submenu];
    [self reload];
}

@end

/*
   Project: Designer
   Module:  DSEditorOverlay

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSEditorOverlay.h"
#import "DSPlaceholders.h"
#import "DSGrid.h"
#import "DSGuides.h"
#import "DSDocument.h"
#import "DSConnectionTracker.h"
#import "DSPaletteItems.h"
#import "DSFormatters.h"
#import "DSInspectorController.h"
#import <objc/runtime.h>

static const CGFloat kHandleSize = 5.0;
static const CGFloat kMinViewSize = 4.0;

// Handles, counter-clockwise from the bottom-left corner.
typedef NS_ENUM(NSInteger, DSHandle) {
    DSHandleNone = -1,
    DSHandleBottomLeft = 0, DSHandleBottom, DSHandleBottomRight, DSHandleRight,
    DSHandleTopRight, DSHandleTop, DSHandleTopLeft, DSHandleLeft,
};

static NSRect DSHandleRect(NSRect r, DSHandle h) {
    CGFloat x[3] = { NSMinX(r), NSMidX(r), NSMaxX(r) };
    CGFloat y[3] = { NSMinY(r), NSMidY(r), NSMaxY(r) };
    static const int col[8] = { 0, 1, 2, 2, 2, 1, 0, 0 };
    static const int row[8] = { 0, 0, 0, 1, 2, 2, 2, 1 };
    return NSMakeRect(x[col[h]] - kHandleSize / 2.0, y[row[h]] - kHandleSize / 2.0,
                      kHandleSize, kHandleSize);
}

@implementation DSEditorOverlay {
    __weak DSDocument *_document;
    __weak NSWindow *_editedWindow;
    NSRect _rubberBand;
    BOOL _showsRubberBand;
    DSGuides *_guides;       // while views are moved, resized or added
    NSSize _addedSize;       // of the view dragged from the palettes
    // The text edited in place, what it belongs to and how to set it.
    NSTextField *_textEditor;
    id _editedObject;
    void (^_applyText)(NSString *text);
    // The content view while the overlay is on it, whether it resizes its
    // subviews in the application, and its height.
    NSView *_heldView;
    BOOL _heldResizes;
    CGFloat _heldHeight;
}


- (instancetype)initWithDocument:(DSDocument *)document window:(NSWindow *)window {
    if ((self = [super initWithFrame:[[window contentView] bounds]])) {
        _document = document;
        _editedWindow = window;
        [self setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [self registerForDraggedTypes:@[ DSPaletteItemPboardType ]];
        // The inspector shows the text that is here, not the one before.
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_windowResignedKey:)
                                                     name:NSWindowDidResignKeyNotification object:window];
    }
    return self;
}

// As in Interface Builder, the views keep their size and their distance from the
// top left corner of the window while it is resized here: Autosizing is for the
// application, and for Test Interface.
- (void)_holdContentView:(NSView *)contentView {
    if (contentView == _heldView) return;
    [self _releaseContentView];
    _heldView = contentView;
    _heldResizes = [contentView autoresizesSubviews];
    _heldHeight = NSHeight([contentView frame]);
    [contentView setAutoresizesSubviews:NO];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_contentViewResized:)
                                                 name:NSViewFrameDidChangeNotification object:contentView];
}

- (void)_releaseContentView {
    if (!_heldView) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSViewFrameDidChangeNotification object:_heldView];
    [_heldView setAutoresizesSubviews:_heldResizes];
    _heldView = nil;
}

- (void)_contentViewResized:(NSNotification *)note {
    CGFloat change = NSHeight([_heldView frame]) - _heldHeight;
    _heldHeight += change;
    if (change && ![_heldView isFlipped]) {
        [self endTextEditing];
        for (NSView *view in [[_heldView subviews] copy]) {
            if (view == self) continue;
            NSPoint origin = [view frame].origin;
            [view setFrameOrigin:NSMakePoint(origin.x, origin.y + change)];
        }
    }
    [self setFrame:[_heldView bounds]];
    [_heldView setNeedsDisplay:YES];
}

- (void)_windowResignedKey:(NSNotification *)note { [self endTextEditing]; }

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)attach {
    NSView *contentView = [_editedWindow contentView];
    if (!contentView) return;
    [self _holdContentView:contentView];
    [self setFrame:[contentView bounds]];
    if ([self superview] != contentView || [[contentView subviews] lastObject] != self) {
        [self removeFromSuperview];
        [contentView addSubview:self positioned:NSWindowAbove relativeTo:nil];
    }
    // Otherwise a window that becomes key makes one of the edited views its first
    // responder, and deleting that view leaves the menus without a document.
    NSResponder *first = [_editedWindow firstResponder];
    if (![first isKindOfClass:[NSView class]] || ![(NSView *)first isDescendantOf:self]) {
        [_editedWindow makeFirstResponder:self];
    }
}

- (void)detach {
    [self endTextEditing];
    [self removeFromSuperview];
    [self _releaseContentView];
}

- (BOOL)isOpaque { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

// Every click inside the window is for the editor.
- (NSView *)hitTest:(NSPoint)point {
    if (_textEditor) {
        NSView *text = [_textEditor hitTest:[self convertPoint:point fromView:[self superview]]];
        if (text) return text;
    }
    return NSPointInRect([self convertPoint:point fromView:[self superview]], [self bounds])
           ? self : nil;
}

#pragma mark - Geometry

- (NSView *)_contentView {
    return [_editedWindow contentView];
}

- (NSRect)_rectOfView:(NSView *)view {
    return [view convertRect:[view bounds] toView:self];
}

- (NSArray<NSView *> *)_selectedViews {
    NSMutableArray *views = [NSMutableArray array];
    for (id object in [_document selection]) {
        if ([object isKindOfClass:[NSView class]] && [object window] == _editedWindow) {
            [views addObject:object];
        }
    }
    return views;
}

- (NSView *)_designViewIn:(NSView *)container atPoint:(NSPoint)point {
    NSArray *subviews = [_document designSubviewsOfView:container];
    for (NSView *view in [subviews reverseObjectEnumerator]) {
        if ([view isHidden]) continue;
        if (NSPointInRect(point, [self _rectOfView:view])) {
            NSView *inner = [self _designViewIn:view atPoint:point];
            return inner ?: view;
        }
    }
    return nil;
}

- (NSView *)designViewAtPoint:(NSPoint)point {
    return [self _designViewIn:[self _contentView] atPoint:point];
}

- (DSHandle)_handleAtPoint:(NSPoint)point ofView:(NSView *)view {
    NSRect r = [self _rectOfView:view];
    for (DSHandle h = DSHandleBottomLeft; h <= DSHandleLeft; h++) {
        if (NSPointInRect(point, NSInsetRect(DSHandleRect(r, h), -2, -2))) return h;
    }
    return DSHandleNone;
}

#pragma mark - Guides

// For views in `container`; `moving` are not lines for themselves.
- (DSGuides *)_guidesIn:(NSView *)container except:(NSArray<NSView *> *)moving {
    // The panes of a split view fill it: they do not go where they are left.
    if (![DSGuides isOn] || !container || [container isKindOfClass:[NSSplitView class]]) return nil;
    NSMutableArray *rects = [NSMutableArray array];
    for (NSView *view in [container subviews]) {
        if (view == self || [view isHidden]) continue;
        if ([moving indexOfObjectIdenticalTo:view] != NSNotFound) continue;
        [rects addObject:[NSValue valueWithRect:[self _rectOfView:view]]];
    }
    return [[DSGuides alloc] initWithRects:rects container:[self _rectOfView:container]];
}

- (void)_endGuides {
    _guides = nil;
    [self setNeedsDisplay:YES];
}

#pragma mark - Drawing

// The views the grid goes under; the views that hold others show it.
- (void)_addCoveredRectsOf:(NSView *)container to:(NSMutableArray *)rects {
    for (NSView *view in [_document designSubviewsOfView:container]) {
        if ([view isHidden]) continue;
        if ([_document contentContainerOfView:view]) {
            [self _addCoveredRectsOf:view to:rects];
            if ([view isKindOfClass:[NSScrollView class]]) {
                NSScrollView *scroll = (NSScrollView *)view;
                for (NSView *scroller in @[ [scroll verticalScroller] ?: [NSNull null],
                                            [scroll horizontalScroller] ?: [NSNull null] ]) {
                    if (![scroller isKindOfClass:[NSView class]] || [scroller superview] != scroll) continue;
                    [rects addObject:[NSValue valueWithRect:[self _rectOfView:scroller]]];
                }
            }
        }
        else [rects addObject:[NSValue valueWithRect:[self _rectOfView:view]]];
    }
}

- (void)drawRect:(NSRect)dirty {
    if ([DSGrid isVisible]) {
        NSMutableArray *covered = [NSMutableArray array];
        [self _addCoveredRectsOf:[self _contentView] to:covered];
        [DSGrid drawInRect:NSIntersectionRect(dirty, [self bounds]) except:covered];
    }
    NSMutableArray *views = [[self _selectedViews] mutableCopy];
    NSView *entered = [self _enteredView];
    if (entered) {
        // As Interface Builder: the parts selected are dark, and the view
        // they are in keeps its handles.
        [views addObject:entered];
        for (id part in [_document selection]) {
            if ([DSDocument isPart:part]) {
                // A column title is dark already: that one lighter.
                BOOL column = [part isKindOfClass:[NSTableColumn class]];
                [[NSColor colorWithCalibratedWhite:column ? 1 : 0 alpha:column ? 0.35 : 0.5] set];
                NSRectFillUsingOperation([self rectOfPart:part], NSCompositeSourceOver);
            }
        }
    }
    for (NSView *view in views) {
        NSRect r = [self _rectOfView:view];
        for (DSHandle h = DSHandleBottomLeft; h <= DSHandleLeft; h++) {
            NSRect hr = DSHandleRect(r, h);
            [[NSColor blackColor] set];
            NSRectFill(hr);
            [[NSColor whiteColor] set];
            NSFrameRect(NSInsetRect(hr, -1, -1));
        }
    }
    [_guides draw];
    if (_showsRubberBand) {
        [[NSColor blackColor] set];
        NSBezierPath *path = [NSBezierPath bezierPathWithRect:
            NSInsetRect(NSIntegralRect(_rubberBand), 0.5, 0.5)];
        CGFloat dash[2] = { 3.0, 3.0 };
        [path setLineDash:dash count:2 phase:0];
        [path setLineWidth:1.0];
        [path stroke];
    }
}

#pragma mark - Parts

// The view whose cells or columns are selected.
- (NSView *)_enteredView {
    id first = [[_document selection] firstObject];
    if (![DSDocument isPart:first]) return nil;
    NSView *view = [_document viewOfPart:first];
    return [view window] == _editedWindow ? view : nil;
}

- (NSRect)rectOfPart:(id)part {
    NSView *view = [_document viewOfPart:part];
    if ([part isKindOfClass:[NSView class]]) return NSIntersectionRect([self _rectOfView:[part superview]], [self _rectOfView:part]);
    if ([part isKindOfClass:[NSTableColumn class]]) {
        NSTableView *table = [part tableView];
        NSUInteger index = [[table tableColumns] indexOfObjectIdenticalTo:part];
        if (index == NSNotFound) return NSZeroRect;
        NSTableHeaderView *header = [table headerView];
        NSRect r = header ? [header convertRect:[header headerRectOfColumn:index] toView:self]
                          : [table convertRect:[table rectOfColumn:index] toView:self];
        return NSIntersectionRect(r, [self _rectOfView:view]);
    }
    NSInteger row, column;
    if (![view isKindOfClass:[NSMatrix class]] ||
        ![(NSMatrix *)view getRow:&row column:&column ofCell:part]) {
        return NSZeroRect;
    }
    return [view convertRect:[(NSMatrix *)view cellFrameAtRow:row column:column] toView:self];
}

// The cell of a matrix or the column of a table under a point.
- (id)_partOfView:(NSView *)view atPoint:(NSPoint)point {
    if ([view isKindOfClass:[NSMatrix class]]) {
        NSMatrix *matrix = (NSMatrix *)view;
        NSInteger row, column;
        if ([matrix getRow:&row column:&column forPoint:[self convertPoint:point toView:matrix]]) {
            return [matrix cellAtRow:row column:column];
        }
        return nil;
    }
    if (![view isKindOfClass:[NSScrollView class]]) return nil;
    NSTableView *table = [(NSScrollView *)view documentView];
    if ([table isKindOfClass:[DSCustomView class]]) return NSPointInRect(point, [self rectOfPart:table]) ? table : nil;
    if (![table isKindOfClass:[NSTableView class]]) return nil;
    for (NSTableColumn *column in [table tableColumns]) {
        NSRect r = [self rectOfPart:column];
        if (point.x >= NSMinX(r) && point.x < NSMaxX(r)) return column;
    }
    return nil;
}

- (id)selectedPartAtPoint:(NSPoint)point {
    NSView *view = [self _enteredView];
    if (!view || !NSPointInRect(point, [self _rectOfView:view])) return nil;
    return [self _partOfView:view atPoint:point];
}

#pragma mark - Text in place

// The part of a button's frame its title takes.
static NSRect DSTitleRectOfButtonCell(NSButtonCell *cell, NSRect r) {
    CGFloat image = [cell image] ? [[cell image] size].width + 4 : 0;
    switch ([cell imagePosition]) {
        case NSImageLeft:  r.origin.x += image; r.size.width -= image; break;
        case NSImageRight: r.size.width -= image; break;
        default: break;
    }
    if ([cell isBordered]) r = NSInsetRect(r, 3, 2);
    return r;
}

// A field over `rect` that looks as the text it replaces.
- (void)_editText:(NSString *)text of:(id)object rect:(NSRect)rect font:(NSFont *)font
        alignment:(NSTextAlignment)alignment apply:(void (^)(NSString *text))apply {
    [self endTextEditing];
    font = font ?: [NSFont systemFontOfSize:12];
    // A line at least, in the middle of the frame.
    CGFloat line = ceil([font defaultLineHeightForFont]) + 2;
    if (NSHeight(rect) > line) {
        rect.origin.y += floor((NSHeight(rect) - line) / 2);
    } else {
        rect.origin.y -= floor((line - NSHeight(rect)) / 2);
    }
    rect.size.height = line;
    rect.size.width = MAX(NSWidth(rect), 24);
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSIntegralRect(rect)];
    [field setBezeled:NO];
    [field setBordered:NO];
    [field setDrawsBackground:YES];
    [field setBackgroundColor:[NSColor whiteColor]];
    [self _showTextEditor:field text:text of:object font:font alignment:alignment apply:apply];
}

- (void)_showTextEditor:(NSTextField *)field text:(NSString *)text of:(id)object font:(NSFont *)font
              alignment:(NSTextAlignment)alignment apply:(void (^)(NSString *text))apply {
    [_document recordPendingUndoStep];
    [field setFont:font];
    [field setAlignment:alignment];
    [field setStringValue:text ?: @""];
    [field setDelegate:self];
    _textEditor = field;
    _editedObject = object;
    _applyText = [apply copy];
    [self addSubview:field];
    [_editedWindow makeKeyWindow];
    [field selectText:nil];
}

- (void)_finishTextEditing:(BOOL)apply {
    if (!_textEditor) return;
    NSTextField *field = _textEditor;
    id object = _editedObject;
    void (^applyText)(NSString *) = _applyText;
    // Removing the field ends its editing again.
    _textEditor = nil;
    _editedObject = nil;
    _applyText = nil;
    [field validateEditing];
    NSString *text = [[field stringValue] copy];
    [field setDelegate:nil];
    [field abortEditing];
    [field removeFromSuperview];
    [_editedWindow makeFirstResponder:self];
    [self setNeedsDisplay:YES];
    [[self _contentView] setNeedsDisplay:YES];
    if (!apply || !([_document containsObject:object])) return;
    applyText(text);
    [_document objectDidChange:object];
}

- (void)endTextEditing {
    [self _finishTextEditing:YES];
}

// Return and a click elsewhere apply the text; Tab goes on to the next cell.
- (void)controlTextDidEndEditing:(NSNotification *)note {
    if ([note object] != _textEditor) return;
    id object = _editedObject;
    NSInteger movement = [[[note userInfo] objectForKey:@"NSTextMovement"] integerValue];
    [self _finishTextEditing:YES];
    if (movement != NSTabTextMovement && movement != NSBacktabTextMovement) return;
    NSView *view = [DSDocument isPart:object] ? [_document viewOfPart:object] : nil;
    NSArray *parts = [view isKindOfClass:[NSMatrix class]] ? [(NSMatrix *)view cells]
                                                           : [object isKindOfClass:[NSTableColumn class]]
                       ? [[object tableView] tableColumns] : nil;
    NSUInteger index = [parts indexOfObjectIdenticalTo:object];
    if (!parts || index == NSNotFound) return;
    NSUInteger count = [parts count];
    index = (index + (movement == NSTabTextMovement ? 1 : count - 1)) % count;
    [_document setSelection:@[ parts[index] ]];
    // Once the event that ended this one is over.
    [self performSelector:@selector(_editNextPart:) withObject:parts[index] afterDelay:0];
}

- (void)_editNextPart:(id)part {
    if ([_document containsObject:part] && [_document viewOfPart:part]) {
        [self _editTextOf:part atPoint:NSMakePoint(NSMinX([self rectOfPart:part]) + 1, 0)];
    }
}

// Escape leaves the text as it was.
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView
    doCommandBySelector:(SEL)command {
    // Selectors with and without types are different pointers.
    if (control != _textEditor || !(sel_isEqual(command, @selector(cancelOperation:)) ||
                                    sel_isEqual(command, @selector(complete:)))) {
        return NO;
    }
    [self _finishTextEditing:NO];
    return YES;
}

// Edits the text of a view, a cell or a column in place. NO if it has none.
- (BOOL)_editTextOf:(id)object atPoint:(NSPoint)point {
    __weak DSDocument *document = _document;
    if ([object isKindOfClass:[NSTableColumn class]]) {
        NSCell *header = [object headerCell];
        [self _editText:[header stringValue] of:object rect:NSInsetRect([self rectOfPart:object], 1, 1)
                   font:[header font] alignment:[header alignment]
                  apply:^(NSString *text) { [[object headerCell] setStringValue:text]; }];
        return YES;
    }
    if ([object isKindOfClass:[NSFormCell class]]) {
        NSFormCell *cell = object;
        NSRect r = [self rectOfPart:cell];
        CGFloat title = [cell titleWidth] + 3;
        if (point.x < NSMinX(r) + title) {
            r.size.width = title;
            [self _editText:[cell title] of:cell rect:r font:[cell titleFont]
                  alignment:[cell titleAlignment]
                      apply:^(NSString *text) {
                [cell setTitle:text];
                [(NSForm *)[document viewOfPart:cell] setValidateSize:YES];
            }];
        } else {
            r.origin.x += title;
            r.size.width -= title;
            [self _editText:[cell stringValue] of:cell rect:NSInsetRect(r, 2, 2) font:[cell font]
                  alignment:[cell alignment]
                      apply:^(NSString *text) { [cell setStringValue:text]; }];
        }
        return YES;
    }
    if ([object isKindOfClass:[NSButtonCell class]] ||
        ([object isKindOfClass:[NSButton class]] && ![object isKindOfClass:[NSPopUpButton class]])) {
        BOOL isCell = [object isKindOfClass:[NSCell class]];
        NSButtonCell *cell = isCell ? object : [object cell];
        if ([cell imagePosition] == NSImageOnly) return NO;
        NSRect r = isCell ? [self rectOfPart:object] : [self _rectOfView:object];
        [self _editText:[cell title] of:object rect:DSTitleRectOfButtonCell(cell, r) font:[cell font]
              alignment:[cell alignment]
                  apply:^(NSString *text) { [object setTitle:text]; }];
        return YES;
    }
    if ([object isKindOfClass:[NSTextFieldCell class]]) {
        NSTextFieldCell *cell = object;
        [self _editText:[cell stringValue] of:cell rect:NSInsetRect([self rectOfPart:cell], 2, 2)
                   font:[cell font] alignment:[cell alignment]
                  apply:^(NSString *text) { [cell setStringValue:text]; }];
        return YES;
    }
    if ([object isKindOfClass:[NSTextField class]]) {
        // The same frame and border: the text stays where it was.
        NSTextField *original = object;
        [self endTextEditing];
        NSTextField *field = [[NSTextField alloc] initWithFrame:[self _rectOfView:original]];
        [field setBezeled:[original isBezeled]];
        [field setBordered:[original isBordered]];
        [field setDrawsBackground:YES];
        [field setBackgroundColor:[original drawsBackground] ? [original backgroundColor]
                                                             : [NSColor whiteColor]];
        [field setTextColor:[original textColor]];
        [self _showTextEditor:field text:[original stringValue] of:original font:[original font]
                    alignment:[original alignment]
                        apply:^(NSString *text) { [original setStringValue:text]; }];
        return YES;
    }
    if ([object isKindOfClass:[NSBox class]]) {
        NSBox *box = object;
        if ([box titlePosition] == NSNoTitle || [box boxType] == NSBoxSeparator) return NO;
        NSRect r = [box convertRect:[box titleRect] toView:self];
        if (!NSPointInRect(point, NSInsetRect(r, -4, -2))) return NO;
        // Room to type a longer one.
        CGFloat width = MIN(MAX(NSWidth(r), 80), MAX(NSWidth(r), NSWidth([box frame]) - 8));
        r = NSInsetRect(r, -(width - NSWidth(r)) / 2, 0);
        [self _editText:[box title] of:box rect:r font:[box titleFont] alignment:NSCenterTextAlignment
                  apply:^(NSString *text) { [box setTitle:text]; }];
        return YES;
    }
    return NO;
}

// A double-click, as in Interface Builder: it enters a matrix, a form or a
// table, opens the items of a pop-up button, or edits a text in place.
- (BOOL)_doubleClickAtPoint:(NSPoint)point {
    id part = [self selectedPartAtPoint:point];
    if (part) {
        [_document setSelection:@[ part ]];
        return [self _editTextOf:part atPoint:point];
    }
    NSView *hit = [self designViewAtPoint:point];
    if (!hit) return NO;
    part = [self _partOfView:hit atPoint:point];
    if (part) {
        [_document setSelection:@[ part ]];
        return YES;
    }
    if ([hit isKindOfClass:[NSPopUpButton class]]) {
        [_document showItemsOfPopUpButton:(NSPopUpButton *)hit];
        return YES;
    }
    return [self _editTextOf:hit atPoint:point];
}

#pragma mark - Mouse

- (void)mouseDown:(NSEvent *)event {
    [self endTextEditing];
    [_editedWindow makeFirstResponder:self];
    [_document makeActive];
    NSPoint point = [self convertPoint:[event locationInWindow] fromView:nil];
    BOOL extend = ([event modifierFlags] & NSShiftKeyMask) != 0;

    NSUInteger modifiers = [event modifierFlags] & (NSControlKeyMask | NSShiftKeyMask |
                                                    NSAlternateKeyMask | NSCommandKeyMask);
    if ([event clickCount] == 2 && !modifiers && [self _doubleClickAtPoint:point]) return;

    // Inside the view entered, a click is for its cells or columns.
    id part = [self selectedPartAtPoint:point];
    if (part && ([event modifierFlags] & NSControlKeyMask)) {
        [DSConnectionTracker trackConnectionFrom:part document:_document event:event];
        return;
    }
    if (part) {
        NSMutableArray *parts = extend ? [[_document selection] mutableCopy] : [NSMutableArray array];
        if ([parts indexOfObjectIdenticalTo:part] == NSNotFound) [parts addObject:part];
        else if ([parts count] > 1) [parts removeObjectIdenticalTo:part];
        [_document setSelection:parts];
        return;
    }

    // A handle of the only selected view starts a resize.
    NSArray *selected = [self _enteredView] ? @[ [self _enteredView] ] : [self _selectedViews];
    if ([selected count] == 1 && !extend) {
        DSHandle h = [self _handleAtPoint:point ofView:selected[0]];
        if (h != DSHandleNone) {
            [self _resizeView:selected[0] handle:h event:event];
            return;
        }
    }

    NSView *hit = [self designViewAtPoint:point];
    if ([event modifierFlags] & NSControlKeyMask) {
        [DSConnectionTracker trackConnectionFrom:hit ? [_document connectableObjectFor:hit] : _editedWindow
                                        document:_document event:event];
        return;
    }
    if (!hit) {
        if (!extend) [_document setSelection:@[ _editedWindow ]];
        [self _trackRubberBandFrom:point extend:extend];
        return;
    }

    NSMutableArray *selection = [[_document selection] mutableCopy];
    BOOL isSelected = [selection indexOfObjectIdenticalTo:hit] != NSNotFound;
    if (extend) {
        if (isSelected) [selection removeObjectIdenticalTo:hit];
        else [selection addObject:hit];
        [selection filterUsingPredicate:[NSPredicate predicateWithBlock:
            ^BOOL(id object, NSDictionary *bindings) {
                return [object isKindOfClass:[NSView class]];
            }]];
        [_document setSelection:selection];
        return;
    }
    if (!isSelected) [_document setSelection:@[ hit ]];
    [self _moveSelectionWithEvent:event];
}

- (void)_moveSelectionWithEvent:(NSEvent *)event {
    NSArray<NSView *> *views = [self _selectedViews];
    if (![views count]) return;
    NSPoint start = [self convertPoint:[event locationInWindow] fromView:nil];
    NSRect first = [self _rectOfView:views[0]], all = first;
    for (NSView *view in views) all = NSUnionRect(all, [self _rectOfView:view]);
    _guides = [self _guidesIn:[views[0] superview] except:views];
    NSMutableArray *origins = [NSMutableArray array];
    for (NSView *view in views) [origins addObject:[NSValue valueWithPoint:[view frame].origin]];

    BOOL moved = NO;
    while (YES) {
        NSEvent *e = [_editedWindow nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask];
        if ([e type] == NSLeftMouseUp) break;
        NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
        CGFloat dx = round(p.x - start.x), dy = round(p.y - start.y);
        if (!moved && fabs(dx) < 2 && fabs(dy) < 2) continue;
        moved = YES;
        if ([DSGrid isOn]) {
            NSSize offset = [DSGrid offsetForRect:NSOffsetRect(first, dx, dy)];
            dx += offset.width;
            dy += offset.height;
        } else if (_guides && !([e modifierFlags] & NSShiftKeyMask)) {
            NSSize offset = [_guides offsetForRect:NSOffsetRect(all, dx, dy)
                                        horizontal:DSGuideAll vertical:DSGuideAll];
            dx += offset.width;
            dy += offset.height;
        }
        [_guides showForRect:NSOffsetRect(all, dx, dy) horizontal:DSGuideAll vertical:DSGuideAll];
        [views enumerateObjectsUsingBlock:^(NSView *view, NSUInteger i, BOOL *stop) {
            NSPoint o = [origins[i] pointValue];
            [[view superview] setNeedsDisplayInRect:[view frame]];
            [view setFrameOrigin:NSMakePoint(o.x + dx, o.y + dy)];
            [view setNeedsDisplay:YES];
        }];
        [self setNeedsDisplay:YES];
    }
    [self _endGuides];
    if (moved) {
        for (NSView *view in views) [_document objectDidChange:view];
    }
}

- (void)_resizeView:(NSView *)view handle:(DSHandle)handle event:(NSEvent *)event {
    NSPoint start = [self convertPoint:[event locationInWindow] fromView:nil];
    NSRect original = [view frame], edges = [self _rectOfView:view];
    BOOL left = handle == DSHandleBottomLeft || handle == DSHandleLeft || handle == DSHandleTopLeft;
    BOOL bottom = handle == DSHandleBottomLeft || handle == DSHandleBottom || handle == DSHandleBottomRight;
    BOOL right = handle == DSHandleBottomRight || handle == DSHandleRight || handle == DSHandleTopRight;
    BOOL top = handle == DSHandleTopLeft || handle == DSHandleTop || handle == DSHandleTopRight;
    DSGuideParts horizontal = left ? DSGuideMin : right ? DSGuideMax : 0;
    DSGuideParts vertical = bottom ? DSGuideMin : top ? DSGuideMax : 0;
    _guides = [self _guidesIn:[view superview] except:@[ view ]];
    BOOL changed = NO;
    while (YES) {
        NSEvent *e = [_editedWindow nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask];
        if ([e type] == NSLeftMouseUp) break;
        NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
        CGFloat dx = round(p.x - start.x), dy = round(p.y - start.y);
        if ([DSGrid isOn]) {
            // The edges that are dragged go on the grid.
            CGFloat x = left ? NSMinX(edges) : NSMaxX(edges);
            CGFloat y = bottom ? NSMinY(edges) : NSMaxY(edges);
            dx = [DSGrid snap:x + dx] - x;
            dy = [DSGrid snap:y + dy] - y;
        } else if (_guides && !([e modifierFlags] & NSShiftKeyMask)) {
            // Only the edges that are dragged count.
            NSSize offset = [_guides offsetForRect:NSOffsetRect(edges, dx, dy)
                                        horizontal:horizontal vertical:vertical];
            dx += offset.width;
            dy += offset.height;
        }
        NSRect f = original;
        if (left) {
            dx = MIN(dx, f.size.width - kMinViewSize);
            f.origin.x += dx; f.size.width -= dx;
        }
        if (right) {
            f.size.width = MAX(kMinViewSize, f.size.width + dx);
        }
        if (bottom) {
            dy = MIN(dy, f.size.height - kMinViewSize);
            f.origin.y += dy; f.size.height -= dy;
        }
        if (top) {
            f.size.height = MAX(kMinViewSize, f.size.height + dy);
        }
        [[view superview] setNeedsDisplayInRect:NSUnionRect([view frame], f)];
        [view setFrame:f];
        [_guides showForRect:[self _rectOfView:view] horizontal:horizontal vertical:vertical];
        [view setNeedsDisplay:YES];
        [self setNeedsDisplay:YES];
        changed = YES;
    }
    [self _endGuides];
    if (changed) [_document objectDidChange:view];
}

- (void)_trackRubberBandFrom:(NSPoint)start extend:(BOOL)extend {
    NSArray *initial = extend ? [_document selection] : @[];
    while (YES) {
        NSEvent *e = [_editedWindow nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask];
        if ([e type] == NSLeftMouseUp) break;
        NSPoint p = [self convertPoint:[e locationInWindow] fromView:nil];
        _rubberBand = NSMakeRect(MIN(start.x, p.x), MIN(start.y, p.y),
                                 fabs(p.x - start.x), fabs(p.y - start.y));
        _showsRubberBand = YES;

        NSMutableArray *selection = [NSMutableArray array];
        for (id object in initial) {
            if ([object isKindOfClass:[NSView class]]) [selection addObject:object];
        }
        // The topmost first: the others are aligned with it, as in Interface Builder.
        NSArray *subviews = [[_document designSubviewsOfView:[self _contentView]]
            sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
                NSRect ra = [self _rectOfView:a], rb = [self _rectOfView:b];
                if (NSMaxY(ra) != NSMaxY(rb)) {
                    return NSMaxY(ra) > NSMaxY(rb) ? NSOrderedAscending : NSOrderedDescending;
                }
                return NSMinX(ra) < NSMinX(rb) ? NSOrderedAscending
                     : NSMinX(ra) > NSMinX(rb) ? NSOrderedDescending : NSOrderedSame;
            }];
        for (NSView *view in subviews) {
            if (NSIntersectsRect(_rubberBand, [self _rectOfView:view]) &&
                [selection indexOfObjectIdenticalTo:view] == NSNotFound) {
                [selection addObject:view];
            }
        }
        if ([selection count]) [_document setSelection:selection];
        else if (!extend) [_document setSelection:@[ _editedWindow ]];
        [self setNeedsDisplay:YES];
    }
    _showsRubberBand = NO;
    [self setNeedsDisplay:YES];
}

#pragma mark - Keyboard

- (void)keyDown:(NSEvent *)event {
    NSString *chars = [event charactersIgnoringModifiers];
    if (![chars length]) return;
    unichar c = [chars characterAtIndex:0];
    CGFloat step = ([event modifierFlags] & NSShiftKeyMask) ? 10.0 : 1.0;
    NSPoint delta = NSZeroPoint;
    switch (c) {
        case NSLeftArrowFunctionKey:  delta.x = -step; break;
        case NSRightArrowFunctionKey: delta.x =  step; break;
        case NSUpArrowFunctionKey:    delta.y =  step; break;
        case NSDownArrowFunctionKey:  delta.y = -step; break;
        case NSDeleteCharacter:
        case NSBackspaceCharacter:
        case NSDeleteFunctionKey:
            [self delete:nil];
            return;
        default:
            [super keyDown:event];
            return;
    }
    for (NSView *view in [self _selectedViews]) {
        NSPoint o = [view frame].origin;
        [[view superview] setNeedsDisplayInRect:[view frame]];
        [view setFrameOrigin:NSMakePoint(o.x + delta.x, o.y + delta.y)];
        [_document objectDidChange:view];
    }
    [self setNeedsDisplay:YES];
}

- (void)delete:(id)sender {
    NSArray *views = [self _enteredView] ? [_document selection] : [self _selectedViews];
    if ([views count]) {
        [_document removeObjects:views];
        [[self _contentView] setNeedsDisplay:YES];
    }
}

#pragma mark - Palette drops

- (NSString *)_itemFromDrag:(id<NSDraggingInfo>)sender {
    NSString *item = [[sender draggingPasteboard] stringForType:DSPaletteItemPboardType];
    if ([DSPaletteItems isFormatterItem:item]) {
        return [self _formatterTargetOf:sender] ? item : nil;
    }
    return (item && [DSPaletteItems isViewItem:item]) ? item : nil;
}

// What a formatter goes to: the text field under the mouse, the cell of a form
// or a matrix, or the column of a table.
- (id)_formatterTargetOf:(id<NSDraggingInfo>)sender {
    NSPoint point = [self convertPoint:[sender draggingLocation] fromView:nil];
    NSView *hit = [self designViewAtPoint:point];
    if (!hit) return nil;
    id target = [self _partOfView:hit atPoint:point] ?: hit;
    return [DSFormatters cellForObject:target] ? target : nil;
}

// The view that will hold what is dropped there: a box, or the content view.
- (NSView *)_superviewForRect:(NSRect)rect {
    NSView *hit = [self designViewAtPoint:NSMakePoint(NSMidX(rect), NSMidY(rect))];
    while (hit && ![_document contentContainerOfView:hit]) hit = [hit superview];
    return hit && [hit window] == _editedWindow ? hit : [self _contentView];
}

// Where a view dragged from the palettes goes, on the grid or on the guides.
- (NSRect)_rectForDrag:(id<NSDraggingInfo>)sender size:(NSSize)size {
    NSPoint corner = [self convertPoint:[sender draggedImageLocation] fromView:nil];
    NSRect rect = NSMakeRect(round(corner.x), round(corner.y), size.width, size.height);
    NSView *superview = [self _superviewForRect:rect];
    _guides = [self _guidesIn:[_document contentContainerOfView:superview] ?: superview except:@[]];
    NSSize offset = NSZeroSize;
    if ([DSGrid isOn]) offset = [DSGrid offsetForRect:rect];
    else if (_guides) offset = [_guides offsetForRect:rect horizontal:DSGuideAll vertical:DSGuideAll];
    rect = NSOffsetRect(rect, offset.width, offset.height);
    [_guides showForRect:rect horizontal:DSGuideAll vertical:DSGuideAll];
    return rect;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    NSString *item = [self _itemFromDrag:sender];
    _addedSize = NSZeroSize;
    if (item && ![DSPaletteItems isFormatterItem:item]) {
        _addedSize = [(NSView *)[DSPaletteItems createObjectForItem:item] frame].size;
    }
    return [self draggingUpdated:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    NSString *item = [self _itemFromDrag:sender];
    if (!item) return NSDragOperationNone;
    if (_addedSize.width > 0) {
        [self _rectForDrag:sender size:_addedSize];
        [self setNeedsDisplay:YES];
        [_editedWindow displayIfNeeded];
    }
    return NSDragOperationCopy;
}

- (void)draggingExited:(id<NSDraggingInfo>)sender {
    [self _endGuides];
    [_editedWindow displayIfNeeded];
}

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
    return [self _itemFromDrag:sender] != nil;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSString *item = [self _itemFromDrag:sender];
    if (!item) return NO;
    if ([DSPaletteItems isFormatterItem:item]) {
        id target = [self _formatterTargetOf:sender];
        [DSFormatters setFormatter:[DSPaletteItems createObjectForItem:item] ofObject:target];
        [_document setSelection:@[ target ]];
        [_document objectDidChange:target];
        [_editedWindow makeKeyAndOrderFront:nil];
        [_editedWindow makeFirstResponder:self];
        [[DSInspectorController sharedController] showPane:DSInspectorFormatter];
        return YES;
    }
    NSView *view = [DSPaletteItems createObjectForItem:item];
    if (!view) return NO;

    NSRect rect = [self _rectForDrag:sender size:[view frame].size];
    [self _endGuides];
    NSView *superview = [self _superviewForRect:rect];
    NSView *container = [_document contentContainerOfView:superview] ?: superview;
    NSPoint origin = [container convertPoint:rect.origin fromView:self];
    [view setFrameOrigin:NSMakePoint(round(origin.x), round(origin.y))];

    [_document addView:view toSuperview:superview];
    [_document setSelection:@[ view ]];
    [_document objectDidChange:view];
    [_editedWindow makeKeyAndOrderFront:nil];
    [_editedWindow makeFirstResponder:self];
    return YES;
}

@end

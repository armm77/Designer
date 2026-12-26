/*
   Project: Designer
   Module:  DSObjectsView

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSObjectsView.h"
#import "DSDocument.h"
#import "DSConnectionTracker.h"
#import "DSPlaceholders.h"
#import "DSPaletteItems.h"
#import "DSIcons.h"
#import "DSClassInfo.h"

// Measured on Interface Builder 4.2: icons 100 apart across, 75 down.
static const CGFloat kCellWidth  = 100.0;
static const CGFloat kCellHeight = 75.0;
static const CGFloat kIconSide   = 48.0;
static const CGFloat kMargin     = 4.0;
static const CGFloat kRowHeight  = 17.0;    // list mode

@implementation DSObjectsView {
    __weak DSDocument *_document;
    NSArray *_objects;
}

- (instancetype)initWithFrame:(NSRect)frame document:(DSDocument *)document {
    if ((self = [super initWithFrame:frame])) {
        _document = document;
        _objects = @[];
        [self registerForDraggedTypes:@[ DSPaletteItemPboardType ]];
        [self reloadObjects];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

+ (NSImage *)iconForObject:(id)object document:(DSDocument *)document {
    if (object == document.owner) {
        // The screen of an application, or the cube of any other object.
        BOOL application = [DSClassInfo isClass:document.owner.className kindOf:@"NSApplication"
                                       document:document];
        return [DSIcons iconNamed:application ? DSIconOwnerApplication : DSIconOwner];
    }
    if (object == document.firstResponder) return [DSIcons iconNamed:DSIconFirstResponder];
    if ([object isKindOfClass:[NSPanel class]]) return [DSIcons iconNamed:DSIconPanel];
    if ([object isKindOfClass:[NSWindow class]]) return [DSIcons iconNamed:DSIconWindow];
    if ([object isKindOfClass:[NSMenu class]]) return [DSIcons iconNamed:DSIconMenu];
    return [DSIcons iconNamed:DSIconObject];
}

#pragma mark - Layout

- (void)setListMode:(BOOL)listMode {
    _listMode = listMode;
    [self reloadObjects];
}

- (NSUInteger)_columns {
    NSScrollView *scroll = [self enclosingScrollView];
    CGFloat width = scroll ? [scroll contentSize].width : [self frame].size.width;
    return MAX(1, (NSUInteger)floor(width / kCellWidth));
}

- (void)reloadObjects {
    _objects = [_document topLevelObjects] ?: @[];
    NSUInteger columns = [self _columns];
    NSUInteger rows = ([_objects count] + columns - 1) / columns;
    CGFloat height = _listMode ? [_objects count] * kRowHeight : rows * kCellHeight + kMargin;
    NSScrollView *scroll = [self enclosingScrollView];
    NSSize visible = scroll ? [scroll contentSize] : [self frame].size;
    [self setFrameSize:NSMakeSize(visible.width,
                                  MAX(visible.height, height))];
    [self setNeedsDisplay:YES];
}

- (NSRect)_cellRectAtIndex:(NSUInteger)i {
    if (_listMode) return NSMakeRect(0, i * kRowHeight, [self bounds].size.width, kRowHeight);
    NSUInteger columns = [self _columns];
    return NSMakeRect((i % columns) * kCellWidth,
                      kMargin + (i / columns) * kCellHeight,
                      kCellWidth, kCellHeight);
}

- (NSRect)rectForObject:(id)object {
    NSUInteger i = [_objects indexOfObjectIdenticalTo:object];
    if (i == NSNotFound) return NSZeroRect;
    NSRect cell = [self _cellRectAtIndex:i];
    if (_listMode) return cell;
    return NSMakeRect(NSMidX(cell) - kIconSide / 2.0, cell.origin.y + 2, kIconSide, kIconSide);
}

- (id)objectAtPoint:(NSPoint)point {
    for (NSUInteger i = 0; i < [_objects count]; i++) {
        if (NSPointInRect(point, [self _cellRectAtIndex:i])) return _objects[i];
    }
    return nil;
}

- (void)resizeWithOldSuperviewSize:(NSSize)oldSize {
    [super resizeWithOldSuperviewSize:oldSize];
    [self reloadObjects];
}

#pragma mark - Drawing

// Interface Builder cuts long names: "First Respond...".
static NSString *DSTruncated(NSString *text, NSDictionary *attrs, CGFloat width) {
    if ([text sizeWithAttributes:attrs].width <= width) return text;
    for (NSUInteger n = [text length]; n > 1; n--) {
        NSString *cut = [[text substringToIndex:n - 1] stringByAppendingString:@"..."];
        if ([cut sizeWithAttributes:attrs].width <= width) return cut;
    }
    return text;
}

// Interface Builder's outline mode: "Class (Name)" per row.
- (void)_drawListInRect:(NSRect)dirty selection:(NSArray *)selection {
    NSDictionary *attrs = @{ NSFontAttributeName : [NSFont systemFontOfSize:11] };
    for (NSUInteger i = 0; i < [_objects count]; i++) {
        id object = _objects[i];
        NSRect row = [self _cellRectAtIndex:i];
        if (!NSIntersectsRect(row, dirty)) continue;
        BOOL selected = [selection indexOfObjectIdenticalTo:object] != NSNotFound;
        if (selected) {
            [[NSColor whiteColor] set];
            NSRectFill(row);
        }
        BOOL connected = [[_document connectionsFromObject:object] count] ||
                         [[_document connectionsToObject:object] count];
        NSRect dot = NSMakeRect(NSMinX(row) + 6, NSMidY(row) - 3.5, 7, 7);
        NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:dot];
        [(connected ? [NSColor darkGrayColor] : [NSColor whiteColor]) set];
        [circle fill];
        [[NSColor blackColor] set];
        [circle stroke];
        NSString *cls = [_document classNameForObject:object];
        NSString *name = [_document displayNameForObject:object];
        NSString *text = [name isEqualToString:cls] ? cls
                         : [NSString stringWithFormat:@"%@ (%@)", cls, name];
        [text drawAtPoint:NSMakePoint(NSMinX(row) + 20, NSMinY(row) + 1) withAttributes:attrs];
    }
}

- (void)drawRect:(NSRect)dirty {
    // The beige of Interface Builder's document window.
    [[NSColor colorWithCalibratedRed:0.84 green:0.72 blue:0.56 alpha:1] set];
    NSRectFill(dirty);

    NSArray *selection = [_document selection];
    if (_listMode) {
        [self _drawListInRect:dirty selection:selection];
        return;
    }
    NSDictionary *attrs = @{ NSFontAttributeName : [NSFont systemFontOfSize:10],
                             NSForegroundColorAttributeName : [NSColor blackColor] };
    for (NSUInteger i = 0; i < [_objects count]; i++) {
        id object = _objects[i];
        NSRect cell = [self _cellRectAtIndex:i];
        if (!NSIntersectsRect(cell, dirty)) continue;
        NSRect iconRect = [self rectForObject:object];
        BOOL selected = [selection indexOfObjectIdenticalTo:object] != NSNotFound;
        if (selected) {
            // Interface Builder's white rounded backing (tvIcon).
            NSImage *back = [DSIcons artworkNamed:@"tvIcon_nib"];
            NSRect backRect = NSInsetRect(iconRect, -9, -2);
            if (back) {
                [back drawInRect:backRect fromRect:NSZeroRect operation:NSCompositeSourceOver
                        fraction:1.0 respectFlipped:YES hints:nil];
            } else {
                [[NSColor whiteColor] set];
                NSRectFill(backRect);
            }
        }
        NSImage *icon = [DSObjectsView iconForObject:object document:_document];
        [icon drawInRect:iconRect fromRect:NSZeroRect
               operation:NSCompositeSourceOver fraction:1.0 respectFlipped:YES hints:nil];

        BOOL placeholder = object == _document.owner || object == _document.firstResponder;
        NSDictionary *labelAttrs = placeholder
            ? @{ NSFontAttributeName : [NSFont systemFontOfSize:10],
                 NSForegroundColorAttributeName : [NSColor darkGrayColor] } : attrs;
        NSString *label = DSTruncated([_document displayNameForObject:object], labelAttrs, kCellWidth - 4);
        NSSize size = [label sizeWithAttributes:labelAttrs];
        CGFloat width = MIN(size.width, kCellWidth - 4);
        NSRect labelRect = NSMakeRect(NSMidX(cell) - width / 2.0, NSMaxY(iconRect) + 4,
                                      width, size.height);
        [label drawInRect:labelRect withAttributes:labelAttrs];
    }
}

#pragma mark - Events

- (void)mouseDown:(NSEvent *)event {
    [[self window] makeFirstResponder:self];
    [_document makeActive];
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    id object = [self objectAtPoint:p];
    BOOL extend = ([event modifierFlags] & NSShiftKeyMask) != 0;
    if (object && ([event modifierFlags] & NSControlKeyMask)) {
        [DSConnectionTracker trackConnectionFrom:object document:_document event:event];
        return;
    }

    if (!object) {
        if (!extend) [_document setSelection:@[]];
        return;
    }
    if (extend) {
        NSMutableArray *selection = [NSMutableArray array];
        for (id o in [_document selection]) {
            if ([_objects indexOfObjectIdenticalTo:o] != NSNotFound) [selection addObject:o];
        }
        if ([selection indexOfObjectIdenticalTo:object] != NSNotFound) {
            [selection removeObjectIdenticalTo:object];
        } else {
            [selection addObject:object];
        }
        [_document setSelection:selection];
    } else {
        [_document setSelection:@[ object ]];
    }
    if ([event clickCount] == 2 && [object isKindOfClass:[NSMenu class]]) {
        [_document showMenu:object];
    } else if ([event clickCount] == 2 && [object isKindOfClass:[NSWindow class]]) {
        [_document showWindow:object];
    }
}

- (void)keyDown:(NSEvent *)event {
    NSString *chars = [event charactersIgnoringModifiers];
    unichar c = [chars length] ? [chars characterAtIndex:0] : 0;
    if (c == NSDeleteCharacter || c == NSBackspaceCharacter || c == NSDeleteFunctionKey) {
        [self delete:nil];
    } else {
        [super keyDown:event];
    }
}

- (void)delete:(id)sender {
    NSMutableArray *objects = [NSMutableArray array];
    for (id o in [_document selection]) {
        if ([_objects indexOfObjectIdenticalTo:o] != NSNotFound &&
            ![o isKindOfClass:[DSPlaceholder class]]) {
            [objects addObject:o];
        }
    }
    if ([objects count]) [_document removeObjects:objects];
}

#pragma mark - Palette drops (windows, panels, objects)

- (NSString *)_itemFromDrag:(id<NSDraggingInfo>)sender {
    NSString *item = [[sender draggingPasteboard] stringForType:DSPaletteItemPboardType];
    return (item && ![DSPaletteItems isViewItem:item] && ![DSPaletteItems isMenuItem:item] &&
            ![DSPaletteItems isFormatterItem:item]) ? item : nil;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return [self _itemFromDrag:sender] ? NSDragOperationCopy : NSDragOperationNone;
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    return [self draggingEntered:sender];
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSString *item = [self _itemFromDrag:sender];
    if (!item) return NO;
    id object = [DSPaletteItems createObjectForItem:item];
    [_document addTopLevelObject:object];
    [_document setSelection:@[ object ]];
    if ([object isKindOfClass:[NSWindow class]]) [_document showWindow:object];
    return YES;
}

@end

/*
   Project: Designer
   Module:  DSCommands

   Copyright (C) 2020-2026 Andres Morales

   Menu commands of the application delegate that act on the active
   document: editing (copy, paste, duplicate, select all, delete, undo),
   layout, classes, images and sounds, preferences, help and palettes.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSAppDelegate.h"
#import <DesktopKit/NXTOpenPanel.h>
#import <DesktopKit/NXTAlert.h>
#import "DSDocument.h"
#import "DSDocumentWindowController.h"
#import "DSClassesView.h"
#import "DSClassInfo.h"
#import "DSPlaceholders.h"
#import "DSEditorOverlay.h"
#import "DSInspectorController.h"
#import "DSPaletteController.h"
#import "DSPaletteItems.h"
#import "DSGormArchive.h"
#import "DSGrid.h"
#import "DSGuides.h"
#import "DSResourcesView.h"

static NSString *const DSObjectsPboardType = @"DSDesignerObjectsPboardType";

@implementation DSAppDelegate (DSCommands)

#pragma mark - Helpers

- (DSDocument *)_document {
    return [DSDocument activeDocument];
}

- (NSArray<NSView *> *)_selectedViews {
    NSMutableArray *views = [NSMutableArray array];
    for (id object in [[self _document] selection]) {
        if ([object isKindOfClass:[NSView class]]) [views addObject:object];
    }
    return views;
}

- (NSString *)_selectedClassName {
    DSDocument *document = [self _document];
    NSArray *selection = [document selection];
    if ([selection count] != 1) return nil;
    id object = selection[0];
    if ([object isKindOfClass:[DSClassRef class]]) return ((DSClassRef *)object).name;
    return [document classNameForObject:object];
}

- (DSDocumentWindowController *)_documentWindowController {
    for (NSWindowController *c in [[self _document] windowControllers]) {
        if ([c isKindOfClass:[DSDocumentWindowController class]]) return (DSDocumentWindowController *)c;
    }
    return nil;
}

- (void)_selectClass:(NSString *)name {
    DSDocument *document = [self _document];
    DSDocumentWindowController *controller = [self _documentWindowController];
    [controller showClasses];
    [[controller classesView] reload];
    [[controller classesView] revealClass:name];
    [document setSelection:@[ [DSClassRef refWithName:name] ]];
}

static NSRect DSWindowRect(NSView *view) {
    return [[view superview] convertRect:[view frame] toView:nil];
}

static void DSSetWindowRect(NSView *view, NSRect rect) {
    [[view superview] setNeedsDisplayInRect:[view frame]];
    rect = [[view superview] convertRect:rect fromView:nil];
    // Whole coordinates, but the size as it is (NSIntegralRect would make it larger).
    rect.origin = NSMakePoint(round(rect.origin.x), round(rect.origin.y));
    [view setFrame:rect];
    [view setNeedsDisplay:YES];
}

- (void)_viewsChanged:(NSArray *)views {
    for (NSView *view in views) [[self _document] objectDidChange:view];
}

#pragma mark - Edit

- (void)undo:(id)sender {
    [[self _document] recordPendingUndoStep];
    NSUndoManager *undo = [[self _document] undoManager];
    if ([undo canUndo]) [undo undo]; else NSBeep();
}

- (void)redo:(id)sender {
    [[self _document] recordPendingUndoStep];
    NSUndoManager *undo = [[self _document] undoManager];
    if ([undo canRedo]) [undo redo]; else NSBeep();
}

- (void)delete:(id)sender {
    DSDocument *document = [self _document];
    NSMutableArray *objects = [NSMutableArray array];
    for (id object in [document selection]) {
        if ([object isKindOfClass:[DSClassRef class]]) {
            [self removeSelectedClass:sender];
            return;
        }
        if ([object isKindOfClass:[DSResourceRef class]]) {
            // A sound or an image of the document; the system's stay.
            DSResourceRef *resource = object;
            if (resource.system || !resource.file) {
                NSBeep();
            } else {
                [document setSelection:@[]];
                [document removeResource:resource.file];
            }
            return;
        }
        [objects addObject:object];
    }
    if (![objects count]) {
        NSBeep();
        return;
    }
    [document removeObjects:objects];
}

- (void)selectAll:(id)sender {
    DSDocument *document = [self _document];
    if (!document) return;
    NSWindow *key = [NSApp keyWindow];
    if ([[document windows] indexOfObjectIdenticalTo:key] != NSNotFound) {
        [document setSelection:[document designSubviewsOfView:[key contentView]]];
        return;
    }
    NSMutableArray *objects = [NSMutableArray array];
    for (id object in [document topLevelObjects]) {
        if (object != document.owner && object != document.firstResponder) [objects addObject:object];
    }
    [document setSelection:objects];
}

// What can be copied: views, menu items, or top-level objects.
- (NSDictionary *)_copiedSelection {
    DSDocument *document = [self _document];
    NSArray *selection = [document selection];
    if (![selection count]) return nil;
    id first = selection[0];
    NSString *kind = nil;
    if ([first isKindOfClass:[NSView class]]) kind = @"views";
    else if ([first isKindOfClass:[NSMenuItem class]]) kind = @"menuItems";
    else if ([first isKindOfClass:[NSWindow class]] || [first isKindOfClass:[DSObjectProxy class]]) {
        kind = @"topLevel";
    }
    if (!kind) return nil;
    NSMutableArray *objects = [NSMutableArray array];
    for (id object in selection) {
        BOOL same = [kind isEqualToString:@"views"] ? [object isKindOfClass:[NSView class]]
                  : [kind isEqualToString:@"menuItems"] ? [object isKindOfClass:[NSMenuItem class]]
                  : ([object isKindOfClass:[NSWindow class]] || [object isKindOfClass:[DSObjectProxy class]]);
        if (same) [objects addObject:object];
    }
    // The editing overlays must not be archived with the windows.
    NSMutableArray *windows = [NSMutableArray array];
    for (id object in objects) if ([object isKindOfClass:[NSWindow class]]) [windows addObject:object];
    for (NSWindow *w in windows) [[document overlayForWindow:w] detach];
    NSData *data = nil;
    @try {
        data = [NSArchiver archivedDataWithRootObject:objects];
    } @catch (NSException *e) {
        NSLog(@"Designer: could not copy: %@", [e reason]);
    }
    for (NSWindow *w in windows) [[document overlayForWindow:w] attach];
    return data ? @{ @"kind" : kind, @"data" : data } : nil;
}

- (NSArray *)_objectsFromCopy:(NSDictionary *)copy {
    NSUnarchiver *unarchiver = [[NSUnarchiver alloc] initForReadingWithData:copy[@"data"]];
    [unarchiver decodeClassName:@"GSNibItem" asClassName:@"DSObjectProxy"];
    [unarchiver decodeClassName:@"GSCustomView" asClassName:@"DSCustomView"];
    @try {
        NSArray *objects = [unarchiver decodeObject];
        for (id object in objects) {
            if ([object isKindOfClass:[NSView class]]) DSReflectScrollers(object);
            else if ([object isKindOfClass:[NSWindow class]]) DSReflectScrollers([object contentView]);
        }
        return objects;
    } @catch (NSException *e) {
        NSLog(@"Designer: could not paste: %@", [e reason]);
        return nil;
    }
}

- (void)copy:(id)sender {
    NSDictionary *copy = [self _copiedSelection];
    if (!copy) {
        NSBeep();
        return;
    }
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes:@[ DSObjectsPboardType ] owner:nil];
    [pb setData:[NSArchiver archivedDataWithRootObject:copy] forType:DSObjectsPboardType];
}

- (void)cut:(id)sender {
    if (![self _copiedSelection]) {
        NSBeep();
        return;
    }
    [self copy:sender];
    [self delete:sender];
}

- (void)paste:(id)sender {
    NSData *data = [[NSPasteboard generalPasteboard] dataForType:DSObjectsPboardType];
    NSDictionary *copy = data ? [NSUnarchiver unarchiveObjectWithData:data] : nil;
    if (![copy isKindOfClass:[NSDictionary class]]) {
        NSBeep();
        return;
    }
    [self _pasteCopy:copy];
}

- (void)duplicate:(id)sender {
    NSDictionary *copy = [self _copiedSelection];
    if (!copy) {
        NSBeep();
        return;
    }
    [self _pasteCopy:copy];
}

- (void)_pasteCopy:(NSDictionary *)copy {
    DSDocument *document = [self _document];
    NSArray *objects = [self _objectsFromCopy:copy];
    if (!document || ![objects count]) {
        NSBeep();
        return;
    }
    NSString *kind = copy[@"kind"];
    NSArray *selection = [document selection];

    if ([kind isEqualToString:@"views"]) {
        // Into the selected container, or the content view of the window in front.
        NSView *superview = nil;
        if ([selection count] == 1 && [selection[0] isKindOfClass:[NSView class]] &&
            [document contentContainerOfView:selection[0]] && ![selection[0] isKindOfClass:[NSControl class]]) {
            superview = selection[0];
        }
        if (!superview && [selection count] && [selection[0] isKindOfClass:[NSView class]] &&
            [selection[0] superview]) {
            superview = [selection[0] superview];   // next to the original
        }
        if (!superview) {
            // A selected window first: the order of the windows can be late.
            NSWindow *target = [selection count] == 1 && [selection[0] isKindOfClass:[NSWindow class]]
                                   ? selection[0] : nil;
            if (!target) for (NSWindow *w in [NSApp orderedWindows]) {
                if ([[document windows] indexOfObjectIdenticalTo:w] != NSNotFound && [w isVisible]) {
                    target = w;
                    break;
                }
            }
            if (!target) {
                NSBeep();
                return;
            }
            superview = [target contentView];
        }
        for (NSView *view in objects) {
            NSRect f = [view frame];
            // Beside the original, but always where it can be seen.
            NSRect b = [superview bounds];
            CGFloat x = MIN(f.origin.x + 10, NSMaxX(b) - f.size.width);
            CGFloat y = MIN(f.origin.y - 10, NSMaxY(b) - f.size.height);
            [view setFrameOrigin:NSMakePoint(MAX(x, NSMinX(b)), MAX(y, NSMinY(b)))];
            [document addView:view toSuperview:superview];
        }
        [document setSelection:objects];
    } else if ([kind isEqualToString:@"menuItems"]) {
        NSMenu *menu = nil;
        NSInteger index = 0;
        if ([selection count] && [[selection lastObject] isKindOfClass:[NSMenuItem class]]) {
            NSMenuItem *after = [selection lastObject];
            menu = [after menu];
            index = [menu indexOfItem:after] + 1;
        } else if ([selection count] == 1 && [selection[0] isKindOfClass:[NSMenu class]]) {
            menu = selection[0];
            index = [menu numberOfItems];
        } else {
            menu = [document mainMenu];
            index = [menu numberOfItems];
        }
        if (!menu) {
            NSBeep();
            return;
        }
        for (NSMenuItem *item in objects) [document insertItem:item inMenu:menu atIndex:index++];
        [document setSelection:objects];
    } else {
        for (id object in objects) {
            if ([object isKindOfClass:[NSWindow class]]) {
                NSRect f = [object frame];
                [object setFrameOrigin:NSMakePoint(f.origin.x + 20, f.origin.y - 20)];
            }
            [document addTopLevelObject:object];
            if ([object isKindOfClass:[NSWindow class]]) [document showWindow:object];
        }
        [document setSelection:objects];
    }
}

#pragma mark - Layout

- (void)_alignWith:(NSRect (^)(NSRect anchor, NSRect rect))block {
    NSArray<NSView *> *views = [self _selectedViews];
    if ([views count] < 2) {
        NSBeep();
        return;
    }
    NSRect anchor = DSWindowRect(views[0]);
    for (NSUInteger i = 1; i < [views count]; i++) {
        DSSetWindowRect(views[i], block(anchor, DSWindowRect(views[i])));
    }
    [self _viewsChanged:views];
}

#pragma mark - Font

// What shows the text of a view: the view itself (controls, text), the
// document view of a scroll view (a text or a table), a box for its title.
static id DSFontTarget(id object) {
    if ([object isKindOfClass:[NSScrollView class]]) object = [object documentView];
    if ([object isKindOfClass:[NSBox class]] || [object respondsToSelector:@selector(setFont:)]) {
        return object;
    }
    return nil;
}

NSFont *DSFontOfObject(id object) {
    id target = DSFontTarget(object);
    if ([target isKindOfClass:[NSBox class]]) return [target titleFont];
    if ([target isKindOfClass:[NSTextView class]]) {
        NSTextStorage *text = [target textStorage];
        if ([text length]) return [text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    }
    return [target respondsToSelector:@selector(font)] ? [target font] : nil;
}

static NSFont *gCopiedFont;

- (NSFont *)_selectionFont {
    for (id object in [[self _document] selection]) {
        NSFont *font = DSFontTarget(object) ? DSFontOfObject(object) : nil;
        if (font) return font;
    }
    return nil;
}

- (void)_convertFonts:(NSFont * (^)(NSFont *old))convert {
    DSDocument *document = [self _document];
    BOOL changed = NO;
    for (id object in [document selection]) {
        id target = DSFontTarget(object);
        NSFont *old = DSFontOfObject(object) ?: [NSFont systemFontOfSize:12];
        if (!target) continue;
        NSFont *font = convert(old);
        if (!font || [font isEqual:old]) continue;
        if ([target isKindOfClass:[NSBox class]]) {
            [target setTitleFont:font];
        } else if ([target isKindOfClass:[NSTextView class]]) {
            NSTextStorage *text = [target textStorage];
            [text addAttribute:NSFontAttributeName value:font range:NSMakeRange(0, [text length])];
            [target setFont:font];
        } else {
            [target setFont:font];
            if ([target isKindOfClass:[NSMatrix class]]) {
                for (NSCell *cell in [target cells]) [cell setFont:font];
            }
        }
        [document objectDidChange:object];
        changed = YES;
    }
    if (!changed) {
        NSBeep();
        return;
    }
    [[NSFontManager sharedFontManager] setSelectedFont:[self _selectionFont] isMultiple:NO];
}

// The Font panel's Set: the font of every object selected becomes the one the
// panel makes of it, as in Interface Builder.
- (void)changeFont:(id)sender {
    NSFontManager *fonts = [sender isKindOfClass:[NSFontManager class]] ? sender
                                                                       : [NSFontManager sharedFontManager];
    [self _convertFonts:^NSFont *(NSFont *old) { return [fonts convertFont:old]; }];
}

// All get the trait, or lose it if the first one has it.
- (void)_toggleTrait:(NSFontTraitMask)trait {
    NSFontManager *fonts = [NSFontManager sharedFontManager];
    NSFont *first = [self _selectionFont];
    BOOL has = first && ([fonts traitsOfFont:first] & trait) != 0;
    [self _convertFonts:^NSFont *(NSFont *old) {
        return has ? [fonts convertFont:old toNotHaveTrait:trait]
                   : [fonts convertFont:old toHaveTrait:trait];
    }];
}

- (void)makeSelectionBold:(id)sender { [self _toggleTrait:NSBoldFontMask]; }
- (void)makeSelectionItalic:(id)sender { [self _toggleTrait:NSItalicFontMask]; }

- (void)copySelectionFont:(id)sender {
    NSFont *font = [self _selectionFont];
    if (font) gCopiedFont = font;
    else NSBeep();
}

- (void)pasteSelectionFont:(id)sender {
    [self _convertFonts:^NSFont *(NSFont *old) { return gCopiedFont; }];
}

#pragma mark - Text

// What has a text to align in the selection: cells and text views.
- (NSArray *)_textCells {
    NSMutableArray *cells = [NSMutableArray array];
    for (id object in [[self _document] selection]) {
        if ([object isKindOfClass:[NSTableColumn class]]) {
            [cells addObject:[object headerCell]];
        } else if ([object isKindOfClass:[NSMatrix class]]) {
            [cells addObjectsFromArray:[object cells]];
        } else if ([object isKindOfClass:[NSTextField class]] || [object isKindOfClass:[NSButton class]]) {
            [cells addObject:[object cell]];
        } else if ([object isKindOfClass:[NSCell class]]) {
            [cells addObject:object];
        } else if ([object isKindOfClass:[NSScrollView class]] &&
                   [[object documentView] isKindOfClass:[NSText class]]) {
            [cells addObject:[object documentView]];
        }
    }
    return cells;
}

- (void)_alignText:(NSTextAlignment)alignment {
    NSArray *cells = [self _textCells];
    if (![cells count]) {
        NSBeep();
        return;
    }
    for (id cell in cells) [cell setAlignment:alignment];
    for (id object in [[self _document] selection]) [[self _document] objectDidChange:object];
}

- (void)alignTextLeft:(id)sender { [self _alignText:NSLeftTextAlignment]; }
- (void)alignTextCenter:(id)sender { [self _alignText:NSCenterTextAlignment]; }
- (void)alignTextRight:(id)sender { [self _alignText:NSRightTextAlignment]; }

#pragma mark - Align

- (void)alignLeftEdges:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) { r.origin.x = NSMinX(a); return r; }];
}

- (void)alignRightEdges:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) { r.origin.x = NSMaxX(a) - r.size.width; return r; }];
}

- (void)alignTopEdges:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) { r.origin.y = NSMaxY(a) - r.size.height; return r; }];
}

- (void)alignBottomEdges:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) { r.origin.y = NSMinY(a); return r; }];
}

- (void)alignVerticalCenters:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) { r.origin.x = NSMidX(a) - r.size.width / 2; return r; }];
}

- (void)alignHorizontalCenters:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) { r.origin.y = NSMidY(a) - r.size.height / 2; return r; }];
}

- (void)makeSameSize:(id)sender {
    [self _alignWith:^NSRect(NSRect a, NSRect r) {
        r.origin.y = NSMaxY(r) - a.size.height;     // keep the top edge
        r.size = a.size;
        return r;
    }];
}

- (void)sizeSelectionToFit:(id)sender {
    NSArray<NSView *> *views = [self _selectedViews];
    if (![views count]) {
        NSBeep();
        return;
    }
    for (NSView *view in views) {
        if ([view respondsToSelector:@selector(sizeToFit)]) {
            [[view superview] setNeedsDisplayInRect:[view frame]];
            [(id)view sizeToFit];
        }
    }
    [self _viewsChanged:views];
}

#pragma mark - Grid

- (void)toggleGrid:(id)sender {
    [DSGrid setOn:![DSGrid isOn]];
    [self updateGridItems];
}

- (void)showGrid:(id)sender {
    [DSGrid setVisible:![DSGrid isVisible]];
    [self updateGridItems];
}

- (void)toggleGuides:(id)sender {
    [DSGuides setOn:![DSGuides isOn]];
    [self updateGridItems];
}

- (void)alignSelectionToGrid:(id)sender {
    NSArray<NSView *> *views = [self _selectedViews];
    for (NSView *view in views) {
        // From the corner of the window's content, where the grid starts.
        NSView *content = [[view window] contentView];
        NSRect rect = [content convertRect:[view frame] fromView:[view superview]];
        NSSize offset = [DSGrid offsetForRect:rect];
        rect = NSOffsetRect(rect, offset.width, offset.height);
        DSSetWindowRect(view, [content convertRect:rect toView:nil]);
    }
    if ([views count]) [self _viewsChanged:views];
    else NSBeep();
}

// The part of the views that goes on the line is the one of the Alignment panel.
- (void)makeRow:(id)sender {
    DSGridReference reference = [DSGrid reference];
    if (reference == DSGridLeftBottom) [self alignBottomEdges:sender];
    else if (reference == DSGridCenters) [self alignHorizontalCenters:sender];
    else [self alignTopEdges:sender];
}

- (void)makeColumn:(id)sender {
    DSGridReference reference = [DSGrid reference];
    if (reference == DSGridLeftBottom) [self alignLeftEdges:sender];
    else if (reference == DSGridCenters) [self alignVerticalCenters:sender];
    else [self alignRightEdges:sender];
}

- (void)showAlignmentPanel:(id)sender {
    [DSGrid showPanel];
}

#pragma mark - Order and groups

- (void)_restack:(BOOL)front {
    DSDocument *document = [self _document];
    NSArray<NSView *> *views = [self _selectedViews];
    if (![views count]) {
        NSBeep();
        return;
    }
    // From back to front, or the other way to send them back, so that they
    // stay one over the other as they were.
    NSArray<NSView *> *order = [views sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
        if ([a superview] != [b superview]) return NSOrderedSame;
        NSArray *siblings = [[a superview] subviews];
        NSUInteger ia = [siblings indexOfObjectIdenticalTo:a], ib = [siblings indexOfObjectIdenticalTo:b];
        return (ia < ib) == front ? NSOrderedAscending : NSOrderedDescending;
    }];
    for (NSView *view in order) {
        NSView *container = [view superview];
        DSEditorOverlay *overlay = [document overlayForWindow:[view window]];
        [view removeFromSuperview];
        if (front) {
            if ([overlay superview] == container) {
                [container addSubview:view positioned:NSWindowBelow relativeTo:overlay];
            } else {
                [container addSubview:view];
            }
        } else {
            [container addSubview:view positioned:NSWindowBelow relativeTo:nil];
        }
    }
    [document setSelection:views];
    [self _viewsChanged:views];
}

- (void)bringToFront:(id)sender { [self _restack:YES]; }
- (void)sendToBack:(id)sender { [self _restack:NO]; }

- (void)groupInBox:(id)sender {
    DSDocument *document = [self _document];
    NSArray<NSView *> *views = [self _selectedViews];
    if (![views count]) {
        NSBeep();
        return;
    }
    NSView *container = [views[0] superview];
    for (NSView *view in views) {
        if ([view superview] != container) {
            NSBeep();
            return;
        }
    }
    NSRect bounds = [views[0] frame];
    for (NSView *view in views) bounds = NSUnionRect(bounds, [view frame]);

    NSBox *box = [[NSBox alloc] initWithFrame:bounds];
    [box setTitle:@"Box"];
    [box setFrameFromContentFrame:NSInsetRect(bounds, -6, -6)];
    // addView: wants the view that owns `container` (a box, a tab view or the plain container).
    NSView *owner = container;
    if ([[container superview] isKindOfClass:[NSBox class]] &&
        [(NSBox *)[container superview] contentView] == container) {
        owner = [container superview];
    }
    [document addView:box toSuperview:owner];
    NSView *content = [box contentView];
    for (NSView *view in views) {
        NSRect f = [container convertRect:[view frame] toView:content];
        [view removeFromSuperview];
        [content addSubview:view];
        [view setFrame:f];
    }
    [document setSelection:@[ box ]];
    [document objectDidChange:box];
}

// The scroll view shows all of them where they were; making it smaller then
// leaves something to scroll.
- (void)groupInScrollView:(id)sender {
    DSDocument *document = [self _document];
    NSArray<NSView *> *views = [self _selectedViews];
    NSView *container = [[views firstObject] superview];
    for (NSView *view in views) {
        if ([view superview] != container) container = nil;
    }
    if (!container) {
        NSBeep();
        return;
    }
    NSRect bounds = [views[0] frame];
    for (NSView *view in views) bounds = NSUnionRect(bounds, [view frame]);
    bounds = NSInsetRect(bounds, -4, -4);

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:bounds];
    [scroll setBorderType:NSBezelBorder];
    [scroll setHasVerticalScroller:YES];
    [scroll setHasHorizontalScroller:YES];
    [scroll setFrameSize:[NSScrollView frameSizeForContentSize:bounds.size hasHorizontalScroller:YES
                                           hasVerticalScroller:YES borderType:NSBezelBorder]];
    NSView *group = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(bounds), NSHeight(bounds))];
    [scroll setDocumentView:group];

    NSView *owner = container;
    if ([[container superview] isKindOfClass:[NSBox class]] &&
        [(NSBox *)[container superview] contentView] == container) {
        owner = [container superview];
    }
    for (NSView *view in views) {
        NSRect f = [view frame];
        [view removeFromSuperview];
        [group addSubview:view];
        [view setFrame:NSOffsetRect(f, -NSMinX(bounds), -NSMinY(bounds))];
    }
    [document addView:scroll toSuperview:owner];
    // The scrollers take their room at the left and the bottom.
    NSRect inside = [[scroll contentView] convertRect:[[scroll contentView] bounds] toView:container];
    NSPoint origin = [scroll frame].origin;
    [scroll setFrameOrigin:NSMakePoint(origin.x + NSMinX(bounds) - NSMinX(inside),
                                       origin.y + NSMinY(bounds) - NSMinY(inside))];
    [document setSelection:@[ scroll ]];
    [document objectDidChange:scroll];
}

// Puts the selected views, side by side or one above the other as they lie,
// into a split view (Interface Builder had no split view in its palettes).
- (void)groupInSplitView:(id)sender {
    DSDocument *document = [self _document];
    NSArray<NSView *> *views = [self _selectedViews];
    if ([views count] < 2) {
        NSBeep();
        return;
    }
    NSView *container = [views[0] superview];
    for (NSView *view in views) {
        if ([view superview] != container) {
            NSBeep();
            return;
        }
    }
    NSRect bounds = [views[0] frame];
    CGFloat minX = NSMidX(bounds), maxX = minX, minY = NSMidY(bounds), maxY = minY;
    for (NSView *view in views) {
        NSRect f = [view frame];
        bounds = NSUnionRect(bounds, f);
        minX = MIN(minX, NSMidX(f)); maxX = MAX(maxX, NSMidX(f));
        minY = MIN(minY, NSMidY(f)); maxY = MAX(maxY, NSMidY(f));
    }
    BOOL vertical = (maxX - minX) >= (maxY - minY);
    BOOL flipped = [container isFlipped];
    // Panes go left to right, or top to bottom.
    NSArray *panes = [views sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
        CGFloat ka = vertical ? NSMinX([a frame]) : (flipped ? NSMinY([a frame]) : -NSMaxY([a frame]));
        CGFloat kb = vertical ? NSMinX([b frame]) : (flipped ? NSMinY([b frame]) : -NSMaxY([b frame]));
        return ka < kb ? NSOrderedAscending : (ka > kb ? NSOrderedDescending : NSOrderedSame);
    }];

    NSSplitView *split = [[NSSplitView alloc] initWithFrame:bounds];
    [split setVertical:vertical];
    NSView *owner = container;
    if ([[container superview] isKindOfClass:[NSBox class]] &&
        [(NSBox *)[container superview] contentView] == container) {
        owner = [container superview];
    }
    for (NSView *view in panes) {
        NSRect f = [view frame];
        [view removeFromSuperview];
        // adjustSubviews shares the split view among the panes in proportion
        // to these sizes.
        [view setFrame:vertical ? NSMakeRect(0, 0, NSWidth(f), NSHeight(bounds))
                                : NSMakeRect(0, 0, NSWidth(bounds), NSHeight(f))];
        [split addSubview:view];
    }
    [split adjustSubviews];
    [document addView:split toSuperview:owner];
    [document setSelection:@[ split ]];
    [document objectDidChange:split];
}

- (void)ungroup:(id)sender {
    DSDocument *document = [self _document];
    NSArray *selection = [document selection];
    id group = [selection count] == 1 ? selection[0] : nil;
    NSView *inner = nil;
    if ([group isKindOfClass:[NSBox class]] && [group boxType] != NSBoxSeparator) {
        inner = [group contentView];
    } else if ([group isKindOfClass:[NSSplitView class]]) {
        inner = group;
    } else if ([group isKindOfClass:[NSScrollView class]]) {
        inner = [document contentContainerOfView:group];
    }
    if (!inner) {
        NSBeep();
        return;
    }
    NSView *container = [group superview];
    DSEditorOverlay *overlay = [document overlayForWindow:[group window]];
    NSMutableArray *moved = [NSMutableArray array];
    for (NSView *view in [[inner subviews] copy]) {
        if ([view isKindOfClass:[DSEditorOverlay class]]) continue;
        NSRect f = [inner convertRect:[view frame] toView:container];
        [view removeFromSuperview];
        if ([overlay superview] == container) {
            [container addSubview:view positioned:NSWindowBelow relativeTo:overlay];
        } else {
            [container addSubview:view];
        }
        [view setFrame:f];
        [moved addObject:view];
    }
    [document removeObjects:@[ group ]];
    [document setSelection:moved];
    [self _viewsChanged:moved];
}

#pragma mark - Classes

- (void)newSubclass:(id)sender {
    DSDocument *document = [self _document];
    if (!document) return;
    NSString *superclass = [self _selectedClassName] ?: @"NSObject";
    if ([superclass isEqualToString:@"FirstResponder"]) superclass = @"NSObject";
    NSString *base = [NSString stringWithFormat:@"My%@",
                      [superclass hasPrefix:@"NS"] ? [superclass substringFromIndex:2] : superclass];
    NSString *name = base;
    for (int n = 1; document.classes[name] || NSClassFromString(name); n++) {
        name = [NSString stringWithFormat:@"%@%d", base, n];
    }
    [DSClassInfo defineClass:name superclass:superclass document:document];
    [document classesDidChange];
    [self _selectClass:name];
    [[DSInspectorController sharedController] showPane:DSInspectorAttributes];
}

- (void)instantiateClass:(id)sender {
    DSDocument *document = [self _document];
    NSString *name = [self _selectedClassName];
    if (!name || [name isEqualToString:@"FirstResponder"] ||
        [DSClassInfo isClass:name kindOf:@"NSView" document:document] ||
        [DSClassInfo isClass:name kindOf:@"NSWindow" document:document]) {
        NSBeep();
        return;
    }
    DSObjectProxy *proxy = [[DSObjectProxy alloc] initWithClassName:name];
    [document addTopLevelObject:proxy];
    [document setSelection:@[ proxy ]];
    [[self _documentWindowController] showInstances];
}

- (void)readClassFile:(id)sender {
    DSDocument *document = [self _document];
    if (!document) return;
    NXTOpenPanel *panel = [NXTOpenPanel openPanel];
    [panel setTitle:@"Read Class File"];
    [panel setAllowsMultipleSelection:YES];
    if ([panel runModalForTypes:@[ @"h" ]] != NSOKButton) return;
    NSString *last = nil;
    for (NSString *path in [panel filenames]) {
        NSString *source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL]
            ?: [NSString stringWithContentsOfFile:path encoding:NSISOLatin1StringEncoding error:NULL];
        NSArray *names = [DSClassInfo defineClassesFromHeader:source ?: @"" document:document];
        if (![names count]) {
            NXTRunAlertPanel(@"Read File", @"No class interface was found in %@.", @"OK", nil, nil,
                            [path lastPathComponent]);
        }
        last = [names lastObject] ?: last;
    }
    [document classesDidChange];
    if (last) [self _selectClass:last];
}

- (void)createClassFiles:(id)sender {
    DSDocument *document = [self _document];
    NSString *name = [self _selectedClassName];
    if (!name || ![DSClassInfo isCustomClass:name document:document]) {
        NSBeep();
        return;
    }
    NXTOpenPanel *panel = [NXTOpenPanel openPanel];
    [panel setTitle:[NSString stringWithFormat:@"Create %@.h and %@.m in", name, name]];
    [panel setCanChooseFiles:NO];
    [panel setCanChooseDirectories:YES];
    NSString *start = [[document fileURL] path] ? [[[document fileURL] path] stringByDeletingLastPathComponent]
                                                : NSHomeDirectory();
    if ([panel runModalForDirectory:start file:nil types:nil] != NSOKButton) return;
    NSString *directory = [[panel filenames] firstObject];
    NSString *header = [directory stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"h"]];
    NSString *source = [directory stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"m"]];
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:header] || [fm fileExistsAtPath:source]) {
        if (NXTRunAlertPanel(@"Create Files", @"%@.h or %@.m already exists in %@. Replace them?",
                            @"Replace", @"Cancel", nil, name, name, directory) != NSAlertDefaultReturn) {
            return;
        }
    }
    NSError *error = nil;
    BOOL ok = [[DSClassInfo headerForClass:name document:document]
                  writeToFile:header atomically:YES encoding:NSUTF8StringEncoding error:&error] &&
              [[DSClassInfo implementationForClass:name document:document]
                  writeToFile:source atomically:YES encoding:NSUTF8StringEncoding error:&error];
    if (!ok) NXTRunAlertPanel(@"Create Files", @"%@", @"OK", nil, nil, [error localizedDescription]);
}

- (void)removeSelectedClass:(id)sender {
    DSDocument *document = [self _document];
    NSArray *selection = [document selection];
    if ([selection count] != 1 || ![selection[0] isKindOfClass:[DSClassRef class]]) {
        NSBeep();
        return;
    }
    NSString *name = ((DSClassRef *)selection[0]).name;
    if (![document removeClass:name]) {
        NXTRunAlertPanel(@"Remove Class",
                        @"%@ cannot be removed: it is not a custom class, or an object or "
                        @"another class uses it.", @"OK", nil, nil, name);
        return;
    }
    [document setSelection:@[]];
}

#pragma mark - Images and sounds

- (void)_addResourcesOfTypes:(NSArray *)types title:(NSString *)title {
    DSDocument *document = [self _document];
    if (!document) return;
    NXTOpenPanel *panel = [NXTOpenPanel openPanel];
    [panel setTitle:title];
    [panel setAllowsMultipleSelection:YES];
    if ([panel runModalForTypes:types] != NSOKButton) return;
    for (NSString *path in [panel filenames]) {
        if (![document addResourceAtPath:path]) NSBeep();
    }
}

- (void)addImage:(id)sender {
    [self _addResourcesOfTypes:@[ @"tiff", @"tif", @"png", @"jpg", @"jpeg", @"gif", @"eps" ]
                         title:@"Add Image"];
}

- (void)addSound:(id)sender {
    [self _addResourcesOfTypes:@[ @"snd", @"au", @"wav", @"aiff", @"aif" ] title:@"Add Sound"];
}

#pragma mark - New documents

// A new document with File's Owner (an NSObject), First Responder and, if
// given, a panel.
- (void)_newDocumentWithPanel:(NSPanel *)panel name:(NSString *)name {
    NSDocumentController *dc = [NSDocumentController sharedDocumentController];
    NSError *error = nil;
    DSDocument *document = [dc makeUntitledDocumentOfType:@"GSGormFileType" error:&error];
    if (!document) {
        if (error) [NSApp presentError:error];
        return;
    }
    NSMutableArray *objects = [NSMutableArray array];
    for (id object in [document topLevelObjects]) {
        if (object != document.owner && object != document.firstResponder) [objects addObject:object];
    }
    [document removeObjects:objects];
    [[document connections] removeAllObjects];
    document.owner.className = @"NSObject";
    if (panel) {
        [document addTopLevelObject:panel];
        [document setName:name forObject:panel];
    }
    [document updateChangeCount:NSChangeCleared];
    [dc addDocument:document];
    [document makeWindowControllers];
    [document showWindows];
    if (panel) {
        [document showWindow:panel];
        [document setSelection:@[ panel ]];
    }
}

- (void)newEmptyDocument:(id)sender { [self _newDocumentWithPanel:nil name:nil]; }

// The two templates below are laid out as those of Interface Builder 4.2;
// `y` is the distance from the top of the panel.
static NSPanel *DSTemplatePanel(NSSize size) {
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    NSPanel *panel = [[NSPanel alloc]
        initWithContentRect:NSMakeRect(NSMinX(screen) + 300, NSMaxY(screen) - 130 - size.height,
                                       size.width, size.height)
                  styleMask:NSTitledWindowMask | NSClosableWindowMask
                    backing:NSBackingStoreBuffered defer:NO];
    [panel setReleasedWhenClosed:NO];
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, 48, 48)];
    [icon setImageFrameStyle:NSImageFrameNone];
    [icon setEditable:NO];
    // Kept by name: the application shows its own icon.
    [icon setImage:[NSImage imageNamed:@"NSApplicationIcon"]];
    [[panel contentView] addSubview:icon];
    return panel;
}

static NSTextField *DSTemplateText(NSPanel *panel, NSString *text, CGFloat size, NSRect frame, CGFloat y) {
    NSTextField *field = [[NSTextField alloc] initWithFrame:frame];
    [field setStringValue:text];
    [field setFont:[NSFont systemFontOfSize:size]];
    [field setEditable:NO];
    [field setSelectable:NO];
    [field setBezeled:NO];
    [field setDrawsBackground:NO];
    NSView *content = [panel contentView];
    [field setFrameOrigin:NSMakePoint(NSMinX(frame), NSHeight([content bounds]) - y - NSHeight(frame))];
    [content addSubview:field];
    return field;
}

static void DSTemplateLine(NSPanel *panel, CGFloat y) {
    NSRect bounds = [[panel contentView] bounds];
    NSBox *line = [[NSBox alloc] initWithFrame:
        NSMakeRect(0, NSHeight(bounds) - y - 2, NSWidth(bounds), 2)];
    [line setBoxType:NSBoxSeparator];
    [line setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [[panel contentView] addSubview:line];
}

- (void)newInfoPanel:(id)sender {
    NSPanel *panel = DSTemplatePanel(NSMakeSize(354, 131));
    [panel setTitle:@"Info"];
    [[[[panel contentView] subviews] lastObject] setFrameOrigin:NSMakePoint(19, 131 - 21 - 48)];
    [DSTemplateText(panel, @"My Application", 18, NSMakeRect(72, 0, 260, 24), 22)
        setAlignment:NSCenterTextAlignment];
    [DSTemplateText(panel, @"by ...", 14, NSMakeRect(72, 0, 260, 20), 52)
        setAlignment:NSCenterTextAlignment];
    DSTemplateLine(panel, 102);
    [DSTemplateText(panel, @"Version xxx", 10, NSMakeRect(3, 0, 68, 16), 109)
        setTextColor:[NSColor darkGrayColor]];
    NSTextField *copyright = DSTemplateText(panel, @"Copyright 20xx, Great Software, Inc.  All Rights Reserved.",
                                            10, NSMakeRect(71, 0, 280, 16), 109);
    [copyright setTextColor:[NSColor darkGrayColor]];
    [copyright setAlignment:NSRightTextAlignment];
    [self _newDocumentWithPanel:panel name:@"Info"];
}

- (void)newAttentionPanel:(id)sender {
    NSPanel *panel = DSTemplatePanel(NSMakeSize(376, 266));
    [panel setTitle:@""];
    [[[[panel contentView] subviews] lastObject] setFrameOrigin:NSMakePoint(10, 266 - 9 - 48)];
    DSTemplateText(panel, @"Label", 18, NSMakeRect(62, 0, 300, 24), 20);
    DSTemplateLine(panel, 65);
    [self _newDocumentWithPanel:panel name:@"Modal Panel"];
}

#pragma mark - Palettes

- (BOOL)loadPaletteAtPath:(NSString *)path {
    Class provider = [[NSBundle bundleWithPath:path] principalClass];
    if (!provider || ![DSPaletteItems registerPaletteClass:provider]) {
        NXTRunAlertPanel(@"Load Palette",
                        @"%@ is not a Designer palette: its principal class must implement "
                        @"the DSPaletteProvider class methods.", @"OK", nil, nil,
                        [path lastPathComponent]);
        return NO;
    }
    [[DSPaletteController sharedController] reloadPalettes];
    [[DSPaletteController sharedController] showPanel:nil];
    return YES;
}

- (void)loadPalette:(id)sender {
    NXTOpenPanel *panel = [NXTOpenPanel openPanel];
    [panel setTitle:@"Load Palette"];
    [panel setCanChooseDirectories:YES];
    if ([panel runModalForTypes:@[ @"palette", @"bundle" ]] != NSOKButton) return;
    for (NSString *path in [panel filenames]) [self loadPaletteAtPath:path];
}

#pragma mark - Validation

- (BOOL)validateCommand:(NSMenuItem *)item {
    SEL action = [item action];
    DSDocument *document = [self _document];
    NSArray *selection = [document selection];
    NSUInteger views = [[self _selectedViews] count];

    if (sel_isEqual(action, @selector(undo:))) return [[document undoManager] canUndo];
    if (sel_isEqual(action, @selector(redo:))) return [[document undoManager] canRedo];
    if (sel_isEqual(action, @selector(paste:))) {
        return document && [[NSPasteboard generalPasteboard] dataForType:DSObjectsPboardType] != nil;
    }
    if (sel_isEqual(action, @selector(copy:)) || sel_isEqual(action, @selector(cut:)) || sel_isEqual(action, @selector(duplicate:))) {
        return [selection count] > 0 && ![selection[0] isKindOfClass:[DSClassRef class]] &&
               ![DSDocument isPart:selection[0]] &&
               ![selection[0] isKindOfClass:[DSResourceRef class]] &&
               ![selection[0] isKindOfClass:[DSPlaceholder class]];
    }
    if (sel_isEqual(action, @selector(delete:))) return [selection count] > 0;
    if (sel_isEqual(action, @selector(selectAll:))) return document != nil;
    if (sel_isEqual(action, @selector(alignLeftEdges:)) || sel_isEqual(action, @selector(alignRightEdges:)) ||
        sel_isEqual(action, @selector(alignTopEdges:)) || sel_isEqual(action, @selector(alignBottomEdges:)) ||
        sel_isEqual(action, @selector(alignVerticalCenters:)) || sel_isEqual(action, @selector(alignHorizontalCenters:)) ||
        sel_isEqual(action, @selector(makeSameSize:)) || sel_isEqual(action, @selector(makeRow:)) ||
        sel_isEqual(action, @selector(makeColumn:))) {
        return views >= 2;
    }
    if (sel_isEqual(action, @selector(sizeSelectionToFit:)) || sel_isEqual(action, @selector(bringToFront:)) ||
        sel_isEqual(action, @selector(sendToBack:)) || sel_isEqual(action, @selector(groupInBox:)) ||
        sel_isEqual(action, @selector(groupInScrollView:)) || sel_isEqual(action, @selector(alignSelectionToGrid:))) {
        return views >= 1;
    }
    if (sel_isEqual(action, @selector(makeSelectionBold:)) || sel_isEqual(action, @selector(makeSelectionItalic:)) ||
        sel_isEqual(action, @selector(copySelectionFont:))) {
        return [self _selectionFont] != nil;
    }
    if (sel_isEqual(action, @selector(pasteSelectionFont:))) return gCopiedFont && [self _selectionFont] != nil;
    if (sel_isEqual(action, @selector(alignTextLeft:)) || sel_isEqual(action, @selector(alignTextCenter:)) ||
        sel_isEqual(action, @selector(alignTextRight:))) {
        return [[self _textCells] count] > 0;
    }
    if (sel_isEqual(action, @selector(groupInSplitView:))) return views >= 2;
    if (sel_isEqual(action, @selector(ungroup:))) {
        return [selection count] == 1 && ([selection[0] isKindOfClass:[NSBox class]] ||
                                         [selection[0] isKindOfClass:[NSSplitView class]] ||
                                         ([selection[0] isKindOfClass:[NSScrollView class]] &&
                                          [document contentContainerOfView:selection[0]]));
    }
    if (sel_isEqual(action, @selector(newSubclass:)) || sel_isEqual(action, @selector(readClassFile:)) ||
        sel_isEqual(action, @selector(addImage:)) || sel_isEqual(action, @selector(addSound:))) {
        return document != nil;
    }
    if (sel_isEqual(action, @selector(instantiateClass:)) || sel_isEqual(action, @selector(createClassFiles:)) ||
        sel_isEqual(action, @selector(removeSelectedClass:))) {
        return [selection count] == 1 && [selection[0] isKindOfClass:[DSClassRef class]];
    }
    return YES;
}

@end

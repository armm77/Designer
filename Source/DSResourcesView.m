/*
   Project: Designer
   Module:  DSResourcesView

   Copyright (C) 2020-2026 Andres Morales

   The Sounds and Images views of the document window, as Interface
   Builder 4.2 shows them: on grey, the system's sounds or images first
   (with their names in grey; they cannot be removed), then those kept in
   the document. Images and sounds are used by name (a button's image or
   sound), so both kinds can be chosen.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSResourcesView.h"
#import "DSDocument.h"
#import "DSIcons.h"
#import <DesktopKit/NXTHelpPanel.h>

// As Interface Builder 4.2 (and the Instances view): 100 across, 74 down.
static const CGFloat kCellWidth = 100.0;
static const CGFloat kCellHeight = 74.0;
static const CGFloat kIconSide = 48.0;

@implementation DSResourceRef

- (BOOL)isEqual:(id)other {
    if (![other isKindOfClass:[DSResourceRef class]]) return NO;
    DSResourceRef *ref = other;
    return ref.sound == _sound && ref.system == _system && [ref.name isEqualToString:_name];
}

- (NSUInteger)hash {
    return [_name hash] ^ (_sound ? 1 : 0);
}

- (NSImage *)image {
    return _sound ? nil : [NSImage imageNamed:_name];
}

- (NSSound *)soundInDocument:(DSDocument *)document {
    if (!_sound) return nil;
    if (_path) return [[NSSound alloc] initWithContentsOfFile:_path byReference:YES];
    NSData *data = _file ? document.resources[_file] : nil;
    return data ? [[NSSound alloc] initWithData:data] : [NSSound soundNamed:_name];
}

- (NSData *)dataInDocument:(DSDocument *)document {
    if (_path) return [NSData dataWithContentsOfFile:_path];
    return _file ? document.resources[_file] : nil;
}

@end

// The system sounds: those of DesktopKit (Basso, Bonk, Frog...).
static NSArray<DSResourceRef *> *DSSystemSounds(void) {
    static NSArray *sounds;
    if (!sounds) {
        NSMutableArray *items = [NSMutableArray array];
        NSBundle *kit = [NSBundle bundleForClass:[NXTHelpPanel class]];
        NSString *dir = [[kit resourcePath] stringByAppendingPathComponent:@"Sounds"];
        NSArray *files = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL]
                             sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
        for (NSString *file in files) {
            if (![DSDocument isSoundFile:file]) continue;
            DSResourceRef *item = [DSResourceRef new];
            item.name = [file stringByDeletingPathExtension];
            item.path = [dir stringByAppendingPathComponent:file];
            item.system = YES;
            item.sound = YES;
            [items addObject:item];
        }
        sounds = items;
    }
    return sounds;
}

// The system images a control can use by name.
static NSArray<DSResourceRef *> *DSSystemImages(void) {
    static NSArray *images;
    if (!images) {
        NSMutableArray *items = [NSMutableArray array];
        for (NSString *name in @[ @"NSSwitch", @"NSHighlightedSwitch", @"NSRadioButton",
                                  @"NSHighlightedRadioButton", @"NSMenuArrow", @"NSMenuCheckmark",
                                  @"NSComboArrow", @"NSCaution", @"NSFolder" ]) {
            if (![NSImage imageNamed:name]) continue;
            DSResourceRef *item = [DSResourceRef new];
            item.name = name;
            item.system = YES;
            [items addObject:item];
        }
        images = items;
    }
    return images;
}

static NSString *DSFit(NSString *text, NSDictionary *attrs, CGFloat width) {
    if ([text sizeWithAttributes:attrs].width <= width) return text;
    for (NSUInteger n = [text length]; n > 1; n--) {
        NSString *cut = [[text substringToIndex:n - 1] stringByAppendingString:@"..."];
        if ([cut sizeWithAttributes:attrs].width <= width) return cut;
    }
    return text;
}

@implementation DSResourcesView {
    __weak DSDocument *_document;
    BOOL _sounds;
    NSArray<DSResourceRef *> *_items;
    DSResourceRef *_selected;
}

- (instancetype)initWithFrame:(NSRect)frame document:(DSDocument *)document sounds:(BOOL)sounds {
    if ((self = [super initWithFrame:frame])) {
        _document = document;
        _sounds = sounds;
        _items = @[];
        [self registerForDraggedTypes:@[ NSFilenamesPboardType ]];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_selectionChanged:)
                                                     name:DSSelectionDidChangeNotification
                                                   object:document];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// Another object selected in the document: the resource is no longer.
- (void)_selectionChanged:(NSNotification *)note {
    if (_selected && ![[_document selection] containsObject:_selected]) {
        _selected = nil;
        [self setNeedsDisplay:YES];
    }
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (NSUInteger)_columns {
    NSScrollView *scroll = [self enclosingScrollView];
    CGFloat width = scroll ? [scroll contentSize].width : [self bounds].size.width;
    return MAX(1, (NSUInteger)floor(width / kCellWidth));
}

- (void)reload {
    NSMutableArray *items = [NSMutableArray arrayWithArray:_sounds ? DSSystemSounds() : DSSystemImages()];
    NSMutableArray *own = [NSMutableArray array];
    for (NSString *file in _document.resources) {
        BOOL match = _sounds ? [DSDocument isSoundFile:file] : [DSDocument isImageFile:file];
        if (!match) continue;
        DSResourceRef *item = [DSResourceRef new];
        item.name = [file stringByDeletingPathExtension];
        item.file = file;
        item.sound = _sounds;
        [own addObject:item];
    }
    [own sortUsingComparator:^NSComparisonResult(DSResourceRef *a, DSResourceRef *b) {
        return [a.name caseInsensitiveCompare:b.name];
    }];
    [items addObjectsFromArray:own];
    NSString *selectedName = _selected.name;
    BOOL selectedSystem = _selected.system;
    _selected = nil;
    for (DSResourceRef *item in items) {
        if ([item.name isEqualToString:selectedName] && item.system == selectedSystem) _selected = item;
    }
    _items = items;

    NSScrollView *scroll = [self enclosingScrollView];
    NSSize visible = scroll ? [scroll contentSize] : [[self superview] bounds].size;
    NSUInteger rows = ([items count] + [self _columns] - 1) / [self _columns];
    [self setFrameSize:NSMakeSize(visible.width, MAX(visible.height, rows * kCellHeight + 6))];
    [self setNeedsDisplay:YES];
}

- (void)resizeWithOldSuperviewSize:(NSSize)oldSize {
    [super resizeWithOldSuperviewSize:oldSize];
    [self reload];
}

- (NSRect)_cellAtIndex:(NSUInteger)i {
    NSUInteger columns = [self _columns];
    return NSMakeRect((i % columns) * kCellWidth, 6 + (i / columns) * kCellHeight,
                      kCellWidth, kCellHeight);
}

- (NSImage *)_iconForItem:(DSResourceRef *)item {
    if (_sounds) return [DSIcons iconNamed:DSIconSound];
    return [NSImage imageNamed:item.name] ?: [DSIcons iconNamed:DSIconImage];
}

- (void)drawRect:(NSRect)dirty {
    [[NSColor colorWithCalibratedWhite:0.67 alpha:1] set];
    NSRectFill(dirty);
    NSDictionary *plain = @{ NSFontAttributeName : [NSFont systemFontOfSize:12] };
    NSDictionary *grey = @{ NSFontAttributeName : [NSFont systemFontOfSize:12],
                            NSForegroundColorAttributeName : [NSColor darkGrayColor] };
    NSImage *backing = [DSIcons artworkNamed:@"tvIcon_nib"];
    for (NSUInteger i = 0; i < [_items count]; i++) {
        DSResourceRef *item = _items[i];
        NSRect cell = [self _cellAtIndex:i];
        if (!NSIntersectsRect(cell, dirty)) continue;
        NSRect iconArea = NSMakeRect(NSMidX(cell) - kIconSide / 2, NSMinY(cell) + 2,
                                     kIconSide, kIconSide);
        if (item == _selected) {
            NSRect back = NSInsetRect(iconArea, -9, -2);
            if (backing) {
                [backing drawInRect:back fromRect:NSZeroRect operation:NSCompositeSourceOver
                           fraction:1.0 respectFlipped:YES hints:nil];
            } else {
                [[NSColor whiteColor] set];
                NSRectFill(back);
            }
        }
        // Small images at their size, larger ones scaled down into the icon area.
        NSImage *icon = [self _iconForItem:item];
        NSSize size = [icon size];
        CGFloat scale = MIN(1.0, MIN(kIconSide / MAX(size.width, 1), kIconSide / MAX(size.height, 1)));
        NSRect iconRect = NSMakeRect(NSMidX(iconArea) - size.width * scale / 2,
                                     NSMidY(iconArea) - size.height * scale / 2,
                                     size.width * scale, size.height * scale);
        [icon drawInRect:NSIntegralRect(iconRect) fromRect:NSZeroRect operation:NSCompositeSourceOver
                fraction:1.0 respectFlipped:YES hints:nil];

        NSDictionary *attrs = item.system ? grey : plain;
        NSString *label = DSFit(item.name, attrs, kCellWidth - 4);
        NSSize ls = [label sizeWithAttributes:attrs];
        [label drawAtPoint:NSMakePoint(NSMidX(cell) - ls.width / 2, NSMaxY(iconArea) + 4)
            withAttributes:attrs];
    }
}

- (void)mouseDown:(NSEvent *)event {
    [[self window] makeFirstResponder:self];
    [_document makeActive];
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    _selected = nil;
    for (NSUInteger i = 0; i < [_items count]; i++) {
        if (NSPointInRect(p, [self _cellAtIndex:i])) _selected = _items[i];
    }
    // The inspector shows the sound or image selected, as Interface Builder.
    [_document setSelection:_selected ? @[ _selected ] : @[]];
    if (_selected && _sounds && [event clickCount] == 2) {
        NSSound *sound = _selected.path
            ? [[NSSound alloc] initWithContentsOfFile:_selected.path byReference:YES]
            : [NSSound soundNamed:_selected.name];
        [sound play];
    }
    [self setNeedsDisplay:YES];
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
    if (!_selected || _selected.system || !_selected.file) {
        NSBeep();   // the system's sounds and images stay
        return;
    }
    NSString *file = _selected.file;
    [_document setSelection:@[]];
    [_document removeResource:file];
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return NSDragOperationCopy;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray *paths = [[sender draggingPasteboard] propertyListForType:NSFilenamesPboardType];
    BOOL added = NO;
    for (NSString *path in paths) added |= [_document addResourceAtPath:path];
    if (!added) NSBeep();
    return added;
}

@end

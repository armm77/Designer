/*
   Project: Designer
   Module:  DSListView

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSListView.h"

// A row of the Outlets and Actions lists: the name, and at the right edge a
// dot when it is connected or a circle when it is not, as Interface Builder
// shows them; a long name is cut before the mark instead of hiding it.
@interface DSMarkerCell : NSTextFieldCell
@property (nonatomic) BOOL showsMarker;
@property (nonatomic) BOOL marked;
@end

@implementation DSMarkerCell

- (void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)view {
    if (!_showsMarker) {
        [super drawInteriorWithFrame:frame inView:view];
        return;
    }
    const CGFloat markWidth = 12;
    NSRect text = frame;
    text.size.width = MAX(0, NSWidth(frame) - markWidth);
    [super drawInteriorWithFrame:text inView:view];

    CGFloat d = _marked ? 5 : 4;
    NSRect mark = NSMakeRect(NSMaxX(frame) - markWidth / 2 - d / 2,
                             NSMidY(frame) - d / 2, d, d);
    NSBezierPath *dot = [NSBezierPath bezierPathWithOvalInRect:mark];
    [[NSColor blackColor] set];
    if (_marked) {
        [dot fill];
    } else {
        [dot setLineWidth:1.0];
        [dot stroke];
    }
}

@end

/// A header that shows the first column's title across the whole list, as
/// Interface Builder's "Connections" list (its second column has no title).
@interface DSSingleHeaderView : NSTableHeaderView
@end

@implementation DSSingleHeaderView
- (void)drawRect:(NSRect)rect {
    NSTableColumn *first = [[[self tableView] tableColumns] firstObject];
    [[first headerCell] drawWithFrame:[self bounds] inView:self];
}
- (void)mouseDown:(NSEvent *)event {
}
@end

@implementation DSListView {
    NSTableView *_table;
    BOOL _settingSelection;
}

- (void)setTitle:(NSString *)title {
    [[[[_table tableColumns] firstObject] headerCell] setStringValue:title ?: @""];
    [[_table headerView] setNeedsDisplay:YES];
}

- (instancetype)initWithFrame:(NSRect)frame title:(NSString *)title {
    return [self initWithFrame:frame title:title secondTitle:nil];
}

- (instancetype)initWithFrame:(NSRect)frame title:(NSString *)title secondTitle:(NSString *)secondTitle {
    if ((self = [super initWithFrame:frame])) {
        _items = @[];
        _markedItems = [NSSet set];
        [self setHasVerticalScroller:YES];
        [self setBorderType:NSBezelBorder];

        NSSize size = [self contentSize];
        _table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"item"];
        [[column headerCell] setStringValue:title];
        // Interface Builder's connections list gives two thirds to the name.
        CGFloat share = [secondTitle length] == 0 ? 0.66 : 0.55;
        [column setWidth:secondTitle ? (size.width - 4) * share : size.width - 4];
        [column setEditable:NO];
        DSMarkerCell *cell = [[DSMarkerCell alloc] initTextCell:@""];
        [cell setFont:[NSFont systemFontOfSize:12]];   // as Interface Builder
        [cell setLineBreakMode:NSLineBreakByTruncatingTail];
        [column setDataCell:cell];
        [_table addTableColumn:column];
        if (secondTitle) {
            NSTableColumn *second = [[NSTableColumn alloc] initWithIdentifier:@"second"];
            [[second headerCell] setStringValue:secondTitle];
            [second setWidth:(size.width - 4) * (1 - share)];
            [second setEditable:NO];
            [[second dataCell] setFont:[NSFont systemFontOfSize:12]];
            [_table addTableColumn:second];
            if ([secondTitle length] == 0) {
                [_table setHeaderView:[[DSSingleHeaderView alloc]
                    initWithFrame:[[_table headerView] frame]]];
            }
        }
        [_table setRowHeight:16];
        [_table setDrawsGrid:NO];   // no lines between rows, as Interface Builder
        [_table setAllowsEmptySelection:YES];
        [_table setAllowsMultipleSelection:NO];
        [_table setAllowsColumnReordering:NO];
        [_table setAutoresizesAllColumnsToFit:YES];
        [_table setDataSource:self];
        [_table setDelegate:self];
        [_table setTarget:self];
        [_table setDoubleAction:@selector(_doubleClicked:)];
        [self setDocumentView:_table];
    }
    return self;
}

- (void)setItems:(NSArray<NSString *> *)items {
    NSString *selected = [self selectedItem];
    _items = [items copy];
    [_table reloadData];
    [self setSelectedItem:selected];
}

- (void)setMarkedItems:(NSSet<NSString *> *)markedItems {
    _markedItems = [markedItems copy];
    [_table reloadData];
}

- (NSString *)selectedItem {
    NSInteger row = [_table selectedRow];
    return (row >= 0 && row < (NSInteger)[_items count]) ? _items[row] : nil;
}

- (void)setSelectedItem:(NSString *)item {
    NSUInteger index = item ? [_items indexOfObject:item] : NSNotFound;
    _settingSelection = YES;
    if (index == NSNotFound) {
        [_table deselectAll:nil];
    } else {
        [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
        [_table scrollRowToVisible:index];
    }
    _settingSelection = NO;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return [_items count];
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column
            row:(NSInteger)row {
    NSString *item = _items[row];
    NSRange tab = [item rangeOfString:@"\t"];
    if (tab.location != NSNotFound) {
        return [[column identifier] isEqual:@"second"] ? [item substringFromIndex:NSMaxRange(tab)]
                                                     : [item substringToIndex:tab.location];
    }
    return item;
}

- (void)tableView:(NSTableView *)tableView willDisplayCell:(id)cell
   forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if (![cell isKindOfClass:[DSMarkerCell class]]) return;
    BOOL single = [_items[row] rangeOfString:@"\t"].location == NSNotFound;
    [cell setShowsMarker:_showsMarkers && single];
    [cell setMarked:[_markedItems containsObject:_items[row]]];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note {
    if (!_settingSelection && _onSelect) _onSelect([self selectedItem]);
}

- (void)_doubleClicked:(id)sender {
    NSString *item = [self selectedItem];
    if (item && _onDoubleClick) _onDoubleClick(item);
}

@end

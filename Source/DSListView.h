/*
   Project: Designer
   Module:  DSListView

   Copyright (C) 2020-2026 Andres Morales

   A scrolling one-column list of strings, used by the inspectors.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DSListView : NSScrollView <NSTableViewDataSource, NSTableViewDelegate>

- (instancetype)initWithFrame:(NSRect)frame title:(NSString *)title;
/// Two columns: an item "a\tb" shows a in the first and b in the second.
/// An empty second title shows the first title across both columns.
- (instancetype)initWithFrame:(NSRect)frame title:(NSString *)title
                  secondTitle:(nullable NSString *)secondTitle;

/// The title of the list, in its header.
- (void)setTitle:(NSString *)title;
@property (nonatomic, copy) NSArray<NSString *> *items;
/// Draw a circle after each item, filled for the marked items (connected
/// outlets and actions), as Interface Builder does.
@property (nonatomic) BOOL showsMarkers;
@property (nonatomic, copy) NSSet<NSString *> *markedItems;
@property (nonatomic, copy, nullable) NSString *selectedItem;

@property (nonatomic, copy, nullable) void (^onSelect)(NSString *_Nullable item);
@property (nonatomic, copy, nullable) void (^onDoubleClick)(NSString *item);

@end

NS_ASSUME_NONNULL_END

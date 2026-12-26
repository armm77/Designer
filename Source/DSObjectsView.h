/*
   Project: Designer
   Module:  DSObjectsView

   Copyright (C) 2020-2026 Andres Morales

   The Instances view of the document window: one icon per top-level object.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

@interface DSObjectsView : NSView

- (instancetype)initWithFrame:(NSRect)frame document:(DSDocument *)document;

/// Icons (NO) or Interface Builder's outline list (YES).
@property (nonatomic) BOOL listMode;

/// Recomputes the layout after objects were added or removed.
- (void)reloadObjects;

/// The top-level object whose icon contains `point` (view coordinates).
- (nullable id)objectAtPoint:(NSPoint)point;
/// The icon rectangle of a top-level object.
- (NSRect)rectForObject:(id)object;

/// The image shown for a top-level object.
+ (NSImage *)iconForObject:(id)object document:(DSDocument *)document;

@end

NS_ASSUME_NONNULL_END

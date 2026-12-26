/*
   Project: Designer
   Module:  DSDocumentWindowController

   Copyright (C) 2020-2026 Andres Morales

   The document window: the Instances view of a .gorm document.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSObjectsView;
@class DSClassesView;

NS_ASSUME_NONNULL_BEGIN

@interface DSDocumentWindowController : NSWindowController <NSWindowDelegate>
@property (nonatomic, readonly) DSObjectsView *objectsView;
@property (nonatomic, readonly) DSClassesView *classesView;
- (void)showInstances;
- (void)showClasses;
@end

NS_ASSUME_NONNULL_END

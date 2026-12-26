/*
   Project: Designer
   Module:  DSResourcesView

   Copyright (C) 2020-2026 Andres Morales

   The Images and Sounds tabs of a document window: the files kept in the
   .gorm directory, as icons. Files dropped from the workspace are added.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

/// A sound or an image of the Sounds and Images views: what the document's
/// selection holds when one is chosen there, for the inspector.
@interface DSResourceRef : NSObject
/// Its name, without extension: the name it is used by.
@property (nonatomic, copy) NSString *name;
/// The file kept in the document, for the document's own resources.
@property (nonatomic, copy, nullable) NSString *file;
/// The file of a system sound.
@property (nonatomic, copy, nullable) NSString *path;
/// Whether it belongs to the system (it cannot be removed).
@property (nonatomic) BOOL system;
/// A sound (else an image).
@property (nonatomic) BOOL sound;
- (nullable NSImage *)image;
- (nullable NSSound *)soundInDocument:(DSDocument *)document;
/// The contents of its file.
- (nullable NSData *)dataInDocument:(DSDocument *)document;
@end

@interface DSResourcesView : NSView
- (instancetype)initWithFrame:(NSRect)frame document:(DSDocument *)document sounds:(BOOL)sounds;
- (void)reload;
@end

NS_ASSUME_NONNULL_END

/*
   Project: Designer
   Module:  DSNibImport

   Copyright (C) 2020-2026 Andres Morales

   Reads the interfaces made by the Interface Builder of OPENSTEP 4 (.nib).

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

/// Reads the interfaces that Interface Builder made in OPENSTEP 4 (.nib). They
/// are only read: Designer saves them as .gorm.
@interface DSNibImport : NSObject

/// Fills a document that has only the placeholders. `notes` receives what could
/// not be kept as it was, to tell it.
+ (BOOL)readNibAtPath:(NSString *)path into:(DSDocument *)document
                notes:(NSMutableArray<NSString *> *)notes problem:(NSString *_Nullable *_Nonnull)problem;

@end

NS_ASSUME_NONNULL_END

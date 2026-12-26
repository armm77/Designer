/*
   Project: Designer
   Module:  DSGormArchive

   Copyright (C) 2020-2026 Andres Morales

   Reads and writes the .gorm format: objects.gorm (an NSArchiver archive of
   a GSNibContainer) and data.classes (custom class definitions).

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

/// The auto-position mask of a window (GSWindowMinXMargin...): how it moves
/// when the screen size changes, as Gorm and Interface Builder keep it.
/// GSWindowTemplate gives it to the window on loading and saves it; Designer
/// keeps it beside the window. Unset, it is Gorm's default: the right and
/// bottom margins grow (the window stays at its top left).
@interface NSWindow (DSAutoPosition)
- (unsigned int)autoPositionMask;
- (void)setAutoPositionMask:(unsigned int)mask;
@end

/// GNUstep loads a scroll view with knobs of no length until it is scrolled:
/// gives them their length and place in `view` and all it holds.
extern void DSReflectScrollers(NSView *_Nullable view);

@interface DSGormArchive : NSObject

/// The objects.gorm data for the document, as an application loads it.
+ (nullable NSData *)objectsDataForDocument:(DSDocument *)document
                                      error:(NSError **)error;

/// The .gorm directory: objects.gorm and data.classes.
+ (nullable NSFileWrapper *)fileWrapperForDocument:(DSDocument *)document
                                             error:(NSError **)error;

/// Fills a freshly created document from a .gorm directory.
+ (BOOL)readDocument:(DSDocument *)document
     fromFileWrapper:(NSFileWrapper *)wrapper
               error:(NSError **)error;


/// Loads a copy of the document's interface as a running application would,
/// for Test Interface. Classes that Designer does not link are replaced by
/// test objects. `topLevelObjects` receives the loaded top-level objects.
+ (BOOL)loadDocumentForTesting:(DSDocument *)document
                         owner:(id)owner
               topLevelObjects:(NSMutableArray *)topLevelObjects
                         error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END

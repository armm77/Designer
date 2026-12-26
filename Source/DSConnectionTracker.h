/*
   Project: Designer
   Module:  DSConnectionTracker

   Copyright (C) 2020-2026 Andres Morales

   Control-drag from one object to another to start a connection, and the
   marks that show it: a frame around the source, another around the
   destination and a line between them.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

@interface DSConnectionTracker : NSObject

/// Follows a control-drag that started on `source` with `event`. On release
/// over another object of the document it becomes the pending connection,
/// and the Connections inspector is shown.
+ (void)trackConnectionFrom:(id)source document:(DSDocument *)document event:(NSEvent *)event;

/// Shows the frames and the line of the active document's pending connection,
/// or hides them.
+ (void)updateMarks;

@end

NS_ASSUME_NONNULL_END

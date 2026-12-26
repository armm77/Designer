/*
   Project: Designer
   Module:  DSPaletteController

   Copyright (C) 2020-2026 Andres Morales

   The Palettes panel: a row of palette icons and the selected palette,
   whose objects are dragged into the interface.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DSPaletteController : NSObject
+ (instancetype)sharedController;
- (void)showPanel:(nullable id)sender;
/// Rebuilds the panel after a palette was loaded.
- (void)reloadPalettes;
@end

NS_ASSUME_NONNULL_END

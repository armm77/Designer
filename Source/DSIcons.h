/*
   Project: Designer
   Module:  DSIcons

   Copyright (C) 2020-2026 Andres Morales

   Icons drawn in code for the document window and the palettes.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const DSIconOwner;
extern NSString *const DSIconOwnerApplication;
extern NSString *const DSIconFirstResponder;
extern NSString *const DSIconObject;
extern NSString *const DSIconWindow;
extern NSString *const DSIconPanel;
extern NSString *const DSIconMenu;
extern NSString *const DSIconPaletteWindows;
extern NSString *const DSIconPaletteViews;
extern NSString *const DSIconPaletteMenus;
extern NSString *const DSIconPaletteTabulation;
extern NSString *const DSIconPaletteData;
extern NSString *const DSIconPaletteMore;
extern NSString *const DSIconPaletteWindowItem;
extern NSString *const DSIconPalettePanelItem;
extern NSString *const DSIconPaletteObjectItem;
extern NSString *const DSIconImage;
extern NSString *const DSIconSound;
extern NSString *const DSIconClass;

@interface DSIcons : NSObject
/// A 48×48 icon, drawn once and cached.
+ (NSImage *)iconNamed:(NSString *)name;
/// A TIFF from the optional artwork in the bundle, or nil.
+ (nullable NSImage *)artworkNamed:(NSString *)name;
@end

NS_ASSUME_NONNULL_END

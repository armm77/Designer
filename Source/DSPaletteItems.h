/*
   Project: Designer
   Module:  DSPaletteItems

   Copyright (C) 2020-2026 Andres Morales

   The objects the palettes offer, and how each one is created.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Pasteboard type of a palette drag; the string is the item identifier.
extern NSString *const DSPaletteItemPboardType;

extern NSString *const DSPaletteWindows;
extern NSString *const DSPaletteViews;
extern NSString *const DSPaletteMenus;
extern NSString *const DSPaletteTabulation;
extern NSString *const DSPaletteData;
/// Views Interface Builder 4.2 did not have (outline, tab view, stepper...).
extern NSString *const DSPaletteMore;

extern NSString *const DSPaletteItemWindow;
extern NSString *const DSPaletteItemPanel;
extern NSString *const DSPaletteItemObject;
extern NSString *const DSPaletteItemNumberFormatter;
extern NSString *const DSPaletteItemDateFormatter;

/// A palette loaded from a bundle (Tools ▸ Load Palette…): the bundle's
/// principal class implements these class methods. Its items are views.
@protocol DSPaletteProvider
+ (NSString *)paletteName;
+ (NSImage *)paletteIcon;
+ (NSArray<NSString *> *)paletteItems;
/// Where the item sits in the 300×200 palette (bottom-left origin).
+ (NSRect)frameForPaletteItem:(NSString *)item;
+ (NSView *)createViewForPaletteItem:(NSString *)item;
@end

@interface DSPaletteItems : NSObject

/// Adds a loaded palette; NO if the class does not implement DSPaletteProvider.
+ (BOOL)registerPaletteClass:(Class)providerClass;

/// Palette identifiers, in palette-window order.
+ (NSArray<NSString *> *)palettes;
+ (NSString *)titleForPalette:(NSString *)palette;
+ (NSImage *)iconForPalette:(NSString *)palette;

/// Item identifiers of a palette, in display order.
+ (NSArray<NSString *> *)itemsForPalette:(NSString *)palette;
/// Where the item sits in its palette (palette coordinates, bottom-left origin).
+ (NSRect)paletteFrameForItem:(NSString *)item;
/// Views are dropped into windows; the other items are top-level objects.
+ (BOOL)isViewItem:(NSString *)item;
/// Formatters are dropped on text fields, cells and columns.
+ (BOOL)isFormatterItem:(nullable NSString *)item;
/// Menu items are dropped into menu editors.
+ (BOOL)isMenuItem:(nullable NSString *)item;
/// A new menu item for a Menus palette item; `actions` receives pairs
/// (menu item, action) to connect to First Responder.
+ (nullable NSMenuItem *)createMenuItemForItem:(NSString *)item actions:(NSMutableArray *)actions;
/// The menu of a new application: Info, Edit, Windows, Services, Hide, Quit.
+ (NSMenu *)createMainMenuWithTitle:(NSString *)title actions:(NSMutableArray *)actions;

/// A new, configured object for the item: an NSView for view items, an
/// NSWindow for windows and panels, a DSObjectProxy for Object.
+ (id)createObjectForItem:(NSString *)item;
+ (NSWindow *)createWindowOfKind:(NSString *)item;

/// The image shown in the palette for a non-view item.
+ (nullable NSImage *)iconForItem:(NSString *)item;
+ (NSString *)titleForItem:(NSString *)item;

@end

NS_ASSUME_NONNULL_END

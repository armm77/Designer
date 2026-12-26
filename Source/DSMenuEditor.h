/*
   Project: Designer
   Module:  DSMenuEditor

   Copyright (C) 2020-2026 Andres Morales

   Edits a menu of the interface in a window of its own, with each open
   submenu in another one at its right, as NeXT menus. Items are selected,
   renamed (double-click), reordered (drag), deleted, connected
   (control-drag) and added from the Menus palette.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

@interface DSMenuEditor : NSObject <NSWindowDelegate>

/// With a pop-up button, its items: they open over the button, as wide as it,
/// and close when something else is selected.
- (instancetype)initWithMenu:(NSMenu *)menu popUpButton:(nullable NSPopUpButton *)popUp
                    document:(DSDocument *)document;

@property (nonatomic, readonly) NSMenu *menu;
/// The window of the menu itself.
@property (nonatomic, readonly) NSWindow *window;
/// That window and those of the open submenus.
@property (nonatomic, readonly) NSArray<NSWindow *> *windows;
@property (nonatomic, readonly, weak, nullable) NSPopUpButton *popUpButton;

- (void)show;
- (void)close;
/// Lays out again after items were added, removed or renamed.
- (void)reload;

/// The item under a point of one of the windows; for the title area, the menu
/// or the item that opens the submenu.
- (nullable id)objectAtWindowPoint:(NSPoint)point inWindow:(NSWindow *)window;
/// The screen frame of an item shown by the editor, or NSZeroRect.
- (NSRect)screenRectForObject:(id)object;
/// Opens the submenus leading to an item, so that it can be seen.
- (void)revealObject:(id)object;

@end

NS_ASSUME_NONNULL_END

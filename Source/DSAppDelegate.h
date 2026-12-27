/*
   Project: Designer
   Module:  DSAppDelegate

   Copyright (C) 2020-2026 Andres Morales

   Application delegate: the main menu and the shared panels.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DSAppDelegate : NSObject <NSApplicationDelegate>
- (void)buildMainMenu;
/// An interface is being tried with Test Interface.
@property (nonatomic, readonly) BOOL isTesting;
/// The titles of Turn Grid On and Show Grid, which say what they will do.
- (void)updateGridItems;
@end

@interface DSAppDelegate (DSCommands)
- (BOOL)validateCommand:(NSMenuItem *)item;
- (BOOL)loadPaletteAtPath:(NSString *)path;
- (void)removeSelectedClass:(nullable id)sender;
@end

@interface DSAppDelegate (DSPanels)
- (void)showPreferences:(nullable id)sender;
- (void)showDesignerHelp:(nullable id)sender;
@end

NS_ASSUME_NONNULL_END

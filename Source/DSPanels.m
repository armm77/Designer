/*
   Project: Designer
   Module:  DSPanels

   Copyright (C) 2020-2026 Andres Morales

   The Info, Preferences and Help panels.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSAppDelegate.h"
#import "DSInfoPanel.h"
#import <DesktopKit/NXTHelpPanel.h>

NSString *const DSShowPalettesDefault = @"DSShowPalettesAtLaunch";

static NSPanel *gPreferences;
static NSButton *gPalettesSwitch;

@implementation DSAppDelegate (DSPanels)

- (void)showInfoPanel:(id)sender {
    [[DSInfoPanel sharedInfoPanel] show];
}

- (void)showPreferences:(id)sender {
    if (!gPreferences) {
        gPreferences = [[NSPanel alloc] initWithContentRect:NSMakeRect(200, 400, 300, 90)
                                                  styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                    backing:NSBackingStoreBuffered defer:NO];
        [gPreferences setTitle:@"Preferences"];
        [gPreferences setReleasedWhenClosed:NO];
        NSView *content = [gPreferences contentView];

        gPalettesSwitch = [[NSButton alloc] initWithFrame:NSMakeRect(10, 52, 280, 20)];
        [gPalettesSwitch setButtonType:NSSwitchButton];
        [gPalettesSwitch setTitle:@"Show palettes and inspector at launch"];
        [gPalettesSwitch setTarget:self];
        [gPalettesSwitch setAction:@selector(_preferencesChanged:)];
        [content addSubview:gPalettesSwitch];

        NSButton *ok = [[NSButton alloc] initWithFrame:NSMakeRect(210, 10, 80, 24)];
        [ok setTitle:@"OK"];
        [ok setTarget:self];
        [ok setAction:@selector(_closePreferences:)];
        [content addSubview:ok];
    }
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [gPalettesSwitch setState:[defaults objectForKey:DSShowPalettesDefault] == nil ||
                              [defaults boolForKey:DSShowPalettesDefault]];
    [gPreferences makeKeyAndOrderFront:nil];
}

- (void)_preferencesChanged:(id)sender {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:[gPalettesSwitch state] == NSOnState forKey:DSShowPalettesDefault];
    [defaults synchronize];
}

- (void)_closePreferences:(id)sender {
    [self _preferencesChanged:sender];
    [gPreferences orderOut:nil];
}

// NEXTSPACE's help panel reads Help/TableOfContents.rtf and the articles in
// Help/Tasks (made from HelpSource/help.txt by "gmake help").
- (void)showDesignerHelp:(id)sender {
    [[NXTHelpPanel sharedHelpPanel] makeKeyAndOrderFront:sender];
}

@end

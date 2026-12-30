/*
   Project: Designer
   Module:  DSAppDelegate

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSAppDelegate.h"
#import <DesktopKit/NXTOpenPanel.h>
#import <DesktopKit/NXTAlert.h>
#import "DSPaletteController.h"
#import "DSInspectorController.h"
#import "DSDocument.h"
#import "DSNibImport.h"
#import "DSObjectsView.h"
#import "DSGormArchive.h"
#import "DSGrid.h"
#import "DSGuides.h"
#import "DSPlaceholders.h"

@implementation DSAppDelegate {
    BOOL _testing;
    NSMenu *_savedMainMenu, *_savedWindowsMenu, *_savedServicesMenu;
    NSArray<NSWindow *> *_hiddenWindows;
    NSMutableArray *_testObjects;
    id _testOwner;
    NSWindow *_savedKeyWindow;
    NSMenuItem *_gridOnItem, *_gridVisibleItem, *_guidesItem;
}

#pragma mark - Main menu

static NSMenuItem *DSItem(NSMenu *menu, NSString *title, SEL action, NSString *key) {
    NSMenuItem *item = (NSMenuItem *)[menu addItemWithTitle:title action:action keyEquivalent:key ?: @""];
    return item;
}

static NSMenu *DSSubmenu(NSMenu *menu, NSString *title) {
    NSMenuItem *item = (NSMenuItem *)[menu addItemWithTitle:title action:NULL keyEquivalent:@""];
    NSMenu *submenu = [[NSMenu alloc] initWithTitle:title];
    [menu setSubmenu:submenu forItem:item];
    return submenu;
}

- (void)updateGridItems {
    [_gridOnItem setTitle:[DSGrid isOn] ? @"Turn Grid Off" : @"Turn Grid On"];
    [_gridVisibleItem setTitle:[DSGrid isVisible] ? @"Hide Grid" : @"Show Grid"];
    [_guidesItem setTitle:[DSGuides isOn] ? @"Turn Guides Off" : @"Turn Guides On"];
}

- (void)buildMainMenu {
    NSMenu *main = [[NSMenu alloc] initWithTitle:@"Designer"];

    NSMenu *info = DSSubmenu(main, @"Info");
    DSItem(info, @"Info Panel...", @selector(showInfoPanel:), nil);
    DSItem(info, @"Preferences...", @selector(showPreferences:), nil);
    DSItem(info, @"Help...", @selector(showDesignerHelp:), @"?");

    NSMenu *document = DSSubmenu(main, @"Document");
    DSItem(document, @"Open...", @selector(openInterface:), @"o");
    DSItem(document, @"New Application", @selector(newDocument:), @"n");
    NSMenu *newMenu = DSSubmenu(document, @"New Module");
    DSItem(newMenu, @"New Empty", @selector(newEmptyDocument:), @"N");
    DSItem(newMenu, @"New Info Panel", @selector(newInfoPanel:), nil);
    DSItem(newMenu, @"New Attention Panel", @selector(newAttentionPanel:), nil);
    DSItem(document, @"Save", @selector(saveDocument:), @"s");
    DSItem(document, @"Save As...", @selector(saveDocumentAs:), @"S");
    DSItem(document, @"Save All", @selector(saveAllDocuments:), nil);
    DSItem(document, @"Revert to Saved", @selector(revertDocumentToSaved:), @"u");
    DSItem(document, @"Test Interface", @selector(testInterface:), @"r");
    DSItem(document, @"Add Image...", @selector(addImage:), nil);
    DSItem(document, @"Add Sound...", @selector(addSound:), nil);
    DSItem(document, @"Miniaturize", @selector(performMiniaturize:), @"m");
    DSItem(document, @"Close", @selector(performClose:), @"w");

    NSMenu *edit = DSSubmenu(main, @"Edit");
    DSItem(edit, @"Undo", @selector(undo:), @"z");
    DSItem(edit, @"Redo", @selector(redo:), @"Z");
    DSItem(edit, @"Cut", @selector(cut:), @"x");
    DSItem(edit, @"Copy", @selector(copy:), @"c");
    DSItem(edit, @"Paste", @selector(paste:), @"v");
    DSItem(edit, @"Duplicate", @selector(duplicate:), @"d");
    DSItem(edit, @"Delete", @selector(delete:), nil);
    DSItem(edit, @"Select All", @selector(selectAll:), @"a");

    NSMenu *classes = DSSubmenu(main, @"Classes");
    DSItem(classes, @"Subclass", @selector(newSubclass:), nil);
    DSItem(classes, @"Instantiate", @selector(instantiateClass:), nil);
    DSItem(classes, @"Read File...", @selector(readClassFile:), nil);
    DSItem(classes, @"Create Files...", @selector(createClassFiles:), nil);
    DSItem(classes, @"Remove Class", @selector(removeSelectedClass:), nil);

    NSMenu *format = DSSubmenu(main, @"Format");
    NSMenu *font = DSSubmenu(format, @"Font");
    DSItem(font, @"Font Panel...", @selector(orderFrontFontPanel:), @"t");
    DSItem(font, @"Bold", @selector(makeSelectionBold:), @"b");
    DSItem(font, @"Italic", @selector(makeSelectionItalic:), @"i");
    DSItem(font, @"Copy Font", @selector(copySelectionFont:), nil);
    DSItem(font, @"Paste Font", @selector(pasteSelectionFont:), nil);
    NSMenu *text = DSSubmenu(format, @"Text");
    DSItem(text, @"Align Left", @selector(alignTextLeft:), nil);
    DSItem(text, @"Center", @selector(alignTextCenter:), nil);
    DSItem(text, @"Align Right", @selector(alignTextRight:), nil);
    DSItem(format, @"Bring to Front", @selector(bringToFront:), nil);
    DSItem(format, @"Send to Back", @selector(sendToBack:), nil);
    NSMenu *group = DSSubmenu(format, @"Group");
    DSItem(group, @"Group in Box", @selector(groupInBox:), @"g");
    DSItem(group, @"Group in Scroll View", @selector(groupInScrollView:), nil);
    DSItem(group, @"Group in Split View", @selector(groupInSplitView:), nil);
    DSItem(group, @"Ungroup", @selector(ungroup:), @"G");
    NSMenu *align = DSSubmenu(format, @"Align");
    _gridOnItem = DSItem(align, @"Turn Grid On", @selector(toggleGrid:), nil);
    _gridVisibleItem = DSItem(align, @"Show Grid", @selector(showGrid:), nil);
    _guidesItem = DSItem(align, @"Turn Guides On", @selector(toggleGuides:), nil);
    [self updateGridItems];
    DSItem(align, @"Align to Grid", @selector(alignSelectionToGrid:), nil);
    DSItem(align, @"Make Row", @selector(makeRow:), @"R");
    DSItem(align, @"Make Column", @selector(makeColumn:), @"C");
    DSItem(align, @"Alignment...", @selector(showAlignmentPanel:), nil);
    // Not in Interface Builder: each edge without going through the panel.
    DSItem(align, @"Left Edges", @selector(alignLeftEdges:), nil);
    DSItem(align, @"Right Edges", @selector(alignRightEdges:), nil);
    DSItem(align, @"Top Edges", @selector(alignTopEdges:), nil);
    DSItem(align, @"Bottom Edges", @selector(alignBottomEdges:), nil);
    DSItem(align, @"Vertical Centers", @selector(alignVerticalCenters:), nil);
    DSItem(align, @"Horizontal Centers", @selector(alignHorizontalCenters:), nil);
    NSMenu *size = DSSubmenu(format, @"Size");
    DSItem(size, @"Same Size", @selector(makeSameSize:), nil);
    DSItem(size, @"Size to Fit", @selector(sizeSelectionToFit:), @"=");
    DSItem(format, @"Page Layout...", @selector(runPageLayout:), @"P");

    NSMenu *tools = DSSubmenu(main, @"Tools");
    DSItem(tools, @"Palettes...", @selector(showPalettes:), @"/");
    DSItem(tools, @"Inspector...", @selector(showInspector:), @"1");
    DSItem(tools, @"Connections Inspector...", @selector(showConnectionsInspector:), @"2");
    DSItem(tools, @"Size Inspector...", @selector(showSizeInspector:), @"3");
    DSItem(tools, @"Help Inspector...", @selector(showHelpInspector:), @"4");
    DSItem(tools, @"Custom Class Inspector...", @selector(showCustomClassInspector:), @"5");
    DSItem(tools, @"Load Palette...", @selector(loadPalette:), nil);

    NSMenu *windows = DSSubmenu(main, @"Windows");
    DSItem(windows, @"Arrange in Front", @selector(arrangeInFront:), nil);
    DSItem(windows, @"Miniaturize Window", @selector(performMiniaturize:), nil);
    DSItem(windows, @"Close Window", @selector(performClose:), nil);

    // As in Interface Builder: prints the key window.
    DSItem(main, @"Print...", @selector(print:), @"p");

    NSMenu *services = DSSubmenu(main, @"Services");
    DSItem(main, @"Hide", @selector(hide:), @"h");
    DSItem(main, @"Quit", @selector(terminate:), @"q");

    [NSApp setMainMenu:main];
    [NSApp setWindowsMenu:windows];
    [NSApp setServicesMenu:services];
}

#pragma mark - Application

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:@"DSShowPalettesAtLaunch"] == nil || [defaults boolForKey:@"DSShowPalettesAtLaunch"]) {
        [[DSPaletteController sharedController] showPanel:nil];
        [[DSInspectorController sharedController] showPanel:nil];
    }
    [defaults registerDefaults:@{ @"DSAutosave" : @NO, @"DSAutosaveMinutes" : @5 }];
    [DSDocument setUpAutosave];
}

// While testing, Quit (from the tested interface's own menu) ends the test.
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if (_testing) {
        [self stopTest:nil];
        return NSTerminateCancel;
    }
    return NSTerminateNow;
}

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender {
    return NO;
}

// A file opened from the Workspace: a palette, or an interface.
- (BOOL)application:(NSApplication *)application openFile:(NSString *)path {
    if ([[path pathExtension] isEqualToString:@"palette"]) return [self loadPaletteAtPath:path];
    if (![self openInterfaceAtPath:path]) return NO;
    [NSApp activateIgnoringOtherApps:YES];
    return YES;
}

#pragma mark - Actions

- (BOOL)openInterfaceAtPath:(NSString *)path {
    NSDocumentController *dc = [NSDocumentController sharedDocumentController];
    if (![[path pathExtension] isEqualToString:@"nib"]) {
        NSError *error = nil;
        if ([dc openDocumentWithContentsOfURL:[NSURL fileURLWithPath:path] display:YES error:&error]) return YES;
        if (error) [NSApp presentError:error];
        return NO;
    }
    for (DSDocument *open in [dc documents]) {
        if ([open fileURL] || ![open.importedPath isEqualToString:path]) continue;
        [open showWindows];
        return YES;
    }
    DSDocument *document = [[DSDocument alloc] init];
    [document setFileType:@"GSGormFileType"];
    NSMutableArray *notes = [NSMutableArray array];
    NSString *problem = nil;
    if (![DSNibImport readNibAtPath:path into:document notes:notes problem:&problem]) {
        NXTRunAlertPanel(@"Open", @"%@ could not be opened. %@", @"OK", nil, nil, [path lastPathComponent], problem);
        return NO;
    }
    document.importedPath = path;
    [document setSelection:@[]];
    [dc addDocument:document];
    [document makeWindowControllers];
    [document showWindows];
    [document updateChangeCount:NSChangeDone];   // there is no .gorm yet
    if ([notes count]) {
        NSUInteger shown = MIN([notes count], 8);
        NSString *text = [[notes subarrayWithRange:NSMakeRange(0, shown)] componentsJoinedByString:@"\n"];
        if ([notes count] > shown) text = [text stringByAppendingFormat:@"\nand %lu more.", (unsigned long)([notes count] - shown)];
        NXTRunAlertPanel(@"Open", @"Not everything in %@ could be kept as it was:\n\n%@", @"OK", nil, nil,
                         [path lastPathComponent], text);
    }
    return YES;
}

// .gorm documents are directories: the open panel must accept them.
- (void)openInterface:(id)sender {
    NXTOpenPanel *panel = [NXTOpenPanel openPanel];
    [panel setCanChooseFiles:YES];
    [panel setCanChooseDirectories:YES];
    [panel setAllowsMultipleSelection:YES];
    [panel setTitle:@"Open Interface"];
    if ([panel runModalForTypes:@[ @"gorm", @"nib" ]] != NSOKButton) return;
    for (NSString *path in [panel filenames]) {
        if ([@[ @"gorm", @"nib" ] containsObject:[path pathExtension]]) [self openInterfaceAtPath:path];
        else NSBeep();
    }
}

- (void)showPalettes:(id)sender {
    [[DSPaletteController sharedController] showPanel:sender];
}

- (void)showInspector:(id)sender {
    [[DSInspectorController sharedController] showPane:DSInspectorAttributes];
}

- (void)showConnectionsInspector:(id)sender {
    [[DSInspectorController sharedController] showPane:DSInspectorConnections];
}

- (void)showCustomClassInspector:(id)sender {
    [[DSInspectorController sharedController] showPane:DSInspectorCustomClass];
}

- (void)showSizeInspector:(id)sender {
    [[DSInspectorController sharedController] showPane:DSInspectorSize];
}

- (void)showHelpInspector:(id)sender {
    [[DSInspectorController sharedController] showPane:DSInspectorHelp];
}

#pragma mark - Test Interface

// -setWindowsMenu: takes the windows out of the old menu while it goes through
// it, and raises when there are two or more: they are taken out before.
static void DSSetWindowsMenu(NSMenu *menu) {
    NSMenu *old = [NSApp windowsMenu];
    for (NSInteger i = [old numberOfItems] - 1; i >= 0; i--) {
        if ([[[old itemAtIndex:i] target] isKindOfClass:[NSWindow class]]) [old removeItemAtIndex:i];
    }
    [NSApp setWindowsMenu:menu];
}

- (BOOL)isTesting { return _testing; }

// Quit of the tested interface ends the test at once: NSApplication would ask
// before about the documents that are not saved.
- (void)_quitEndsTestIn:(NSMenu *)menu {
    for (NSMenuItem *item in [menu itemArray]) {
        if ([item submenu]) [self _quitEndsTestIn:[item submenu]];
        if (!sel_isEqual([item action], @selector(terminate:))) continue;
        [item setTarget:self];
        [item setAction:@selector(stopTest:)];
    }
}

- (void)testInterface:(id)sender {
    DSDocument *document = [DSDocument activeDocument];
    if (_testing || !document) {
        NSBeep();
        return;
    }
    [[NSApp keyWindow] makeFirstResponder:nil];   // end any editing in progress

    _testObjects = [NSMutableArray array];
    _testOwner = [[DSTestObject alloc] initWithClassName:document.owner.className];
    _savedMainMenu = [NSApp mainMenu];
    _savedKeyWindow = [NSApp keyWindow];
    _savedWindowsMenu = [NSApp windowsMenu];
    _savedServicesMenu = [NSApp servicesMenu];

    [[_savedMainMenu attachedMenu] close];
    NSMutableArray *hidden = [NSMutableArray array];
    for (NSWindow *window in [NSApp windows]) {
        if ([window isVisible] && window != [_savedMainMenu window]) [hidden addObject:window];
    }
    _hiddenWindows = hidden;
    for (NSWindow *window in hidden) [window orderOut:nil];
    DSSetWindowsMenu(nil);

    NSError *error = nil;
    _testing = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_testAction:)
                                                 name:DSTestActionNotification object:nil];
    if (![DSGormArchive loadDocumentForTesting:document owner:_testOwner
                               topLevelObjects:_testObjects error:&error]) {
        [self stopTest:nil];
        if (error) [NSApp presentError:error];
        return;
    }
    // Without a menu of its own the interface gets one to end the test.
    if ([NSApp mainMenu] == _savedMainMenu) {
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Test"];
        [menu addItemWithTitle:@"Quit" action:@selector(terminate:) keyEquivalent:@"q"];
        [NSApp setMainMenu:menu];
    }
    [self _quitEndsTestIn:[NSApp mainMenu]];
    [_savedMainMenu close];   // only the menu of the interface stays
}

- (void)_testAction:(NSNotification *)note {
    NSLog(@"Test Interface: %@ received %@", [note object], [note userInfo][@"action"]);
    // Interface Builder connected Quit and Hide to File's Owner when it is the
    // application.
    if ([note object] != _testOwner || ![[_testOwner className] isEqualToString:@"NSApplication"]) return;
    SEL action = NSSelectorFromString([note userInfo][@"action"]);
    if (sel_isEqual(action, @selector(terminate:))) {
        [self performSelector:@selector(stopTest:) withObject:nil afterDelay:0];
    } else if ([NSApp respondsToSelector:action]) {
        [NSApp performSelector:action withObject:nil afterDelay:0];
    }
}

- (void)stopTest:(id)sender {
    if (!_testing) return;
    _testing = NO;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:DSTestActionNotification
                                                  object:nil];
    // Designer's windows come back before the others go: an application left
    // without a window loses the focus, and with it its menu and panels.
    for (NSWindow *window in _hiddenWindows) [window orderFront:nil];
    NSWindow *key = [_hiddenWindows containsObject:_savedKeyWindow] ? _savedKeyWindow : nil;
    if (!key) key = [[[DSDocument activeDocument] objectsView] window];
    [key makeKeyAndOrderFront:nil];
    // Windows of the tested interface, whether top-level or not.
    NSHashTable *keep = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    for (NSWindow *window in _hiddenWindows) [keep addObject:window];
    [keep addObject:[_savedMainMenu window]];
    for (NSWindow *window in [NSApp windows]) {
        if ([keep containsObject:window] || ![window isVisible]) continue;
        if ([window isKindOfClass:NSClassFromString(@"NSMenuPanel")]) continue;
        [window setReleasedWhenClosed:NO];
        [window orderOut:nil];
    }
    for (id object in _testObjects) {
        if ([object isKindOfClass:[NSWindow class]]) {
            [object setReleasedWhenClosed:NO];
            [object orderOut:nil];
        }
    }
    if ([NSApp mainMenu] != _savedMainMenu) {
        [[NSApp mainMenu] close];
        [NSApp setMainMenu:_savedMainMenu];
    }
    [NSApp setServicesMenu:_savedServicesMenu];
    DSSetWindowsMenu(_savedWindowsMenu);   // it lists the windows on the screen
    [NSApp activateIgnoringOtherApps:YES];
    [_savedMainMenu display];
    _savedKeyWindow = nil;
    _savedMainMenu = _savedWindowsMenu = _savedServicesMenu = nil;
    _hiddenWindows = nil;
    _testObjects = nil;
    _testOwner = nil;
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (sel_isEqual([item action], @selector(testInterface:))) {
        return !_testing && [DSDocument activeDocument] != nil;
    }
    return [self validateCommand:item];
}

@end

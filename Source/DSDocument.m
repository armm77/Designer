/*
   Project: Designer
   Module:  DSDocument

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSDocument.h"
#import "DSAppDelegate.h"
#import "DSFormatters.h"
#import <DesktopKit/NXTAlert.h>
#import <DesktopKit/NXTSavePanel.h>
#import "DSPlaceholders.h"
#import "DSEditorOverlay.h"
#import "DSGormArchive.h"
#import "DSDocumentWindowController.h"
#import "DSPaletteItems.h"
#import "DSObjectsView.h"
#import "DSClassInfo.h"
#import "DSMenuEditor.h"

NSString *const DSSelectionDidChangeNotification        = @"DSSelectionDidChange";
NSString *const DSObjectDidChangeNotification           = @"DSObjectDidChange";
NSString *const DSDocumentContentsDidChangeNotification = @"DSDocumentContentsDidChange";
NSString *const DSActiveDocumentDidChangeNotification   = @"DSActiveDocumentDidChange";
NSString *const DSConnectionsDidChangeNotification      = @"DSConnectionsDidChange";
NSString *const DSChangedObjectKey                      = @"object";

NSString *const DSOwnerName          = @"NSOwner";
NSString *const DSFirstResponderName = @"NSFirst";
NSString *const DSMainMenuName       = @"NSMenu";

static __weak DSDocument *gActiveDocument;

@implementation DSConnection

+ (instancetype)connectionWithSource:(id)source destination:(id)destination
                               label:(NSString *)label action:(BOOL)isAction {
    DSConnection *c = [[self alloc] init];
    c.source = source;
    c.destination = destination;
    c.label = label;
    c.isAction = isAction;
    return c;
}

@end

/// The font of a view as the Font panel changes it (DSCommands.m).
extern NSFont *DSFontOfObject(id object);

@implementation DSDocument {
    NSMutableArray *_topLevelObjects;
    NSMapTable *_objectToName;                       // object → name (strong keys)
    NSMutableDictionary<NSString *, id> *_nameToObject;
    NSMapTable *_customClasses;                      // object → class name
    NSMapTable *_helpTopics;                         // object → help file name
    NSMapTable *_windowDesign;                       // window → design values
    NSMapTable *_windowFrames;                       // window → last frame known
    NSMapTable *_overlays;                           // window → DSEditorOverlay
    NSHashTable *_visibleAtLaunch;
    NSArray *_selection;
    NSMapTable *_menuEditors;                        // menu → DSMenuEditor
    NSData *_lastSnapshot;                           // for undo
    NSData *_savedSnapshot;                          // as it is on the disk
    BOOL _undoneSinceSaved;                          // and an undo or a redo left it different
    BOOL _restoringSnapshot;
    BOOL _undoStepPending;
    BOOL _framesPending;
    NSDate *_shownDate;
    NSDate *_diskDate;                               // of the file, as it was read or saved
    BOOL _autosaveFailed;                            // and it was said
}

#pragma mark - Active document

+ (DSDocument *)activeDocument {
    return gActiveDocument;
}

- (void)makeActive {
    if (gActiveDocument == self) return;
    gActiveDocument = self;
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSActiveDocumentDidChangeNotification object:self];
}

#pragma mark - Life cycle

- (instancetype)init {
    if ((self = [super init])) {
        _owner = [[DSPlaceholder alloc] initWithKind:DSPlaceholderOwner
                                           className:@"NSObject"];
        _firstResponder = [[DSPlaceholder alloc] initWithKind:DSPlaceholderFirstResponder
                                                    className:@"FirstResponder"];
        _topLevelObjects = [NSMutableArray arrayWithObjects:_owner, _firstResponder, nil];
        _objectToName = DSIdentityMapTable();
        _nameToObject = [NSMutableDictionary dictionary];
        _customClasses = DSIdentityMapTable();
        _helpTopics = DSIdentityMapTable();
        _windowDesign = DSIdentityMapTable();
        _windowFrames = DSIdentityMapTable();
        _overlays = DSIdentityMapTable();
        _menuEditors = DSIdentityMapTable();
        _visibleAtLaunch = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
        _connections = [NSMutableArray array];
        _classes = [NSMutableDictionary dictionary];
        _resources = [NSMutableDictionary dictionary];
        _selection = @[];
        [self _setName:DSOwnerName forObject:_owner];
        [self _setName:DSFirstResponderName forObject:_firstResponder];
    }
    return self;
}

// New documents start as an application interface: File's Owner is
// NSApplication, with a main window.
// GNUstep creates documents read from a file with -initWithType:error: too;
// only an untitled document starts with a window.
static BOOL gDSReadingDocument = NO;

- (instancetype)initForURL:(NSURL *)url withContentsOfURL:(NSURL *)contentsURL
                    ofType:(NSString *)type error:(NSError **)error {
    BOOL saved = gDSReadingDocument;
    gDSReadingDocument = YES;
    @try {
        self = [super initForURL:url withContentsOfURL:contentsURL ofType:type error:error];
    } @finally {
        gDSReadingDocument = saved;
    }
    return self;
}

- (instancetype)initWithType:(NSString *)type error:(NSError **)error {
    if ((self = [super initWithType:type error:error])) {
        if (gDSReadingDocument) return self;
        _owner.className = @"NSApplication";
        NSWindow *window = [DSPaletteItems createWindowOfKind:DSPaletteItemWindow];
        [window setTitle:@"Window"];
        [self addTopLevelObject:window];
        [self setVisibleAtLaunch:YES forWindow:window];
        NSMutableArray *actions = [NSMutableArray array];
        NSMenu *menu = [DSPaletteItems createMainMenuWithTitle:@"NewApplication" actions:actions];
        [self addTopLevelObject:menu];
        for (NSArray *pair in actions) {
            [_connections addObject:[DSConnection connectionWithSource:pair[0]
                destination:_firstResponder label:pair[1] action:YES]];
        }
        [self updateChangeCount:NSChangeCleared];
    }
    return self;
}

- (NSString *)displayName {
    if (_importedPath && ![self fileURL]) return [_importedPath lastPathComponent];
    return [super displayName];
}

- (void)makeWindowControllers {
    [self addWindowController:[[DSDocumentWindowController alloc] init]];
}

- (void)showWindows {
    [super showWindows];
    NSMenu *mainMenu = [self mainMenu];
    _shownDate = [NSDate date];
    if (mainMenu) [self showMenu:mainMenu];
    for (NSWindow *window in [self windows]) {
        if ([self isVisibleAtLaunch:window]) [window orderFront:nil];
    }
    [self makeActive];
}

- (void)close {
    for (DSMenuEditor *editor in [self menuEditors]) [editor close];
    for (NSWindow *window in [self windows]) {
        [window orderOut:nil];
    }
    if (gActiveDocument == self) {
        gActiveDocument = nil;
        [[NSNotificationCenter defaultCenter]
            postNotificationName:DSActiveDocumentDidChangeNotification object:nil];
        // Later: the window of this one is still closing.
        [[DSDocument class] performSelector:@selector(_activateFrontDocument)
                                 withObject:nil afterDelay:0];
    }
    [super close];
}

// The document in front of the others once one is closed: otherwise the key
// window would be a panel, with no document for the commands.
+ (void)_activateFrontDocument {
    if (gActiveDocument) return;
    NSArray *documents = [[NSDocumentController sharedDocumentController] documents];
    for (NSWindow *window in [NSApp orderedWindows]) {
        if (![window isVisible]) continue;
        for (DSDocument *document in documents) {
            if ([[document objectsView] window] != window) continue;
            [document makeActive];
            [window makeKeyAndOrderFront:nil];
            return;
        }
    }
}

#pragma mark - Reading and writing

- (NSFileWrapper *)fileWrapperOfType:(NSString *)type error:(NSError **)error {
    [self _checkFrames];
    return [DSGormArchive fileWrapperForDocument:self error:error];
}

// The alert of NSAlert does not take the keyboard and reads the text as a format.
- (BOOL)presentError:(NSError *)error {
    NSWindow *key = [NSApp keyWindow];
    if (!key) key = [[self objectsView] window];
    error = [self willPresentError:error];
    NSString *detail = [error localizedRecoverySuggestion];
    NXTRunAlertPanel([error localizedDescription], @"%@", @"OK", nil, nil, detail ?: @"");
    [key makeKeyAndOrderFront:nil];
    return NO;
}

static NSError *DSSaveError(NSString *path, NSError *cause) {
    NSString *folder = [path stringByDeletingLastPathComponent];
    NSString *reason = [cause localizedDescription];
    if (![[NSFileManager defaultManager] isWritableFileAtPath:folder]) {
        reason = @"you do not have permission to write in this folder.";
    }
    return [NSError errorWithDomain:@"DesignerErrorDomain" code:2 userInfo:@{
        NSLocalizedDescriptionKey :
            [NSString stringWithFormat:@"Could not save %@", [path lastPathComponent]],
        NSLocalizedRecoverySuggestionErrorKey :
            [NSString stringWithFormat:@"%@: %@", folder,
                [reason length] ? reason : @"the files could not be written."],
    }];
}

// NSFileWrapper says it wrote a directory even when it could not. The files go
// to a new directory that takes the place of the document only when complete,
// so a save that fails leaves the document on disk as it was.
- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)type
  forSaveOperation:(NSSaveOperationType)operation
originalContentsURL:(NSURL *)original error:(NSError **)error {
    NSFileWrapper *wrapper = [self fileWrapperOfType:type error:error];
    if (!wrapper) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *path = [url path];
    NSString *base = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:
        [NSString stringWithFormat:@".%@.%@", [path lastPathComponent],
            [[NSProcessInfo processInfo] globallyUniqueString]]];
    NSString *fresh = [base stringByAppendingString:@".new"];
    NSString *aside = [base stringByAppendingString:@".old"];
    NSError *cause = nil;
    BOOL ok = [fm createDirectoryAtPath:fresh withIntermediateDirectories:NO attributes:nil
                                  error:&cause];
    NSDictionary *files = [wrapper fileWrappers];
    for (NSString *name in files) {
        if (!ok) break;
        ok = [[files[name] regularFileContents]
                 writeToFile:[fresh stringByAppendingPathComponent:name] options:0 error:&cause];
    }
    if (ok) {
        BOOL replaces = [fm fileExistsAtPath:path];
        ok = !replaces || [fm moveItemAtPath:path toPath:aside error:&cause];
        if (ok) {
            ok = [fm moveItemAtPath:fresh toPath:path error:&cause];
            if (!ok && replaces) [fm moveItemAtPath:aside toPath:path error:NULL];
        }
        if (ok && replaces) [fm removeItemAtPath:aside error:NULL];
    }
    if (ok) {
        if (operation == NSSaveOperation || operation == NSSaveAsOperation) {
            _diskDate = [self _dateAtPath:path];
            _autosaveFailed = NO;
        }
        return YES;
    }

    [fm removeItemAtPath:fresh error:NULL];
    // Save has already renamed the document to its backup ("name~.gorm").
    NSString *backup = [[[path stringByDeletingPathExtension] stringByAppendingString:@"~"]
                           stringByAppendingPathExtension:[path pathExtension]];
    if (operation == NSSaveOperation && ![fm fileExistsAtPath:path] && [fm fileExistsAtPath:backup]) {
        [fm moveItemAtPath:backup toPath:path error:NULL];
    }
    if (error) *error = DSSaveError(path, cause);
    return NO;
}

- (BOOL)readFromURL:(NSURL *)url ofType:(NSString *)type error:(NSError **)error {
    BOOL ok = [super readFromURL:url ofType:type error:error];
    if (ok) {
        _diskDate = [self _dateAtPath:[url path]];
        _autosaveFailed = NO;
    }
    return ok;
}

- (BOOL)readFromFileWrapper:(NSFileWrapper *)wrapper ofType:(NSString *)type
                      error:(NSError **)error {
    BOOL ok = [DSGormArchive readDocument:self fromFileWrapper:wrapper error:error];
    if (ok) [self updateChangeCount:NSChangeCleared];
    return ok;
}

#pragma mark - Saving by time

- (NSDate *)_dateAtPath:(NSString *)path {
    path = [path stringByAppendingPathComponent:@"objects.gorm"];
    return [[[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL] fileModificationDate];
}

+ (void)setUpAutosave {
    static NSTimer *timer;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSInteger minutes = [defaults boolForKey:@"DSAutosave"]
        ? MAX(1, MIN(60, [defaults integerForKey:@"DSAutosaveMinutes"])) : 0;
    if (timer ? [timer timeInterval] == 60 * minutes : !minutes) return;
    [timer invalidate];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_autosave) object:nil];
    timer = minutes ? [NSTimer scheduledTimerWithTimeInterval:60 * minutes target:self selector:@selector(_autosave)
                                                     userInfo:nil repeats:YES] : nil;
}

// Neither runs while the mouse drags something or a panel waits for an answer.
+ (void)_autosave {
    BOOL waits = [(DSAppDelegate *)[NSApp delegate] isTesting];
    if (!waits) {
        for (DSDocument *document in [[NSDocumentController sharedDocumentController] documents]) {
            if ([document _isEditingText]) waits = YES;
            else [document _autosave];
        }
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_autosave) object:nil];
    if (waits) [self performSelector:@selector(_autosave) withObject:nil afterDelay:3];
}

// A text in its place in a window or a menu: to save would end its editing.
- (BOOL)_isEditingText {
    NSMutableArray *windows = [[self windows] mutableCopy];
    for (DSMenuEditor *editor in [self menuEditors]) [windows addObjectsFromArray:[editor windows]];
    for (NSWindow *window in windows) {
        if ([window isVisible] && [[window firstResponder] isKindOfClass:[NSText class]]) return YES;
    }
    return NO;
}

- (void)_autosave {
    [self recordPendingUndoStep];
    if (![self fileURL] || ![self isDocumentEdited]) return;    // a new one has no name yet
    NSString *path = [[self fileURL] path];
    NSDate *date = [self _dateAtPath:path];
    NSString *problem = nil;
    if (!date || !_diskDate || ![date isEqualToDate:_diskDate]) {
        problem = @"the file was changed or removed by another application.";
    } else {
        NSError *error = nil;
        if ([self saveToURL:[self fileURL] ofType:[self fileType] forSaveOperation:NSSaveOperation error:&error]) return;
        problem = [error localizedRecoverySuggestion] ?: [error localizedDescription] ?: @"the files could not be written.";
    }
    if (_autosaveFailed) return;    // it was said once
    _autosaveFailed = YES;
    NXTRunAlertPanel(@"Automatic Saving", @"%@ is not being saved: %@\n\nUse Document > Save or Save As.", @"OK", nil, nil,
                     [path lastPathComponent], problem);
}

#pragma mark - Objects

- (NSArray *)topLevelObjects {
    return [_topLevelObjects copy];
}

- (NSArray<NSWindow *> *)windows {
    NSMutableArray *windows = [NSMutableArray array];
    for (id object in _topLevelObjects) {
        if ([object isKindOfClass:[NSWindow class]]) [windows addObject:object];
    }
    return windows;
}

- (void)addTopLevelObject:(id)object {
    if ([_topLevelObjects indexOfObjectIdenticalTo:object] != NSNotFound) return;
    [_topLevelObjects addObject:object];
    if ([object isKindOfClass:[NSWindow class]]) {
        [self _prepareWindowForEditing:object];
        [self _registerObject:object];
        [self _registerViewTree:[object contentView]];
    } else if ([object isKindOfClass:[NSMenu class]] && ![self nameForObject:object]) {
        BOOL hasMainMenu = [self objectForName:DSMainMenuName] != nil;
        if (hasMainMenu) [self _registerObject:object];
        else [self _setName:DSMainMenuName forObject:object];
        [self _registerMenuTree:object];
    } else {
        [self _registerObject:object];
    }
    [self _contentsChanged];
}

// Used when loading: the object already has its archived name.
- (void)_adoptTopLevelObject:(id)object {
    if ([_topLevelObjects indexOfObjectIdenticalTo:object] != NSNotFound) return;
    [_topLevelObjects addObject:object];
    if ([object isKindOfClass:[NSWindow class]]) {
        [self _prepareWindowForEditing:object];
        [self _registerViewTree:[object contentView]];
    }
}

- (void)addView:(NSView *)view toSuperview:(NSView *)superview {
    NSView *container = superview;
    container = [self contentContainerOfView:superview] ?: superview;
    DSEditorOverlay *overlay = [self overlayForWindow:[superview window]];
    if (overlay && [overlay superview] == container) {
        [container addSubview:view positioned:NSWindowBelow relativeTo:overlay];
    } else {
        [container addSubview:view];
    }
    if ([container isKindOfClass:[NSSplitView class]]) [(NSSplitView *)container adjustSubviews];
    [self _registerViewTree:view];
    [self _contentsChanged];
}

- (void)removeObjects:(NSArray *)objects {
    NSMutableArray *removed = [NSMutableArray array];
    for (id object in objects) {
        if (object == _owner || object == _firstResponder) continue;
        if (![self containsObject:object]) continue;
        if ([DSDocument isPart:object]) {
            [self _removePart:object];
            continue;
        }
        [self _collectObjectTree:object into:removed];
        if ([object isKindOfClass:[NSMenuItem class]]) {
            NSPopUpButton *popUp = [self popUpButtonOfMenu:[object menu]];
            if (popUp) DSRemovePopUpItem(popUp, object);
            else [[object menu] removeItem:object];
            continue;
        }
        if ([object isKindOfClass:[NSMenu class]]) {
            [[_menuEditors objectForKey:object] close];
            [_menuEditors removeObjectForKey:object];
        }
        if ([object isKindOfClass:[NSView class]]) {
            NSView *container = [object superview];
            [object removeFromSuperview];
            if ([container isKindOfClass:[NSSplitView class]]) [(NSSplitView *)container adjustSubviews];
        } else {
            if ([object isKindOfClass:[NSWindow class]]) {
                [object orderOut:nil];
                [[self overlayForWindow:object] removeFromSuperview];
                [_overlays removeObjectForKey:object];
                [_windowDesign removeObjectForKey:object];
                [_windowFrames removeObjectForKey:object];
                [_visibleAtLaunch removeObject:object];
            }
            [_topLevelObjects removeObjectIdenticalTo:object];
        }
    }
    [self _forgetObjects:removed];
    [self _contentsChanged];
}

#pragma mark - Parts

// A custom view that a scroll view shows.
static BOOL DSIsScrolledView(id object) {
    return [object isKindOfClass:[DSCustomView class]] && [[object superview] isKindOfClass:[NSClipView class]];
}

+ (BOOL)isPart:(id)object {
    return DSIsScrolledView(object) || [object isKindOfClass:[NSCell class]] || [object isKindOfClass:[NSTableColumn class]];
}

- (NSView *)viewOfPart:(id)part {
    if (DSIsScrolledView(part)) return [part enclosingScrollView];
    BOOL cell = [part isKindOfClass:[NSCell class]];
    BOOL column = [part isKindOfClass:[NSTableColumn class]];
    if (!cell && !column) {
        return [part isKindOfClass:[NSMenuItem class]] ? [self popUpButtonOfMenu:[part menu]] : nil;
    }
    for (id object in [_nameToObject objectEnumerator]) {
        if (cell && [object isKindOfClass:[NSMatrix class]] &&
            [[object cells] indexOfObjectIdenticalTo:part] != NSNotFound) {
            return object;
        }
        if (column && [object isKindOfClass:[NSTableView class]] &&
            [[object tableColumns] indexOfObjectIdenticalTo:part] != NSNotFound) {
            return [object enclosingScrollView] ?: object;
        }
    }
    return nil;
}

- (NSPopUpButton *)popUpButtonOfMenu:(NSMenu *)menu {
    if (!menu) return nil;
    for (id object in [_nameToObject objectEnumerator]) {
        if ([object isKindOfClass:[NSPopUpButton class]] && [(NSPopUpButton *)object menu] == menu) {
            return object;
        }
    }
    return nil;
}

// The parts of a view, named or not.
static NSArray *DSPartsOfView(NSView *view) {
    if ([view isKindOfClass:[NSMatrix class]]) return [(NSMatrix *)view cells];
    if ([view isKindOfClass:[NSTableView class]]) return [(NSTableView *)view tableColumns];
    if ([view isKindOfClass:[NSPopUpButton class]]) return [(NSPopUpButton *)view itemArray];
    return nil;
}

- (void)_forgetObjects:(NSArray *)removed {
    for (id object in removed) {
        NSString *name = [_objectToName objectForKey:object];
        if (name) [_nameToObject removeObjectForKey:name];
        [_objectToName removeObjectForKey:object];
        [_helpTopics removeObjectForKey:object];
        [_customClasses removeObjectForKey:object];
    }
    NSIndexSet *dead = [_connections indexesOfObjectsPassingTest:
        ^BOOL(DSConnection *c, NSUInteger idx, BOOL *stop) {
            return [removed indexOfObjectIdenticalTo:c.source] != NSNotFound ||
                   [removed indexOfObjectIdenticalTo:c.destination] != NSNotFound;
        }];
    [_connections removeObjectsAtIndexes:dead];
    if ([removed indexOfObjectIdenticalTo:_pendingSource] != NSNotFound ||
        [removed indexOfObjectIdenticalTo:_pendingDestination] != NSNotFound) {
        [self setPendingConnectionFrom:nil to:nil];
    }
    NSMutableArray *selection = [NSMutableArray array];
    for (id object in _selection) {
        if ([removed indexOfObjectIdenticalTo:object] == NSNotFound) [selection addObject:object];
    }
    [self setSelection:selection];
}

- (void)forgetRemovedParts {
    NSMutableArray *removed = [NSMutableArray array];
    for (id object in [_nameToObject allValues]) {
        BOOL gone = [DSDocument isPart:object] ? [self viewOfPart:object] == nil
                  : [object isKindOfClass:[NSMenuItem class]] && [object menu] == nil;
        if (gone) [removed addObject:object];
    }
    if ([removed count]) [self _forgetObjects:removed];
}

// A cell takes with it its row, or its column in a matrix of one row; the
// last one stays.
- (void)_removePart:(id)part {
    // It goes with the scroll view.
    if (DSIsScrolledView(part)) { NSBeep(); return; }
    NSView *view = [self viewOfPart:part];
    if ([part isKindOfClass:[NSTableColumn class]]) {
        NSTableView *table = [part tableView];
        if ([[table tableColumns] count] > 1) [table removeTableColumn:part];
        else NSBeep();
    } else if ([view isKindOfClass:[NSMatrix class]]) {
        NSMatrix *matrix = (NSMatrix *)view;
        NSInteger row, column;
        if (![matrix getRow:&row column:&column ofCell:part]) return;
        if ([matrix numberOfColumns] == 1 && [matrix numberOfRows] > 1) [matrix removeRow:row];
        else if ([matrix numberOfRows] == 1 && [matrix numberOfColumns] > 1) [matrix removeColumn:column];
        else { NSBeep(); return; }
        [[matrix superview] setNeedsDisplayInRect:[matrix frame]];
        [matrix sizeToCells];
    }
    if (view) [self objectDidChange:view];
}

// GNUstep keeps the selected item of a pop-up button without retaining it.
static void DSRemovePopUpItem(NSPopUpButton *popUp, NSMenuItem *item) {
    BOOL selected = [popUp selectedItem] == item;
    if (selected) [popUp selectItem:nil];
    [[popUp menu] removeItem:item];
    if (selected && [popUp numberOfItems]) [popUp selectItemAtIndex:0];
    [popUp synchronizeTitleAndSelectedItem];
}

- (BOOL)containsObject:(id)object {
    return object && [_objectToName objectForKey:object] != nil;
}

- (id)topLevelObjectForObject:(id)object {
    if ([object isKindOfClass:[NSView class]]) return [object window];
    if ([DSDocument isPart:object]) return [[self viewOfPart:object] window];
    if ([object isKindOfClass:[NSMenuItem class]] || [object isKindOfClass:[NSMenu class]]) {
        return [self rootMenuOf:object];
    }
    return [self containsObject:object] ? object : nil;
}

- (NSView *)contentContainerOfView:(NSView *)view {
    if ([view isKindOfClass:[NSBox class]]) {
        return [(NSBox *)view boxType] == NSBoxSeparator ? nil : [(NSBox *)view contentView];
    }
    if ([view isKindOfClass:[NSTabView class]]) {
        return [[(NSTabView *)view selectedTabViewItem] view];
    }
    if ([view isKindOfClass:[NSScrollView class]]) {
        // A plain view inside holds what was grouped in the scroll view.
        NSView *document = [(NSScrollView *)view documentView];
        return [document class] == [NSView class] ? document : nil;
    }
    if ([view isKindOfClass:[NSControl class]] ||
        [view isKindOfClass:[DSCustomView class]] || [view isKindOfClass:[NSText class]] ||
        [view isKindOfClass:[NSClipView class]] || [view isKindOfClass:[NSSplitView class]]) {
        return nil;
    }
    // A plain view groups others: the content view, a tab's view.
    return [view class] == [NSView class] ? view : nil;
}

- (NSArray<NSView *> *)designSubviewsOfView:(NSView *)view {
    // The panes of a split view are selected, but nothing is dropped among them.
    if ([view isKindOfClass:[NSSplitView class]]) return [[view subviews] copy];
    NSView *container = [self contentContainerOfView:view];
    if (!container) return @[];
    NSMutableArray *subviews = [NSMutableArray array];
    for (NSView *subview in [container subviews]) {
        if ([subview isKindOfClass:[DSEditorOverlay class]]) continue;
        [subviews addObject:subview];
    }
    return subviews;
}

// Every view an object owns, including hidden tabs and a scroll view's
// document view, which are named but not selectable by clicking.
- (NSArray<NSView *> *)_allDesignChildrenOfView:(NSView *)view {
    if ([view isKindOfClass:[NSScrollView class]]) {
        NSView *document = [(NSScrollView *)view documentView];
        return document ? @[ document ] : @[];
    }
    if ([view isKindOfClass:[NSSplitView class]]) return [view subviews];
    if ([view isKindOfClass:[NSTabView class]]) {
        NSMutableArray *children = [NSMutableArray array];
        for (NSTabViewItem *item in [(NSTabView *)view tabViewItems]) {
            [children addObjectsFromArray:[[item view] subviews] ?: @[]];
        }
        return children;
    }
    return [self designSubviewsOfView:view];
}

- (id)connectableObjectFor:(id)object {
    if ([object isKindOfClass:[NSScrollView class]]) {
        NSView *document = [(NSScrollView *)object documentView];
        if ([document isKindOfClass:[NSTableView class]] || [document isKindOfClass:[NSText class]]) {
            return document;
        }
    }
    return object;
}

#pragma mark - Names and classes

static NSString *DSBaseNameForClass(NSString *className) {
    if ([className hasPrefix:@"NS"] && [className length] > 2) {
        return [className substringFromIndex:2];
    }
    return className;
}

- (NSDictionary<NSString *, id> *)namedObjects {
    return [_nameToObject copy];
}

- (NSString *)nameForObject:(id)object {
    return object ? [_objectToName objectForKey:object] : nil;
}

- (id)objectForName:(NSString *)name {
    return _nameToObject[name];
}

- (BOOL)setName:(NSString *)name forObject:(id)object {
    if (![name length] || ![self containsObject:object]) return NO;
    if (object == _owner || object == _firstResponder) return NO;
    id other = _nameToObject[name];
    if (other == object) return YES;
    if (other != nil) return NO;
    [self _setName:name forObject:object];
    [self objectDidChange:object];
    return YES;
}

- (void)_setName:(NSString *)name forObject:(id)object {
    NSString *old = [_objectToName objectForKey:object];
    if (old) [_nameToObject removeObjectForKey:old];
    [_objectToName setObject:name forKey:object];
    _nameToObject[name] = object;
}

- (void)_registerObject:(id)object {
    if ([self nameForObject:object]) return;
    NSString *base = DSBaseNameForClass(NSStringFromClass([object class]));
    if ([object isKindOfClass:[DSObjectProxy class]]) base = [object className];
    if ([object isKindOfClass:[DSCustomView class]]) base = @"CustomView";
    NSUInteger n = 0;
    NSString *name;
    do {
        name = [NSString stringWithFormat:@"%@(%lu)", base, (unsigned long)n++];
    } while (_nameToObject[name] != nil);
    [self _setName:name forObject:object];
}

- (void)_registerViewTree:(NSView *)view {
    if (!view || [view isKindOfClass:[DSEditorOverlay class]]) return;
    [self _registerObject:view];
    for (NSView *subview in [self _allDesignChildrenOfView:view]) {
        [self _registerViewTree:subview];
    }
}

- (void)_collectObjectTree:(id)object into:(NSMutableArray *)objects {
    if ([objects indexOfObjectIdenticalTo:object] == NSNotFound) [objects addObject:object];
    if ([object isKindOfClass:[NSMenuItem class]] && [object submenu]) {
        [self _collectObjectTree:[object submenu] into:objects];
    }
    if ([object isKindOfClass:[NSMenu class]]) {
        for (NSMenuItem *item in [object itemArray]) [self _collectObjectTree:item into:objects];
        return;
    }
    NSView *root = nil;
    if ([object isKindOfClass:[NSWindow class]]) root = [object contentView];
    else if ([object isKindOfClass:[NSView class]]) root = object;
    if (root && root != object) [self _collectObjectTree:root into:objects];
    for (id part in DSPartsOfView(root)) {
        if ([self containsObject:part]) [self _collectObjectTree:part into:objects];
    }
    if ([root isKindOfClass:[NSPopUpButton class]]) {
        NSMenu *menu = [(NSPopUpButton *)root menu];
        [[_menuEditors objectForKey:menu] close];
        [_menuEditors removeObjectForKey:menu];
    }
    if (root) {
        for (NSView *subview in [self _allDesignChildrenOfView:root]) {
            [self _collectObjectTree:subview into:objects];
        }
    }
}

- (NSString *)classNameForObject:(id)object {
    if ([object isKindOfClass:[DSPlaceholder class]]) return [object className];
    if ([object isKindOfClass:[DSObjectProxy class]]) return [object className];
    if ([object isKindOfClass:[DSCustomView class]]) return [object className];
    NSString *custom = [_customClasses objectForKey:object];
    return custom ?: NSStringFromClass([object class]);
}

- (NSString *)customClassForObject:(id)object {
    return [_customClasses objectForKey:object];
}

- (void)setCustomClass:(NSString *)className forObject:(id)object {
    if ([object isKindOfClass:[DSPlaceholder class]] ||
        [object isKindOfClass:[DSObjectProxy class]] ||
        [object isKindOfClass:[DSCustomView class]]) {
        if ([className length]) [object setClassName:className];
    } else if ([className length] &&
               ![className isEqualToString:NSStringFromClass([object class])]) {
        [_customClasses setObject:[className copy] forKey:object];
    } else {
        [_customClasses removeObjectForKey:object];
    }
    // A class the document does not define yet becomes a subclass of the
    // object's own class, so that it has outlets and actions.
    if (object != _firstResponder) {
        NSString *base = ([object isKindOfClass:[DSPlaceholder class]] ||
                          [object isKindOfClass:[DSObjectProxy class]]) ? @"NSObject"
                       : [object isKindOfClass:[DSCustomView class]] ? @"NSView"
                       : NSStringFromClass([object class]);
        [DSClassInfo defineClass:[self classNameForObject:object] superclass:base document:self];
    }
    [self objectDidChange:object];
}

- (NSString *)displayNameForObject:(id)object {
    if (object == _owner) return @"File's Owner";
    if (object == _firstResponder) return @"First Responder";
    if ([object isKindOfClass:[NSMenuItem class]]) return [object title];
    if ([object isKindOfClass:[NSWindow class]] ||
        [object isKindOfClass:[NSMenu class]] ||
        [object isKindOfClass:[DSObjectProxy class]]) {
        NSString *name = [self nameForObject:object];
        if ([name isEqualToString:DSMainMenuName]) return @"MainMenu";
        return name ?: @"";
    }
    return DSBaseNameForClass([self classNameForObject:object]);
}

#pragma mark - Windows

- (void)_prepareWindowForEditing:(NSWindow *)window {
    if (![_windowDesign objectForKey:window]) {
        NSMutableDictionary *design = [NSMutableDictionary dictionary];
        design[@"releasedWhenClosed"] = @([window isReleasedWhenClosed]);
        design[@"hidesOnDeactivate"]  = @([window hidesOnDeactivate]);
        design[@"oneShot"]            = @([window isOneShot]);
        design[@"backingType"]        = @([window backingType]);
        design[@"deferred"]           = @YES;
        design[@"autoPosition"]       = @([window autoPositionMask]);
        [_windowDesign setObject:design forKey:window];
    }
    [window setReleasedWhenClosed:NO];
    [window setHidesOnDeactivate:NO];
    [_windowFrames setObject:NSStringFromRect([window frame]) forKey:window];
    [window setDelegate:self];

    if (![_overlays objectForKey:window]) {
        DSEditorOverlay *overlay = [[DSEditorOverlay alloc] initWithDocument:self
                                                                       window:window];
        [_overlays setObject:overlay forKey:window];
    }
    DSReflectScrollers([window contentView]);
    [[self overlayForWindow:window] attach];
}

- (DSEditorOverlay *)overlayForWindow:(NSWindow *)window {
    return window ? [_overlays objectForKey:window] : nil;
}

- (NSWindow *)replaceWindow:(NSWindow *)window withStyleMask:(NSUInteger)styleMask {
    NSUInteger index = [_topLevelObjects indexOfObjectIdenticalTo:window];
    if (index == NSNotFound || styleMask == [window styleMask]) return window;

    NSRect content = [NSWindow contentRectForFrameRect:[window frame]
                                             styleMask:[window styleMask]];
    NSWindow *replacement = [[[window class] alloc] initWithContentRect:content
                                                              styleMask:styleMask
                                                                backing:[window backingType]
                                                                  defer:NO];
    [replacement setTitle:[window title]];
    [replacement setBackgroundColor:[window backgroundColor]];
    [replacement setContentMinSize:[window contentMinSize]];
    [replacement setContentMaxSize:[window contentMaxSize]];
    [replacement setExcludedFromWindowsMenu:[window isExcludedFromWindowsMenu]];
    [replacement setDynamicDepthLimit:[window hasDynamicDepthLimit]];
    [replacement setLevel:[window level]];

    DSEditorOverlay *overlay = [self overlayForWindow:window];
    [overlay detach];
    NSView *contentView = [window contentView];
    [window setContentView:[[NSView alloc] initWithFrame:[contentView frame]]];
    [replacement setContentView:contentView];

    // Move every reference from the old window to the new one.
    _topLevelObjects[index] = replacement;
    NSString *name = [self nameForObject:window];
    [_objectToName removeObjectForKey:window];
    if (name) [self _setName:name forObject:replacement];
    NSString *custom = [_customClasses objectForKey:window];
    [_customClasses removeObjectForKey:window];
    if (custom) [_customClasses setObject:custom forKey:replacement];
    NSString *topic = [_helpTopics objectForKey:window];
    [_helpTopics removeObjectForKey:window];
    if (topic) [_helpTopics setObject:topic forKey:replacement];
    NSMutableDictionary *design = [_windowDesign objectForKey:window];
    [_windowDesign removeObjectForKey:window];
    if (design) [_windowDesign setObject:design forKey:replacement];
    BOOL visible = [_visibleAtLaunch containsObject:window];
    [_visibleAtLaunch removeObject:window];
    if (visible) [_visibleAtLaunch addObject:replacement];
    [_windowFrames removeObjectForKey:window];
    [_overlays removeObjectForKey:window];
    for (DSConnection *c in _connections) {
        if (c.source == window) c.source = replacement;
        if (c.destination == window) c.destination = replacement;
    }

    BOOL wasVisible = [window isVisible];
    [window setDelegate:nil];
    [window orderOut:nil];
    [self _prepareWindowForEditing:replacement];
    if (wasVisible) [replacement orderFront:nil];

    NSMutableArray *selection = [_selection mutableCopy];
    NSUInteger s = [selection indexOfObjectIdenticalTo:window];
    if (s != NSNotFound) selection[s] = replacement;
    _selection = selection;
    [self _contentsChanged];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSSelectionDidChangeNotification object:self];
    return replacement;
}

- (BOOL)isVisibleAtLaunch:(NSWindow *)window {
    return [_visibleAtLaunch containsObject:window];
}

- (void)setVisibleAtLaunch:(BOOL)flag forWindow:(NSWindow *)window {
    if (flag) [_visibleAtLaunch addObject:window];
    else [_visibleAtLaunch removeObject:window];
    [self objectDidChange:window];
}

#pragma mark - Help

- (NSString *)helpTopicForObject:(id)object {
    return object ? [_helpTopics objectForKey:object] : nil;
}

- (void)setHelpTopic:(NSString *)topic forObject:(id)object {
    if (!object) return;
    if ([topic length]) [_helpTopics setObject:[topic copy] forKey:object];
    else [_helpTopics removeObjectForKey:object];
    [self objectDidChange:object];
}

// Used when loading: no change to the document.
- (void)_adoptHelpTopic:(NSString *)topic forObject:(id)object {
    if (object && [topic length]) [_helpTopics setObject:[topic copy] forKey:object];
}

// Used when loading: no change to the document.
- (void)_adoptDesignValue:(id)value forKey:(NSString *)key ofWindow:(NSWindow *)window {
    ((NSMutableDictionary *)[_windowDesign objectForKey:window])[key] = value;
}

- (id)designValueForKey:(NSString *)key ofWindow:(NSWindow *)window {
    return [_windowDesign objectForKey:window][key];
}

- (void)setDesignValue:(id)value forKey:(NSString *)key ofWindow:(NSWindow *)window {
    NSMutableDictionary *design = [_windowDesign objectForKey:window];
    if (!design) return;
    design[key] = value;
    [self objectDidChange:window];
}

- (void)showWindow:(NSWindow *)window {
    if (![window isVisible]) _shownDate = [NSDate date];
    [window makeKeyAndOrderFront:nil];
    [self makeActive];
}

// Save and Save As use NEXTSPACE's save panel (with the NeXT icon, Home and
// disk buttons) instead of the plain GNUstep one.
- (void)runModalSavePanelForSaveOperation:(NSSaveOperationType)operation
                                 delegate:(id)delegate
                          didSaveSelector:(SEL)didSaveSelector
                              contextInfo:(void *)contextInfo {
    NXTSavePanel *panel = [NXTSavePanel savePanel];
    [panel setTitle:operation == NSSaveAsOperation ? @"Save As"
                  : operation == NSSaveToOperation ? @"Save To" : @"Save"];
    [panel setRequiredFileType:@"gorm"];
    NSString *path = [[self fileURL] path];
    NSString *directory = path ? [path stringByDeletingLastPathComponent]
                               : [[NSDocumentController sharedDocumentController] currentDirectory];
    if (!path && _importedPath) {
        // Beside the .nib it comes from, which is never written.
        path = [[_importedPath stringByDeletingPathExtension] stringByAppendingPathExtension:@"gorm"];
        directory = [path stringByDeletingLastPathComponent];
    }
    NSString *file = path ? [path lastPathComponent]
                          : [[self displayName] stringByAppendingPathExtension:@"gorm"];
    if ([panel runModalForDirectory:directory ?: NSHomeDirectory() file:file] != NSOKButton) return;
    NSString *chosen = [panel filename];
    if (![[chosen pathExtension] isEqualToString:@"gorm"]) {
        chosen = [chosen stringByAppendingPathExtension:@"gorm"];
    }
    [self saveToURL:[NSURL fileURLWithPath:chosen]
              ofType:[self fileType]
    forSaveOperation:operation
            delegate:delegate
     didSaveSelector:didSaveSelector
         contextInfo:contextInfo];
}

- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window {
    return [self undoManager];
}

// Edited windows are only hidden when their close button is used.
- (BOOL)windowShouldClose:(id)sender {
    [sender orderOut:nil];
    return NO;
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [self makeActive];
}

- (void)windowDidMove:(NSNotification *)notification {
    [self _windowGeometryChanged:[notification object]];
}

- (void)windowDidResize:(NSNotification *)notification {
    [self _windowGeometryChanged:[notification object]];
}

- (void)_windowGeometryChanged:(NSWindow *)window {
    if ([_selection indexOfObjectIdenticalTo:window] != NSNotFound) {
        [[NSNotificationCenter defaultCenter]
            postNotificationName:DSObjectDidChangeNotification object:self
                        userInfo:@{ DSChangedObjectKey : window }];
    }
    // The window manager moves a window it shows and puts it back: only where
    // the window stays counts as a change.
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_checkFrames)
                                               object:nil];
    [self performSelector:@selector(_checkFrames) withObject:nil afterDelay:0.3];
    _framesPending = YES;
}

- (void)_checkFrames {
    if (!_framesPending) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_checkFrames)
                                               object:nil];
    _framesPending = NO;
    BOOL changed = NO;
    // As a window appears, the window manager may put it in another place.
    BOOL appears = _shownDate && -[_shownDate timeIntervalSinceNow] < 1.5;
    for (NSWindow *window in [self windows]) {
        NSString *frame = NSStringFromRect([window frame]);
        NSString *old = [_windowFrames objectForKey:window];
        if ([old isEqualToString:frame]) continue;
        [_windowFrames setObject:frame forKey:window];
        if (!appears || !old || !NSEqualSizes(NSRectFromString(old).size, [window frame].size)) changed = YES;
    }
    if (changed) [self updateChangeCount:NSChangeDone];
    // The first one may have been taken while the window was out of its place.
    else if (_lastSnapshot && !_undoStepPending) {
        _lastSnapshot = [self _snapshot];
        if (![self isDocumentEdited]) _savedSnapshot = _lastSnapshot;
    }
}

#pragma mark - Undo

// Undo works on snapshots: after each change (once per event) the whole
// interface is archived; undoing reads back the previous archive.

- (NSData *)_snapshot {
    NSFileWrapper *wrapper = [DSGormArchive fileWrapperForDocument:self error:NULL];
    if (!wrapper) return nil;
    NSMutableDictionary *files = [NSMutableDictionary dictionary];
    NSDictionary *wrappers = [wrapper fileWrappers];
    for (NSString *name in wrappers) {
        NSData *contents = [wrappers[name] regularFileContents];
        if (contents) files[name] = contents;
    }
    return [NSArchiver archivedDataWithRootObject:files];
}

// GNUstep adds the changes and takes away the undone ones: an undo after saving
// can leave the count at zero, and the document would look saved.
- (BOOL)isDocumentEdited { return _undoneSinceSaved || [super isDocumentEdited]; }

- (void)updateChangeCount:(NSDocumentChangeType)change {
    if (change == NSChangeCleared) {
        _undoneSinceSaved = NO;
        _savedSnapshot = _lastSnapshot;
    }
    [super updateChangeCount:change];
    if (_restoringSnapshot) return;
    if (change == NSChangeDone) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_recordUndoStep)
                                                   object:nil];
        [self performSelector:@selector(_recordUndoStep) withObject:nil afterDelay:0];
        _undoStepPending = YES;
    } else if (change == NSChangeCleared && !_lastSnapshot) {
        [self performSelector:@selector(_takeFirstSnapshot) withObject:nil afterDelay:0];
    }
}

- (void)recordPendingUndoStep {
    [self _checkFrames];
    if (!_undoStepPending) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_recordUndoStep)
                                               object:nil];
    [self _recordUndoStep];
}

- (void)_takeFirstSnapshot {
    if (!_lastSnapshot) _savedSnapshot = _lastSnapshot = [self _snapshot];
}

- (void)_recordUndoStep {
    _undoStepPending = NO;
    NSData *current = [self _snapshot];
    if (!current) return;
    if (_lastSnapshot && ![current isEqualToData:_lastSnapshot]) {
        NSUndoManager *undo = [self undoManager];
        [undo setGroupsByEvent:NO];
        [undo beginUndoGrouping];
        [undo registerUndoWithTarget:self selector:@selector(_restoreSnapshot:) object:_lastSnapshot];
        [undo endUndoGrouping];
    }
    _lastSnapshot = current;
}

- (void)_restoreSnapshot:(NSData *)snapshot {
    NSData *current = [self _snapshot];
    [[self undoManager] registerUndoWithTarget:self selector:@selector(_restoreSnapshot:)
                                        object:current];

    // Which editors are open, by object name.
    NSMutableArray *openWindows = [NSMutableArray array];
    for (NSWindow *window in [self windows]) {
        if ([window isVisible] && [self nameForObject:window]) {
            [openWindows addObject:[self nameForObject:window]];
        }
    }
    // The windows are made again: the document keeps the keyboard meanwhile, or
    // a panel would take it and leave Undo and Redo without a document.
    NSString *keyName = nil;
    if ([[self windows] containsObject:[NSApp keyWindow]]) {
        keyName = [self nameForObject:[NSApp keyWindow]];
        [[[self objectsView] window] makeKeyWindow];
    }
    NSMutableArray *openMenus = [NSMutableArray array];
    for (NSMenu *menu in _menuEditors) {
        if ([[[_menuEditors objectForKey:menu] window] isVisible] && [self nameForObject:menu]) {
            [openMenus addObject:[self nameForObject:menu]];
        }
    }

    _restoringSnapshot = YES;
    [self _resetContents];
    NSDictionary *files = [NSUnarchiver unarchiveObjectWithData:snapshot];
    NSMutableDictionary *wrappers = [NSMutableDictionary dictionary];
    for (NSString *name in files) {
        wrappers[name] = [[NSFileWrapper alloc] initRegularFileWithContents:files[name]];
    }
    NSFileWrapper *wrapper = [[NSFileWrapper alloc] initDirectoryWithFileWrappers:wrappers];
    [DSGormArchive readDocument:self fromFileWrapper:wrapper error:NULL];
    _restoringSnapshot = NO;

    for (NSString *name in openWindows) {
        id window = [self objectForName:name];
        if ([window isKindOfClass:[NSWindow class]]) [window orderFront:nil];
    }
    NSWindow *key = keyName ? [self objectForName:keyName] : nil;
    if ([key isKindOfClass:[NSWindow class]] && [key isVisible]) [key makeKeyAndOrderFront:nil];
    for (NSString *name in openMenus) {
        id menu = [self objectForName:name];
        if ([menu isKindOfClass:[NSMenu class]]) [self showMenu:menu];
    }
    _lastSnapshot = [self _snapshot];
    _undoneSinceSaved = ![_lastSnapshot isEqualToData:_savedSnapshot];
    [super updateChangeCount:[[self undoManager] isUndoing] ? NSChangeUndone : NSChangeDone];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSDocumentContentsDidChangeNotification object:self];
}

// Forgets every object: used before reading a snapshot back.
- (void)_resetContents {
    for (NSWindow *window in [self windows]) {
        [window orderOut:nil];
        [[self overlayForWindow:window] removeFromSuperview];
    }
    for (DSMenuEditor *editor in [self menuEditors]) [editor close];
    [_menuEditors removeAllObjects];
    [_topLevelObjects removeAllObjects];
    [_topLevelObjects addObject:_owner];
    [_topLevelObjects addObject:_firstResponder];
    [_objectToName removeAllObjects];
    [_nameToObject removeAllObjects];
    [_helpTopics removeAllObjects];
    [_customClasses removeAllObjects];
    [_windowDesign removeAllObjects];
    [_windowFrames removeAllObjects];
    [_overlays removeAllObjects];
    [_visibleAtLaunch removeAllObjects];
    [_connections removeAllObjects];
    [_classes removeAllObjects];
    [_resources removeAllObjects];
    _pendingSource = _pendingDestination = nil;
    _selection = @[];
    [self _setName:DSOwnerName forObject:_owner];
    [self _setName:DSFirstResponderName forObject:_firstResponder];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSSelectionDidChangeNotification object:self];
}

#pragma mark - Images and sounds

+ (BOOL)isImageFile:(NSString *)fileName {
    return [@[ @"tiff", @"tif", @"png", @"jpg", @"jpeg", @"gif", @"eps" ]
               containsObject:[[fileName pathExtension] lowercaseString]];
}

+ (BOOL)isSoundFile:(NSString *)fileName {
    return [@[ @"snd", @"au", @"wav", @"aiff", @"aif" ]
               containsObject:[[fileName pathExtension] lowercaseString]];
}

static NSMutableArray<NSImage *> *gDSMissingImages, *gDSFilledImages;

+ (NSImage *)missingImageNamed:(NSString *)name {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
    [image setName:name];
    if (!gDSMissingImages) gDSMissingImages = [NSMutableArray array];
    [gDSMissingImages addObject:image];
    return image;
}

+ (NSArray<NSImage *> *)missingImages { return [gDSMissingImages copy] ?: @[]; }
+ (NSArray<NSImage *> *)filledImages { return [gDSFilledImages copy] ?: @[]; }

// The views that use a missing image keep it: it is given what the file has.
- (void)_fillImage:(NSImage *)image with:(NSData *)data {
    NSImage *found = [[NSImage alloc] initWithData:data];
    if (![[found representations] count]) return;
    for (NSImageRep *rep in [[image representations] copy]) [image removeRepresentation:rep];
    [image addRepresentations:[found representations]];
    [image setSize:[found size]];
    [gDSMissingImages removeObjectIdenticalTo:image];
    if (!gDSFilledImages) gDSFilledImages = [NSMutableArray array];
    [gDSFilledImages addObject:image];
    for (NSWindow *window in [self windows]) [[window contentView] setNeedsDisplay:YES];
}

// While editing, images are known by name, as they will be in the application.
- (void)_registerResource:(NSString *)fileName {
    NSString *name = [fileName stringByDeletingPathExtension];
    NSData *data = _resources[fileName];
    NSImage *known = [DSDocument isImageFile:fileName] ? [NSImage imageNamed:name] : nil;
    // One read from an interface by its name, and not found, has nothing in it.
    if (known && ([gDSMissingImages containsObject:known] ||
                  ![[known representations] count])) {
        [self _fillImage:known with:data];
    } else if ([DSDocument isImageFile:fileName] && !known) {
        NSImage *image = [[NSImage alloc] initWithData:data];
        [image setName:name];
    } else if ([DSDocument isSoundFile:fileName] && ![NSSound soundNamed:name]) {
        NSSound *sound = [[NSSound alloc] initWithData:data];
        [sound setName:name];
    }
}

- (BOOL)addResourceAtPath:(NSString *)path {
    NSString *fileName = [path lastPathComponent];
    if (![DSDocument isImageFile:fileName] && ![DSDocument isSoundFile:fileName]) return NO;
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return NO;
    _resources[fileName] = data;
    [self _registerResource:fileName];
    [self _contentsChanged];
    return YES;
}

- (void)removeResource:(NSString *)fileName {
    if (!_resources[fileName]) return;
    [_resources removeObjectForKey:fileName];
    [self _contentsChanged];
}

- (void)_registerResources {
    for (NSString *fileName in _resources) [self _registerResource:fileName];
}

#pragma mark - Classes

- (BOOL)renameClass:(NSString *)oldName to:(NSString *)newName {
    if (![newName length] || [oldName isEqualToString:newName]) return NO;
    if (!_classes[oldName] || _classes[newName] || NSClassFromString(newName)) return NO;
    _classes[newName] = _classes[oldName];
    [_classes removeObjectForKey:oldName];
    for (NSString *name in [_classes allKeys]) {
        NSDictionary *definition = _classes[name];
        if ([definition[@"Super"] isEqualToString:oldName]) {
            NSMutableDictionary *d = [definition mutableCopy];
            d[@"Super"] = newName;
            _classes[name] = d;
        }
    }
    for (id object in [self _objectsUsingClass:oldName]) {
        [self setCustomClass:newName forObject:object];
    }
    [self _contentsChanged];
    return YES;
}

- (BOOL)removeClass:(NSString *)className {
    if (!_classes[className] || [className isEqualToString:@"FirstResponder"]) return NO;
    if ([[self _objectsUsingClass:className] count]) return NO;
    for (NSDictionary *definition in [_classes allValues]) {
        if ([definition[@"Super"] isEqualToString:className]) return NO;
    }
    [_classes removeObjectForKey:className];
    [self _contentsChanged];
    return YES;
}

- (NSArray *)_objectsUsingClass:(NSString *)className {
    NSMutableArray *objects = [NSMutableArray array];
    if ([_owner.className isEqualToString:className]) [objects addObject:_owner];
    for (id object in [_nameToObject allValues]) {
        if (object == _owner || object == _firstResponder) continue;
        if ([[self classNameForObject:object] isEqualToString:className]) [objects addObject:object];
    }
    return objects;
}

- (void)classesDidChange {
    [self _contentsChanged];
}

#pragma mark - Menus

- (NSMenu *)mainMenu {
    id menu = _nameToObject[DSMainMenuName];
    return [menu isKindOfClass:[NSMenu class]] ? menu : nil;
}

- (void)_registerMenuTree:(NSMenu *)menu {
    // The loader makes these the application's Windows and Services menus.
    if (![self nameForObject:menu]) {
        if ([[menu title] isEqualToString:@"Windows"] && !_nameToObject[@"NSWindowsMenu"]) {
            [self _setName:@"NSWindowsMenu" forObject:menu];
        } else if ([[menu title] isEqualToString:@"Services"] && !_nameToObject[@"NSServicesMenu"]) {
            [self _setName:@"NSServicesMenu" forObject:menu];
        }
    }
    [self _registerObject:menu];
    for (NSMenuItem *item in [menu itemArray]) {
        [self _registerObject:item];
        if ([item submenu]) [self _registerMenuTree:[item submenu]];
    }
}

- (void)insertItem:(NSMenuItem *)item inMenu:(NSMenu *)menu atIndex:(NSInteger)index {
    index = MAX(0, MIN(index, [menu numberOfItems]));
    NSPopUpButton *popUp = [self popUpButtonOfMenu:menu];
    if (popUp) {
        // As the items the button makes itself: no check mark and its action.
        [item setSubmenu:nil];
        [item setOnStateImage:nil];
        [item setMixedStateImage:nil];
        [item setTarget:[popUp cell]];
        [item setAction:@selector(_popUpItemAction:)];
    }
    NSMenuItem *shown = (NSMenuItem *)[popUp selectedItem];
    [menu insertItem:item atIndex:index];
    if (shown) [popUp selectItem:shown];
    [popUp synchronizeTitleAndSelectedItem];
    [self _registerObject:item];
    if ([item submenu]) [self _registerMenuTree:[item submenu]];
    [self _contentsChanged];
}

- (void)moveItem:(NSMenuItem *)item toIndex:(NSInteger)index {
    NSMenu *menu = [item menu];
    if (!menu) return;
    NSPopUpButton *popUp = [self popUpButtonOfMenu:menu];
    NSMenuItem *shown = (NSMenuItem *)[popUp selectedItem];
    [popUp selectItem:nil];
    [menu removeItem:item];
    [menu insertItem:item atIndex:MAX(0, MIN(index, [menu numberOfItems]))];
    if (shown) [popUp selectItem:shown];
    [popUp synchronizeTitleAndSelectedItem];
    [self _contentsChanged];
}

- (NSMenu *)rootMenuOf:(id)menuOrItem {
    NSMenu *menu = [menuOrItem isKindOfClass:[NSMenuItem class]] ? [menuOrItem menu] : menuOrItem;
    while ([menu supermenu]) menu = [menu supermenu];
    if (menu && [_topLevelObjects indexOfObjectIdenticalTo:menu] != NSNotFound) return menu;
    return [self popUpButtonOfMenu:menu] ? menu : nil;
}

- (void)showMenu:(NSMenu *)menu {
    NSMenu *root = [self rootMenuOf:menu];
    if (!root) return;
    DSMenuEditor *editor = [_menuEditors objectForKey:root];
    if (!editor) {
        editor = [[DSMenuEditor alloc] initWithMenu:root popUpButton:[self popUpButtonOfMenu:root]
                                           document:self];
        [_menuEditors setObject:editor forKey:root];
    }
    if (menu != root) [editor revealObject:[menu supermenu] ? [[menu supermenu] itemAtIndex:
                                             [[menu supermenu] indexOfItemWithSubmenu:menu]] : nil];
    [editor show];
    [self makeActive];
}

- (void)showItemsOfPopUpButton:(NSPopUpButton *)popUp {
    if (![popUp numberOfItems]) [popUp addItemWithTitle:@"Item 1"];
    [self showMenu:[popUp menu]];
    NSMenuItem *item = (NSMenuItem *)([popUp selectedItem] ?: [popUp itemAtIndex:0]);
    [self setSelection:@[ item ]];
}

- (NSArray<DSMenuEditor *> *)menuEditors {

    NSMutableArray *editors = [NSMutableArray array];
    for (NSMenu *menu in _menuEditors) [editors addObject:[_menuEditors objectForKey:menu]];
    return editors;
}


#pragma mark - Connections

- (void)setPendingConnectionFrom:(id)source to:(id)destination {
    _pendingSource = source;
    _pendingDestination = destination;
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSConnectionsDidChangeNotification object:self];
}

- (NSArray<DSConnection *> *)connectionsFromObject:(id)source {
    NSMutableArray *result = [NSMutableArray array];
    for (DSConnection *c in _connections) if (c.source == source) [result addObject:c];
    return result;
}

- (NSArray<DSConnection *> *)connectionsToObject:(id)destination {
    NSMutableArray *result = [NSMutableArray array];
    for (DSConnection *c in _connections) if (c.destination == destination) [result addObject:c];
    return result;
}

- (DSConnection *)outletConnectionFrom:(id)source outlet:(NSString *)outlet {
    for (DSConnection *c in _connections) {
        if (c.source == source && !c.isAction && [c.label isEqualToString:outlet]) return c;
    }
    return nil;
}

- (DSConnection *)actionConnectionFrom:(id)source {
    for (DSConnection *c in _connections) {
        if (c.source == source && c.isAction) return c;
    }
    return nil;
}

- (void)connectOutlet:(NSString *)outlet from:(id)source to:(id)destination {
    DSConnection *old = [self outletConnectionFrom:source outlet:outlet];
    if (old) [_connections removeObjectIdenticalTo:old];
    [_connections addObject:[DSConnection connectionWithSource:source destination:destination
                                                         label:outlet action:NO]];
    [self _connectionsChanged];
}

- (void)connectAction:(NSString *)action from:(id)source to:(id)destination {
    DSConnection *old = [self actionConnectionFrom:source];
    if (old) [_connections removeObjectIdenticalTo:old];
    [_connections addObject:[DSConnection connectionWithSource:source destination:destination
                                                         label:action action:YES]];
    [self _connectionsChanged];
}

- (void)removeConnection:(DSConnection *)connection {
    [_connections removeObjectIdenticalTo:connection];
    [self _connectionsChanged];
}

- (void)_connectionsChanged {
    [self updateChangeCount:NSChangeDone];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSConnectionsDidChangeNotification object:self];
}

- (DSObjectsView *)objectsView {
    for (NSWindowController *controller in [self windowControllers]) {
        if ([controller isKindOfClass:[DSDocumentWindowController class]]) {
            return [(DSDocumentWindowController *)controller objectsView];
        }
    }
    return nil;
}

static NSRect DSScreenRectOfView(NSView *view, NSRect rect) {
    NSRect r = [view convertRect:rect toView:nil];
    NSPoint origin = [[view window] convertBaseToScreen:r.origin];
    return NSMakeRect(origin.x, origin.y, r.size.width, r.size.height);
}

- (NSRect)screenRectForObject:(id)object {
    if (!object) return NSZeroRect;
    if ([object isKindOfClass:[NSView class]] && [object window]) {
        return DSScreenRectOfView(object, [object bounds]);
    }
    if ([object isKindOfClass:[NSMenuItem class]] || [object isKindOfClass:[NSMenu class]]) {
        DSMenuEditor *editor = [_menuEditors objectForKey:[self rootMenuOf:object]];
        NSRect r = [editor screenRectForObject:object];
        if (!NSIsEmptyRect(r)) return r;
        // An item of a closed pop-up button: the button.
        NSPopUpButton *popUp = [self popUpButtonOfMenu:[self rootMenuOf:object]];
        if (popUp) return [self screenRectForObject:popUp];
    }
    if ([DSDocument isPart:object]) {
        DSEditorOverlay *overlay = [self overlayForWindow:[[self viewOfPart:object] window]];
        return overlay ? DSScreenRectOfView(overlay, [overlay rectOfPart:object]) : NSZeroRect;
    }
    DSObjectsView *icons = [self objectsView];
    NSRect iconRect = [icons rectForObject:object];
    if ([[icons window] isVisible] && !NSIsEmptyRect(iconRect)) {
        return DSScreenRectOfView(icons, iconRect);
    }
    if ([object isKindOfClass:[NSWindow class]]) return [object frame];
    return NSZeroRect;
}

- (BOOL)isObjectShownAsIcon:(id)object {
    if (!object) return NO;
    if ([object isKindOfClass:[NSView class]] && [object window]) return NO;
    if ([self viewOfPart:object]) return NO;
    if ([object isKindOfClass:[NSMenuItem class]] || [object isKindOfClass:[NSMenu class]]) {
        DSMenuEditor *editor = [_menuEditors objectForKey:[self rootMenuOf:object]];
        if (!NSIsEmptyRect([editor screenRectForObject:object])) return NO;
    }
    DSObjectsView *icons = [self objectsView];
    return [[icons window] isVisible] && !NSIsEmptyRect([icons rectForObject:object]);
}

// The frontmost of this document's windows under a screen point.
- (NSWindow *)_windowAtScreenPoint:(NSPoint)point {
    NSMutableArray *candidates = [NSMutableArray arrayWithArray:[self windows]];
    NSWindow *documentWindow = [[self objectsView] window];
    if (documentWindow) [candidates addObject:documentWindow];
    for (DSMenuEditor *editor in [self menuEditors]) [candidates addObjectsFromArray:[editor windows]];

    NSInteger number = [NSWindow windowNumberAtPoint:point belowWindowWithWindowNumber:0];
    NSWindow *window = number > 0 ? [NSApp windowWithWindowNumber:number] : nil;
    if (window && [candidates indexOfObjectIdenticalTo:window] != NSNotFound) return window;

    for (NSWindow *w in [NSApp orderedWindows]) {
        if ([w isVisible] && NSPointInRect(point, [w frame]) &&
            [candidates indexOfObjectIdenticalTo:w] != NSNotFound) {
            return w;
        }
    }
    for (NSWindow *w in candidates) {
        if ([w isVisible] && NSPointInRect(point, [w frame])) return w;
    }
    return nil;
}

- (id)objectAtScreenPoint:(NSPoint)point rect:(NSRect *)rect {
    NSWindow *window = [self _windowAtScreenPoint:point];
    if (!window) return nil;
    NSPoint base = [window convertScreenToBase:point];
    id object = nil;

    DSObjectsView *icons = [self objectsView];
    for (DSMenuEditor *editor in [self menuEditors]) {
        if ([[editor windows] indexOfObjectIdenticalTo:window] != NSNotFound) {
            object = [editor objectAtWindowPoint:base inWindow:window];
            if (object && rect) *rect = [self screenRectForObject:object];
            return object;
        }
    }
    if (window == [icons window]) {
        object = [icons objectAtPoint:[icons convertPoint:base fromView:nil]];
    } else {
        DSEditorOverlay *overlay = [self overlayForWindow:window];
        NSPoint p = [overlay convertPoint:base fromView:nil];
        if (overlay && NSPointInRect(p, [overlay bounds])) {
            object = [overlay selectedPartAtPoint:p] ?:
                     [self connectableObjectFor:[overlay designViewAtPoint:p]] ?: window;
        } else {
            object = window;    // the title bar
        }
    }
    if (object && rect) *rect = [self screenRectForObject:object];
    return object;
}

#pragma mark - Selection and changes

- (NSArray *)selection {
    return _selection;
}

- (void)setSelection:(NSArray *)objects {
    NSArray *old = _selection;
    _selection = [objects copy] ?: @[];
    // By identity: menu items with the same title are equal.
    BOOL same = [old count] == [_selection count];
    for (NSUInteger i = 0; same && i < [old count]; i++) same = old[i] == _selection[i];
    if (same) return;
    for (id object in _selection) {
        if ([self nameForObject:object] || ![self viewOfPart:object]) continue;
        [self _registerObject:object];
    }
    if (_pendingSource && !([_selection count] == 1 && _selection[0] == _pendingSource)) {
        [self setPendingConnectionFrom:nil to:nil];
    }
    for (NSWindow *window in [self windows]) {
        [[self overlayForWindow:window] setNeedsDisplay:YES];
    }
    [self makeActive];
    // The Font panel shows the font of what is selected (see -changeFont:).
    NSFont *font = nil;
    NSUInteger fonts = 0;
    for (id object in _selection) {
        NSFont *f = DSFontOfObject(object);
        if (!f) continue;
        if (!font) font = f;
        if (![f isEqual:font]) fonts++;
    }
    if (font) [[NSFontManager sharedFontManager] setSelectedFont:font isMultiple:fonts > 0];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSSelectionDidChangeNotification object:self];
}

- (void)objectDidChange:(id)object {
    // The font or the alignment of a formatted text may have changed.
    if ([object isKindOfClass:[NSMatrix class]]) {
        for (NSCell *cell in [object cells]) [DSFormatters updateStyleOfObject:cell];
    } else {
        [DSFormatters updateStyleOfObject:object];
    }
    NSView *view = [self viewOfPart:object];
    if (view) {
        [view setNeedsDisplay:YES];
        [[self overlayForWindow:[view window]] setNeedsDisplay:YES];
    } else if ([object isKindOfClass:[NSMatrix class]] || [object isKindOfClass:[NSPopUpButton class]] ||
               [object isKindOfClass:[NSScrollView class]]) {
        [self forgetRemovedParts];
    }
    if ([object isKindOfClass:[NSView class]]) {
        // A pane that was moved or resized: the panes always fill the split view.
        if ([[object superview] isKindOfClass:[NSSplitView class]]) {
            [(NSSplitView *)[object superview] adjustSubviews];
        }
        [object setNeedsDisplay:YES];
        [[object superview] setNeedsDisplay:YES];
        [[self overlayForWindow:[object window]] setNeedsDisplay:YES];
    } else if ([object isKindOfClass:[NSWindow class]]) {
        [[object contentView] setNeedsDisplay:YES];
    }
    [self updateChangeCount:NSChangeDone];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSObjectDidChangeNotification object:self
                    userInfo:@{ DSChangedObjectKey : object }];
}

- (void)_contentsChanged {
    [self updateChangeCount:NSChangeDone];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSDocumentContentsDidChangeNotification object:self];
}

@end

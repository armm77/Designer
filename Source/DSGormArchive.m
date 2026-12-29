/*
   Project: Designer
   Module:  DSGormArchive

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSGormArchive.h"
#import "DSDocument.h"
#import "DSPlaceholders.h"
#import "DSEditorOverlay.h"
#import <GNUstepGUI/GSGormLoading.h>
#import <GNUstepGUI/GSNibLoading.h>   // NSIBHelpConnector
#import <objc/runtime.h>

@interface DSDocument (DSLoading)
- (void)_registerResources;
- (void)_setName:(NSString *)name forObject:(id)object;
- (void)_adoptTopLevelObject:(id)object;
- (void)_adoptHelpTopic:(NSString *)topic forObject:(id)object;
- (void)_adoptDesignValue:(id)value forKey:(NSString *)key ofWindow:(NSWindow *)window;
@end

// ── Loading for editing ───────────────────────────────────────────────────────
// While Designer decodes a document, class swappers must create the archived
// superclass (NSWindow, NSButton…) instead of the custom class, which is not
// linked into Designer. GSClassSwapper asks -isInInterfaceBuilder.

static BOOL gDSLoadingForEditing = NO;

@interface GSClassSwapper (DSEditing)
- (BOOL)isInInterfaceBuilder;
@end

static char kAutoPositionKey;

@implementation NSWindow (DSAutoPosition)
- (unsigned int)autoPositionMask {
    NSNumber *mask = objc_getAssociatedObject(self, &kAutoPositionKey);
    return mask ? [mask unsignedIntValue] : (GSWindowMaxXMargin | GSWindowMinYMargin);
}
- (void)setAutoPositionMask:(unsigned int)mask {
    objc_setAssociatedObject(self, &kAutoPositionKey, @(mask), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

@implementation GSClassSwapper (DSEditing)
- (BOOL)isInInterfaceBuilder { return gDSLoadingForEditing; }
@end

/// Records the custom class of every object created by a class swapper:
/// the swapper replaces itself with the new object through this method.
void DSReflectScrollers(NSView *view) {
    if ([view isKindOfClass:[NSScrollView class]]) {
        [(NSScrollView *)view reflectScrolledClipView:[(NSScrollView *)view contentView]];
    }
    for (NSView *subview in [view subviews]) DSReflectScrollers(subview);
}

// Saved in the place of an image that is not here: only its name.
@interface DSImageName : NSObject <NSCoding>
@property (nonatomic, copy) NSString *name;
@end

@implementation DSImageName
- (Class)classForCoder { return [NSImage class]; }
- (Class)classForArchiver { return [NSImage class]; }
- (id)initWithCoder:(NSCoder *)coder { return nil; }
- (void)encodeWithCoder:(NSCoder *)coder {
    BOOL byName = YES;
    [coder encodeValueOfObjCType:@encode(BOOL) at:&byName];
    [coder encodeObject:_name];
}
@end

@interface DSUnarchiver : NSUnarchiver
@property (nonatomic, readonly) NSMapTable *windowTemplates;  // window → its template
@property (nonatomic, readonly) NSMapTable *swappedClasses;  // object → class name
@end

@implementation DSUnarchiver

- (id)initForReadingWithData:(NSData *)data {
    if ((self = [super initForReadingWithData:data])) {
        _swappedClasses = DSIdentityMapTable();
        _windowTemplates = DSIdentityMapTable();
    }
    return self;
}

- (void)replaceObject:(id)anObject withObject:(id)replacement {
    if ([anObject isKindOfClass:[GSClassSwapper class]] && replacement) {
        NSString *className = [(GSClassSwapper *)anObject className];
        if (className) [_swappedClasses setObject:className forKey:replacement];
        // It has not read its own values yet.
        if ([anObject isKindOfClass:[GSWindowTemplate class]]) [_windowTemplates setObject:anObject forKey:replacement];
    }
    [super replaceObject:anObject withObject:replacement];
}

@end

static NSError *DSArchiveError(NSString *message) {
    return [NSError errorWithDomain:@"DesignerErrorDomain" code:1
                           userInfo:@{ NSLocalizedDescriptionKey : message }];
}

@implementation DSGormArchive

#pragma mark - Writing

// The archived name of an object; placeholders use their reserved names.
static NSString *const DSToolTipHelpKey = @"NSToolTipHelpKey";

+ (NSString *)_archiveNameForObject:(id)object document:(DSDocument *)document {
    if (object == document.owner) return DSOwnerName;
    if (object == document.firstResponder) return DSFirstResponderName;
    return [document nameForObject:object];
}

// Child → parent records, as Gorm writes them (the loader ignores them).
+ (void)_addHierarchyOfView:(NSView *)view parentName:(NSString *)parentName
                   document:(DSDocument *)document into:(NSMutableArray *)connections {
    NSString *name = [document nameForObject:view];
    if (!name) return;
    NSNibConnector *c = [[NSNibConnector alloc] init];
    [c setSource:name];
    [c setDestination:parentName];
    [connections addObject:c];
    for (NSView *subview in [document designSubviewsOfView:view]) {
        [self _addHierarchyOfView:subview parentName:name document:document into:connections];
    }
}

+ (Class)_templateClassForView:(NSView *)view {
    if ([view isKindOfClass:[NSTextView class]]) return [GSTextViewTemplate class];
    if ([view isKindOfClass:[NSText class]]) return [GSTextTemplate class];
    if ([view isKindOfClass:[NSControl class]]) return [GSControlTemplate class];
    return [GSViewTemplate class];
}

+ (void)_collectViewsOfView:(NSView *)view document:(DSDocument *)document
                       into:(NSMutableArray *)views {
    if (!view) return;
    [views addObject:view];
    for (NSView *subview in [document designSubviewsOfView:view]) {
        [self _collectViewsOfView:subview document:document into:views];
    }
}

+ (NSData *)objectsDataForDocument:(DSDocument *)document error:(NSError **)error {
    GSNibContainer *container = [[GSNibContainer alloc] init];
    NSMutableDictionary *nameTable = [container nameTable];
    NSMutableArray *connections = [container connections];
    NSArray<NSWindow *> *windows = [document windows];

    // Name table: every named object; File's Owner is stored as its class.
    nameTable[DSOwnerName] = [document.owner className];
    NSMutableArray *allViews = [NSMutableArray array];
    for (id object in [document topLevelObjects]) {
        if ([object isKindOfClass:[DSPlaceholder class]]) continue;
        NSString *name = [document nameForObject:object];
        if (!name) continue;
        nameTable[name] = object;
        [[container topLevelObjects] addObject:object];

        NSNibConnector *c = [[NSNibConnector alloc] init];
        [c setSource:name];
        [c setDestination:DSOwnerName];
        [connections addObject:c];

        if ([object isKindOfClass:[NSWindow class]]) {
            NSView *contentView = [object contentView];
            [self _collectViewsOfView:contentView document:document into:allViews];
            [self _addHierarchyOfView:contentView parentName:name
                             document:document into:connections];
        }
    }
    // Every other named object (views, cells, menu items) keeps its name.
    NSDictionary *named = [document namedObjects];
    for (NSString *name in named) {
        id object = named[name];
        if ([object isKindOfClass:[DSPlaceholder class]]) continue;
        nameTable[name] = object;
    }

    // Visible windows are ordered front at load time; the others are deferred.
    for (NSWindow *window in windows) {
        if ([document isVisibleAtLaunch:window]) [[container visibleWindows] addObject:window];
        else [[container deferredWindows] addObject:window];
    }

    // Outlets and actions.
    for (DSConnection *connection in document.connections) {
        NSString *source = [self _archiveNameForObject:connection.source document:document];
        NSString *destination = [self _archiveNameForObject:connection.destination
                                                   document:document];
        if (!source || !destination) continue;
        NSNibConnector *c = connection.isAction ? [[NSNibControlConnector alloc] init]
                                                : [[NSNibOutletConnector alloc] init];
        [c setSource:source];
        [c setDestination:destination];
        [c setLabel:connection.label];
        [connections addObject:c];
    }

    // Tool tips and help topics, as Gorm and Interface Builder: a help
    // connector to the object, its file the help topic (or the tool tip key)
    // and its marker the tool tip, which GNUstep sets when it loads.
    for (NSString *name in [[nameTable allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        id object = nameTable[name];
        NSString *tip = [object respondsToSelector:@selector(toolTip)] ? [object toolTip] : nil;
        NSString *topic = [document helpTopicForObject:object];
        if (![tip length] && ![topic length]) continue;
        NSIBHelpConnector *c = [[NSIBHelpConnector alloc] init];
        [c setDestination:name];
        [c setFile:[topic length] ? topic : DSToolTipHelpKey];
        [c setMarker:[tip length] ? tip : nil];
        [connections addObject:c];
    }

    // Archive. Windows and custom-class views are wrapped in templates; the
    // editing overlays are detached and the windows get their design values.
    NSMutableData *data = [NSMutableData data];
    NSArchiver *archiver = [[NSArchiver alloc] initForWritingWithMutableData:data];
    NSMutableArray *templates = [NSMutableArray array];

    for (NSWindow *window in windows) {
        NSString *className = [document classNameForObject:window];
        NSString *superName = NSStringFromClass([window class]);
        GSWindowTemplate *t = [[GSWindowTemplate alloc] initWithObject:window
                                                             className:className
                                                        superClassName:superName];
        [t setDeferFlag:[[document designValueForKey:@"deferred" ofWindow:window] boolValue]];
        [t setAutoPositionMask:[[document designValueForKey:@"autoPosition"
                                                   ofWindow:window] unsignedIntValue]];
        [archiver replaceObject:window withObject:t];
        [templates addObject:t];
        if (![className isEqualToString:superName]) {
            [container customClasses][[document nameForObject:window]] = className;
        }
    }
    for (NSView *view in allViews) {
        NSString *custom = [document customClassForObject:view];
        if (!custom) continue;
        Class templateClass = [self _templateClassForView:view];
        id t = [[templateClass alloc] initWithObject:view className:custom
                                      superClassName:NSStringFromClass([view class])];
        [archiver replaceObject:view withObject:t];
        [templates addObject:t];
        [container customClasses][[document nameForObject:view]] = custom;
    }

    for (NSImage *image in [DSDocument missingImages]) {
        DSImageName *name = [[DSImageName alloc] init];
        name.name = [image name];
        [archiver replaceObject:image withObject:name];
        [templates addObject:name];
    }
    // These could be saved by their name too, and the interface has the image.
    for (NSImage *image in [DSDocument filledImages]) {
        NSImage *whole = [[NSImage alloc] initWithSize:[image size]];
        [whole addRepresentations:[image representations]];
        [archiver replaceObject:image withObject:whole];
        [templates addObject:whole];
    }

    NSMutableArray *editState = [NSMutableArray array];
    for (NSWindow *window in windows) {
        [editState addObject:@[ @([window isReleasedWhenClosed]), @([window hidesOnDeactivate]),
                                @([window backingType]) ]];
        NSNumber *backing = [document designValueForKey:@"backingType" ofWindow:window];
        if (backing) [window setBackingType:(NSBackingStoreType)[backing integerValue]];
        [window setReleasedWhenClosed:
            [[document designValueForKey:@"releasedWhenClosed" ofWindow:window] boolValue]];
        [window setHidesOnDeactivate:
            [[document designValueForKey:@"hidesOnDeactivate" ofWindow:window] boolValue]];
        [window setOneShot:[[document designValueForKey:@"oneShot" ofWindow:window] boolValue]];
        [[document overlayForWindow:window] detach];
    }

    BOOL ok = YES;
    @try {
        [archiver encodeRootObject:container];
    } @catch (NSException *e) {
        ok = NO;
        if (error) *error = DSArchiveError([NSString stringWithFormat:
            @"The interface could not be archived: %@", [e reason]]);
    }

    [windows enumerateObjectsUsingBlock:^(NSWindow *window, NSUInteger i, BOOL *stop) {
        [window setReleasedWhenClosed:[editState[i][0] boolValue]];
        [window setHidesOnDeactivate:[editState[i][1] boolValue]];
        [window setBackingType:(NSBackingStoreType)[editState[i][2] integerValue]];
        [[document overlayForWindow:window] attach];
    }];
    return ok ? data : nil;
}

+ (NSData *)_classesDataForDocument:(DSDocument *)document {
    NSMutableDictionary *classes = [document.classes mutableCopy];
    classes[@"## Comment"] = @"Do NOT change this file, Designer maintains it";
    if (!classes[@"FirstResponder"]) {
        classes[@"FirstResponder"] = @{ @"Actions" : @[], @"Super" : @"NSObject" };
    }
    NSString *errorString = nil;
    return [NSPropertyListSerialization dataFromPropertyList:classes
                                                      format:NSPropertyListOpenStepFormat
                                            errorDescription:&errorString];
}

+ (NSFileWrapper *)fileWrapperForDocument:(DSDocument *)document error:(NSError **)error {
    NSData *objects = [self objectsDataForDocument:document error:error];
    if (!objects) return nil;
    NSData *classes = [self _classesDataForDocument:document];

    NSFileWrapper *wrapper = [[NSFileWrapper alloc] initDirectoryWithFileWrappers:@{}];
    [wrapper addRegularFileWithContents:objects preferredFilename:@"objects.gorm"];
    if (classes) [wrapper addRegularFileWithContents:classes preferredFilename:@"data.classes"];
    for (NSString *fileName in document.resources) {
        [wrapper addRegularFileWithContents:document.resources[fileName] preferredFilename:fileName];
    }
    return wrapper;
}

#pragma mark - Reading

+ (id)_objectForArchiveName:(NSString *)name document:(DSDocument *)document {
    if ([name isEqualToString:DSOwnerName]) return document.owner;
    if ([name isEqualToString:DSFirstResponderName]) return document.firstResponder;
    return [document objectForName:name];
}

+ (BOOL)readDocument:(DSDocument *)document fromFileWrapper:(NSFileWrapper *)wrapper
               error:(NSError **)error {
    NSDictionary *files = [wrapper fileWrappers];
    // Images and sounds first: archived objects refer to them by name.
    for (NSString *fileName in files) {
        if ([DSDocument isImageFile:fileName] || [DSDocument isSoundFile:fileName]) {
            NSData *contents = [files[fileName] regularFileContents];
            if (contents) document.resources[fileName] = contents;
        }
    }
    [document _registerResources];
    NSData *objects = [files[@"objects.gorm"] regularFileContents];
    if (!objects && [wrapper isRegularFile]) objects = [wrapper regularFileContents];
    if (!objects) {
        if (error) *error = DSArchiveError(@"objects.gorm is missing.");
        return NO;
    }

    GSNibContainer *container = nil;
    DSUnarchiver *unarchiver = nil;
    gDSLoadingForEditing = YES;
    @try {
        unarchiver = [[DSUnarchiver alloc] initForReadingWithData:objects];
        [unarchiver decodeClassName:@"GSNibItem" asClassName:@"DSObjectProxy"];
        [unarchiver decodeClassName:@"GSCustomView" asClassName:@"DSCustomView"];
        container = [unarchiver decodeObject];
    } @catch (NSException *e) {
        if (error) *error = DSArchiveError([NSString stringWithFormat:
            @"The interface could not be read: %@", [e reason]]);
        container = nil;
    } @finally {
        gDSLoadingForEditing = NO;
    }
    if (![container isKindOfClass:[GSNibContainer class]]) {
        if (error && !*error) *error = DSArchiveError(@"objects.gorm has no interface container.");
        return NO;
    }

    NSDictionary *nameTable = [container nameTable];
    id ownerClass = nameTable[DSOwnerName];
    if ([ownerClass isKindOfClass:[NSString class]]) document.owner.className = ownerClass;

    // Names first, so that top-level objects and their views keep them. Gorm
    // gives some menus two names, and the loader needs the special one: it goes
    // last, to be the one that stays.
    NSMutableArray *names = [[[nameTable allKeys]
        sortedArrayUsingSelector:@selector(compare:)] mutableCopy];
    for (NSString *name in @[ @"NSWindowsMenu", @"NSServicesMenu", @"NSRecentDocumentsMenu",
                              DSMainMenuName ]) {
        if (!nameTable[name]) continue;
        [names removeObject:name];
        [names addObject:name];
    }
    for (NSString *name in names) {
        if ([name isEqualToString:DSOwnerName] || [name isEqualToString:DSFirstResponderName]) {
            continue;
        }
        id object = nameTable[name];
        if ([object isKindOfClass:[NSString class]]) continue;
        [document _setName:name forObject:object];
    }

    // Top-level objects, windows first, each group sorted by name.
    NSMutableArray *topLevel = [[[container topLevelObjects] allObjects] mutableCopy];
    id mainMenu = nameTable[DSMainMenuName];
    if (mainMenu && [topLevel indexOfObjectIdenticalTo:mainMenu] == NSNotFound) {
        [topLevel addObject:mainMenu];
    }
    [topLevel sortUsingComparator:^NSComparisonResult(id a, id b) {
        BOOL wa = [a isKindOfClass:[NSWindow class]], wb = [b isKindOfClass:[NSWindow class]];
        if (wa != wb) return wa ? NSOrderedAscending : NSOrderedDescending;
        NSString *na = [document nameForObject:a] ?: @"", *nb = [document nameForObject:b] ?: @"";
        return [na compare:nb];
    }];
    for (id object in topLevel) {
        if (![document nameForObject:object]) continue;
        [document _adoptTopLevelObject:object];
    }
    for (NSWindow *window in [container visibleWindows]) {
        if ([window isKindOfClass:[NSWindow class]]) {
            [document setVisibleAtLaunch:YES forWindow:window];
        }
    }

    for (NSWindow *window in unarchiver.windowTemplates) {
        [document _adoptDesignValue:@([[unarchiver.windowTemplates objectForKey:window] deferFlag])
                            forKey:@"deferred" ofWindow:window];
    }

    // Custom classes of windows and views.
    NSMapTable *swapped = unarchiver.swappedClasses;
    for (id object in swapped) {
        [document setCustomClass:[swapped objectForKey:object] forObject:object];
    }
    NSDictionary *customClasses = [container customClasses];
    for (NSString *name in customClasses) {
        id object = [document objectForName:name];
        if (object) [document setCustomClass:customClasses[name] forObject:object];
    }

    // Outlets and actions; plain connectors only describe the hierarchy.
    // They may use the other name of an object that had two.
    for (NSNibConnector *c in [container connections]) {
        if ([c isKindOfClass:[NSIBHelpConnector class]]) {
            NSIBHelpConnector *help = (NSIBHelpConnector *)c;
            id object = [self _objectForArchiveName:[c destination] document:document] ?:
                nameTable[[c destination]];
            id file = [help file], marker = [help marker];
            BOOL tipOnly = !file || [file isEqual:DSToolTipHelpKey];
            if ([marker isKindOfClass:[NSString class]] && [marker length] &&
                ![marker isEqual:DSToolTipHelpKey] &&
                [object respondsToSelector:@selector(setToolTip:)]) {
                [object setToolTip:marker];
            }
            if (object && !tipOnly && [file isKindOfClass:[NSString class]]) {
                [document _adoptHelpTopic:file forObject:object];
            }
            continue;
        }
        BOOL isAction = [c isKindOfClass:[NSNibControlConnector class]];
        BOOL isOutlet = [c isKindOfClass:[NSNibOutletConnector class]];
        if (!isAction && !isOutlet) continue;
        id source = [self _objectForArchiveName:[c source] document:document] ?:
                nameTable[[c source]];
        id destination = [self _objectForArchiveName:[c destination] document:document] ?:
                nameTable[[c destination]];
        if (!source || !destination || ![c label]) continue;
        [document.connections addObject:[DSConnection connectionWithSource:source
                                                                destination:destination
                                                                      label:[c label]
                                                                     action:isAction]];
    }

    // Custom class definitions.
    NSData *classesData = [files[@"data.classes"] regularFileContents];
    if (classesData) {
        id plist = [NSPropertyListSerialization propertyListWithData:classesData
                                                             options:NSPropertyListMutableContainersAndLeaves
                                                              format:NULL error:NULL];
        if ([plist isKindOfClass:[NSDictionary class]]) {
            [document.classes addEntriesFromDictionary:plist];
            [document.classes removeObjectForKey:@"## Comment"];
        }
    }

    [document setSelection:@[]];
    return YES;
}

+ (BOOL)loadDocumentForTesting:(DSDocument *)document
                         owner:(id)owner
               topLevelObjects:(NSMutableArray *)topLevelObjects
                         error:(NSError **)error {
    NSData *data = [self objectsDataForDocument:document error:error];
    if (!data) return NO;

    GSNibContainer *container = nil;
    gDSLoadingForEditing = YES;     // keep unlinked custom classes as their superclass
    @try {
        NSUnarchiver *unarchiver = [[NSUnarchiver alloc] initForReadingWithData:data];
        [unarchiver decodeClassName:@"GSNibItem" asClassName:@"DSTestNibItem"];
        [unarchiver decodeClassName:@"GSCustomView" asClassName:@"DSCustomView"];
        container = [unarchiver decodeObject];
    } @catch (NSException *e) {
        if (error) *error = DSArchiveError([NSString stringWithFormat:
            @"The interface could not be loaded: %@", [e reason]]);
        container = nil;
    } @finally {
        gDSLoadingForEditing = NO;
    }
    if (![container isKindOfClass:[GSNibContainer class]]) {
        if (error && !*error) *error = DSArchiveError(@"The interface has no container.");
        return NO;
    }
    @try {
        [container awakeWithContext:@{ NSNibOwner : owner,
                                       NSNibTopLevelObjects : topLevelObjects }];
    } @catch (NSException *e) {
        if (error) *error = DSArchiveError([NSString stringWithFormat:
            @"The interface could not be started: %@", [e reason]]);
        return NO;
    }
    for (id object in topLevelObjects) {
        if ([object isKindOfClass:[NSWindow class]]) DSReflectScrollers([object contentView]);
        else if ([object isKindOfClass:[NSView class]]) DSReflectScrollers(object);
    }
    return YES;
}

@end

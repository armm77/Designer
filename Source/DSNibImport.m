/*
   Project: Designer
   Module:  DSNibImport

   Copyright (C) 2020-2026 Andres Morales

   Reads the interfaces made by the Interface Builder of OPENSTEP 4 (.nib).

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSNibImport.h"
#import "DSTypedStream.h"
#import "DSDocument.h"
#import "DSGormArchive.h"
#import "DSPlaceholders.h"
#import <GNUstepGUI/GSNibLoading.h>

@interface DSDocument (DSImporting)
- (void)_registerObject:(id)object;
- (void)_registerResources;
- (void)_adoptHelpTopic:(NSString *)topic forObject:(id)object;
@end

// The flags of the classes are those of the headers of OPENSTEP 4.2. The first
// of a structure is the highest bit.
static BOOL DSBit(uint32_t flags, int bit) { return flags >> bit & 1; }

static NSTextAlignment DSAlignment(NSInteger old) {
    switch (old) {
        case 1: return NSRightTextAlignment;
        case 2: return NSCenterTextAlignment;
        case 3: return NSJustifiedTextAlignment;
        case 4: return NSNaturalTextAlignment;
    }
    return NSLeftTextAlignment;
}

/// Takes in order what an object wrote.
@interface DSGroupReader : NSObject
- (instancetype)initWithObject:(DSArchivedObject *)object;
/// The values of the next group, that must have these types.
- (NSArray *)take:(NSString *)types;
/// The next group if it has these types, or nil.
- (nullable NSArray *)takeIf:(NSString *)types;
@end

@implementation DSGroupReader {
    DSArchivedObject *_object;
    NSUInteger _next;
}
- (instancetype)initWithObject:(DSArchivedObject *)object {
    if ((self = [super init])) _object = object;
    return self;
}
- (NSArray *)takeIf:(NSString *)types {
    if (_next >= [_object.groups count] || ![_object.groups[_next].types isEqualToString:types]) return nil;
    return _object.groups[_next++].values;
}
- (NSArray *)take:(NSString *)types {
    NSArray *values = [self takeIf:types];
    if (!values) {
        [NSException raise:NSInvalidUnarchiveOperationException
                    format:@"an object %@ is not as in OPENSTEP 4.2.", _object.className];
    }
    return values;
}
@end

@implementation DSNibImport {
    DSDocument *_document;
    NSMutableArray<NSString *> *_notes;
    NSMapTable *_made;       // archived object → object of the interface
    NSMapTable *_custom;     // object → name of its own class
    NSMutableSet *_popUpMenus;
    NSMutableArray<NSString *> *_lostImages;
    DSArchivedObject *_owner;
}

+ (BOOL)readNibAtPath:(NSString *)path into:(DSDocument *)document
                notes:(NSMutableArray<NSString *> *)notes problem:(NSString **)problem {
    NSFileManager *manager = [NSFileManager defaultManager];
    BOOL isFolder = NO;
    [manager fileExistsAtPath:path isDirectory:&isFolder];
    NSData *objects = [NSData dataWithContentsOfFile:isFolder ? [path stringByAppendingPathComponent:@"objects.nib"] : path];
    if (!objects) {
        BOOL isNew = [manager fileExistsAtPath:[path stringByAppendingPathComponent:@"keyedobjects.nib"]];
        *problem = isNew ? @"It is an interface of Mac OS X; only those of OPENSTEP can be read."
                         : @"Its objects.nib could not be read.";
        return NO;
    }
    if (isFolder) {
        // The images and sounds first: the objects have only their names.
        for (NSString *file in [manager contentsOfDirectoryAtPath:path error:NULL]) {
            if (![DSDocument isImageFile:file] && ![DSDocument isSoundFile:file]) continue;
            NSData *data = [NSData dataWithContentsOfFile:[path stringByAppendingPathComponent:file]];
            if (data) document.resources[file] = data;
        }
        [document _registerResources];
        NSString *classes = [path stringByAppendingPathComponent:@"data.classes"];
        [self _readClasses:[NSData dataWithContentsOfFile:classes] into:document];
    }
    NSString *why = nil;
    DSArchivedObject *root = [DSTypedStream rootOfData:objects problem:&why];
    if (root && ![root isKindOf:@"NSIBObjectData"]) {
        root = nil;
        why = @"it has no interface.";
    }
    if (!root) {
        *problem = [@"It could not be read: " stringByAppendingString:why ?: @""];
        return NO;
    }
    DSNibImport *import = [[self alloc] init];
    import->_document = document;
    import->_notes = notes;
    import->_made = DSIdentityMapTable();
    import->_custom = DSIdentityMapTable();
    import->_popUpMenus = [NSMutableSet set];
    import->_lostImages = [NSMutableArray array];
    @try {
        [import _readRoot:root];
    } @catch (NSException *exception) {
        *problem = [@"It could not be read: " stringByAppendingString:[exception reason] ?: @""];
        return NO;
    }
    NSUInteger lost = [import->_lostImages count];
    if (lost) {
        NSUInteger named = MIN(lost, 6);
        NSString *names = [[import->_lostImages subarrayWithRange:NSMakeRange(0, named)] componentsJoinedByString:@", "];
        if (lost > named) names = [names stringByAppendingFormat:@" and %lu more", (unsigned long)(lost - named)];
        [notes addObject:[NSString stringWithFormat:@"These images are not in it, add them to the interface or to the project: %@.", names]];
    }
    return YES;
}

- (void)_note:(NSString *)note { if (![_notes containsObject:note]) [_notes addObject:note]; }

#pragma mark Classes

// { Name = { ACTIONS = ("ok:") or { ok = id }; OUTLETS = ...; SUPERCLASS = ...; } }
static NSArray *DSNamesIn(id list, BOOL actions) {
    if ([list isKindOfClass:[NSDictionary class]]) list = [[list allKeys] sortedArrayUsingSelector:@selector(compare:)];
    if (![list isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *name in list) {
        if (![name isKindOfClass:[NSString class]]) continue;
        [names addObject:actions && ![name hasSuffix:@":"] ? [name stringByAppendingString:@":"] : name];
    }
    return names;
}

+ (void)_readClasses:(NSData *)data into:(DSDocument *)document {
    if (!data) return;
    // The file has the definitions without the braces of a dictionary.
    NSMutableData *whole = [NSMutableData dataWithBytes:"{\n" length:2];
    [whole appendData:data];
    [whole appendBytes:"\n}" length:2];
    NSDictionary *old = [NSPropertyListSerialization propertyListWithData:whole options:0 format:NULL error:NULL]
        ?: [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    if (![old isKindOfClass:[NSDictionary class]]) return;
    for (NSString *name in old) {
        NSDictionary *class = old[name];
        if (![class isKindOfClass:[NSDictionary class]]) continue;
        NSString *above = class[@"SUPERCLASS"];
        if (![above isKindOfClass:[NSString class]] || [above isEqualToString:@"Object"]) above = @"NSObject";
        NSMutableDictionary *new = [NSMutableDictionary dictionary];
        new[@"Super"] = above;
        new[@"Actions"] = [DSNamesIn(class[@"ACTIONS"], YES) mutableCopy];
        if (![name isEqualToString:@"FirstResponder"]) new[@"Outlets"] = [DSNamesIn(class[@"OUTLETS"], NO) mutableCopy];
        document.classes[name] = new;
    }
}

#pragma mark Values

static id DSObject(id value) { return value == [NSNull null] ? nil : value; }

- (NSString *)_string:(id)value {
    if ([value isKindOfClass:[NSString class]]) return value;
    if (![value isKindOfClass:[DSArchivedObject class]]) return nil;
    DSArchivedObject *object = value;
    if ([object isKindOf:@"NSAttributedString"]) return [self _string:[object.groups firstObject].values[0]];
    if (![object isKindOf:@"NSString"]) return nil;
    NSData *data = [[object.groups firstObject].values firstObject];
    if (![data isKindOfClass:[NSData class]]) return nil;
    return DSArchivedText(data);
}

- (NSArray *)_array:(id)value {
    NSMutableArray *objects = [NSMutableArray array];
    if (![value isKindOfClass:[DSArchivedObject class]]) return objects;
    for (DSArchivedGroup *group in ((DSArchivedObject *)value).groups) {
        if (![group.types hasPrefix:@"@"]) continue;
        for (id object in group.values) if (DSObject(object)) [objects addObject:object];
    }
    return objects;
}

// Two numbers or three and the name in bytes, the size and four marks.
- (NSFont *)_font:(id)value {
    if (![value isKindOfClass:[DSArchivedObject class]] || ![value isKindOf:@"NSFont"]) return nil;
    NSFont *font = [_made objectForKey:value];
    if (font) return font;
    NSData *bytes = nil;
    CGFloat size = 12;
    for (DSArchivedGroup *group in ((DSArchivedObject *)value).groups) {
        if ([group.types hasPrefix:@"["]) bytes = group.values[0];
        if ([group.types isEqualToString:@"f"]) size = [group.values[0] doubleValue];
    }
    NSString *name = @"Helvetica";
    // The length of the name is the last number before it; some have a 0 first.
    NSUInteger start = [bytes length] > 12 && *(const uint32_t *)[bytes bytes] == 0 ? 12 : 8;
    if ([bytes length] > start) {
        const char *text = (const char *)[bytes bytes] + start;
        name = [[NSString alloc] initWithBytes:text length:strnlen(text, [bytes length] - start) encoding:NSASCIIStringEncoding];
    }
    if ([name isEqualToString:@"Helvetica"]) font = [NSFont systemFontOfSize:size];
    else if ([name isEqualToString:@"Helvetica-Bold"]) font = [NSFont boldSystemFontOfSize:size];
    else font = [NSFont fontWithName:name size:size];
    if (!font) {
        NSString *lower = [name lowercaseString];
        BOOL fixed = [lower hasPrefix:@"ohlfs"] || [lower hasPrefix:@"courier"];
        font = fixed ? [NSFont userFixedPitchFontOfSize:size]
             : [lower rangeOfString:@"bold"].length ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
        [self _note:[NSString stringWithFormat:@"The font %@ is not here: another one is used.", name]];
    }
    [_made setObject:font forKey:value];
    return font;
}

- (NSColor *)_color:(id)value {
    if (![value isKindOfClass:[DSArchivedObject class]] || ![value isKindOf:@"NSColor"]) return nil;
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:value];
    int kind = [[reader take:@"c"][0] intValue];
    if (kind == 6) {
        NSArray *v = [reader take:@"@@@"];
        NSString *list = [self _string:v[0]], *name = [self _string:v[1]];
        NSColor *color = [list isEqualToString:@"System"]
            ? [NSColor colorWithCatalogName:list colorName:name] : nil;
        if (color && ![color colorUsingColorSpaceName:NSCalibratedRGBColorSpace]) color = nil;
        return color ?: [self _color:v[2]];
    }
    NSArray *v = [reader takeIf:@"ff"];
    CGFloat c[5] = { 0 };
    if (v) return [NSColor colorWithCalibratedWhite:[v[0] doubleValue] alpha:[v[1] doubleValue]];
    v = [reader takeIf:@"ffff"] ?: [reader takeIf:@"fffff"];
    for (NSUInteger i = 0; i < [v count]; i++) c[i] = [v[i] doubleValue];
    if ([v count] == 4) return [NSColor colorWithCalibratedRed:c[0] green:c[1] blue:c[2] alpha:c[3]];
    if ([v count] == 5) return [NSColor colorWithDeviceCyan:c[0] magenta:c[1] yellow:c[2] black:c[3] alpha:c[4]];
    return nil;
}

// An image is kept by its name.
- (NSImage *)_image:(id)value {
    if (![value isKindOfClass:[DSArchivedObject class]]) return nil;
    DSArchivedObject *object = value;
    NSImage *image = [_made objectForKey:object];
    if (image) return image;
    NSString *name = nil;
    if ([object isKindOf:@"NSCustomResource"]) {
        NSArray *v = [object.groups firstObject].values;
        if (![[self _string:v[0]] isEqualToString:@"NSImage"]) return nil;
        name = [self _string:v[1]];
    } else if ([object isKindOf:@"NSImage"]) {
        name = [self _string:[[object.groups firstObject].values firstObject]];
        if (![name length]) {
            for (DSArchivedGroup *group in object.groups) {
                NSString *path = [group.types isEqualToString:@"@"] ? [self _string:group.values[0]] : nil;
                if ([path length]) name = [[path lastPathComponent] stringByDeletingPathExtension];
            }
        }
    }
    if (![name length]) {
        if ([object isKindOf:@"NSImage"]) [self _note:@"An image without a name was left out."];
        return nil;
    }
    // The arrows and marks that AppKit draws have other names here.
    NSDictionary *here = @{ @"NXreturnSign" : @"NSReturnSign", @"NXReturnSign" : @"NSReturnSign",
                            @"NXswitch" : @"NSSwitch", @"NXswitchH" : @"NSHighlightedSwitch",
                            @"NXradio" : @"NSRadioButton", @"NXradioH" : @"NSHighlightedRadioButton" };
    image = [NSImage imageNamed:here[name] ?: name];
    if (!image) {
        // The application may have it: until it is added, its name is what is saved.
        image = [DSDocument missingImageNamed:name];
        if (![_lostImages containsObject:name]) [_lostImages addObject:name];
    }
    [_made setObject:image forKey:object];
    return image;
}

- (NSFormatter *)_formatter:(id)value {
    if (![value isKindOfClass:[DSArchivedObject class]] || ![value isKindOf:@"NSFormatter"]) return nil;
    DSArchivedObject *object = value;
    NSFormatter *made = [_made objectForKey:object];
    if (made) return made;
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:object];
    if ([object isKindOf:@"NSDateFormatter"]) {
        NSArray *v = [reader take:@"@c"];
        made = [[NSDateFormatter alloc] initWithDateFormat:[self _string:v[0]] ?: @"%c"
                                       allowNaturalLanguage:[v[1] boolValue]];
    } else if ([object isKindOf:@"NSNumberFormatter"]) {
        NSArray *v = [reader take:@"@@@@@@@"], *w = [reader takeIf:@"@@@@@ccc"];
        NSNumberFormatter *number = [[NSNumberFormatter alloc] init];
        if ([w count]) {
            if ([[self _string:w[3]] length]) [number setDecimalSeparator:[self _string:w[3]]];
            if ([[self _string:w[4]] length]) [number setThousandSeparator:[self _string:w[4]]];
            [number setHasThousandSeparators:[w[5] boolValue]];
            [number setLocalizesFormat:[w[6] boolValue]];
            [number setAllowsFloats:[w[7] boolValue]];
        }
        if ([self _string:v[0]]) [number setPositiveFormat:[self _string:v[0]]];
        if ([self _string:v[1]]) [number setNegativeFormat:[self _string:v[1]]];
        NSString *zero = [self _string:v[4]];
        if ([zero length]) [number setAttributedStringForZero:[[NSAttributedString alloc] initWithString:zero]];
        made = number;
    } else {
        [self _note:[NSString stringWithFormat:@"A formatter %@ was left out.", object.className]];
        return nil;
    }
    [_made setObject:made forKey:object];
    return made;
}

- (id)_contents:(id)value {
    if (!DSObject(value)) return nil;
    if ([self _string:value]) return [self _string:value];
    if ([self _image:value]) return [self _image:value];
    if ([value isKindOfClass:[DSArchivedObject class]] && [value isKindOf:@"NSNumber"]) {
        id number = [((DSArchivedObject *)value).groups lastObject].values[0];
        return [number isKindOfClass:[NSNumber class]] ? number : nil;
    }
    return nil;
}

#pragma mark Cells

- (void)_readCell:(DSArchivedObject *)object into:(NSCell *)cell {
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:object];
    [self _readCell:object from:reader into:cell];
}

- (void)_readCell:(DSArchivedObject *)object from:(DSGroupReader *)reader into:(NSCell *)cell {
    uint32_t flags, flags2;
    NSArray *v = [reader takeIf:@"ii"];
    if (v) {
        flags = [v[0] intValue];
        flags2 = [v[1] intValue];
    } else {
        // Before 4.0 both were one number.
        uint64_t both = [[reader take:@"q"][0] longLongValue];
        flags = both >> 32;
        flags2 = (uint32_t)both;
    }
    v = [reader take:@"@@@@"];
    id contents = [self _contents:v[0]];
    NSFont *font = [self _font:v[1]];
    NSImage *image = font ? nil : [self _image:v[1]];
    NSButtonCell *button = [cell isKindOfClass:[NSButtonCell class]] ? (NSButtonCell *)cell : nil;
    BOOL isImage = [cell isKindOfClass:[NSImageCell class]];

    if (font) [cell setFont:font];
    [cell setAlignment:DSAlignment(flags2 >> 25 & 7)];
    if (!isImage) {
        [cell setWraps:!DSBit(flags, 6)];
        if (DSBit(flags, 20)) [cell setScrollable:YES];
    }
    if (!button) {
        [cell setBezeled:NO];
        [cell setBordered:DSBit(flags, 23)];
        if (DSBit(flags, 22)) [cell setBezeled:YES];
        [cell setSelectable:DSBit(flags, 21)];
        [cell setEditable:DSBit(flags, 28)];
        [cell setAllowsEditingTextAttributes:DSBit(flags2, 29)];
        [cell setImportsGraphics:DSBit(flags2, 28)];
    }
    if (button) {
        [button setTitle:[contents isKindOfClass:[NSString class]] ? contents : @""];
    } else if ([contents isKindOfClass:[NSString class]]) {
        [cell setStringValue:contents];
    } else if (isImage) {
        [(NSImageCell *)cell setImage:[contents isKindOfClass:[NSImage class]] ? contents : image];
    } else if (contents) {
        [cell setObjectValue:contents];
    }
    [cell setEnabled:!DSBit(flags, 29)];
    [cell setRefusesFirstResponder:DSBit(flags2, 16)];
    for (id one in @[ v[2], v[3] ]) if ([self _formatter:one]) [cell setFormatter:[self _formatter:one]];
    NSUInteger mask = 0;
    if (!DSBit(flags, 5)) mask |= NSLeftMouseUpMask;
    if (DSBit(flags, 8)) mask |= NSLeftMouseDraggedMask;
    if (DSBit(flags, 18)) mask |= NSLeftMouseDownMask;
    if (DSBit(flags, 19)) mask |= NSPeriodicMask;
    [cell sendActionOn:mask];

    if (![object isKindOf:@"NSActionCell"]) {
        if (isImage && (v = [reader takeIf:@"iii"])) {
            [(NSImageCell *)cell setImageAlignment:[v[0] intValue]];
            [(NSImageCell *)cell setImageScaling:[v[1] intValue]];
            [(NSImageCell *)cell setImageFrameStyle:[v[2] intValue]];
        }
        return;
    }
    int tag = [[reader take:@"i:"][0] intValue];
    if ([cell isKindOfClass:[NSActionCell class]]) [cell setTag:tag];
    [reader take:@"@"];
    [reader take:@"@"];

    if (button && (v = [reader takeIf:@"ssIi@@@@@"])) [self _readButton:v into:button];
    if (DSBit(flags, 31)) [cell setState:NSOnState];
    if ([object isKindOf:@"NSTextFieldCell"] && (v = [reader takeIf:@"c@@"]) &&
        [cell isKindOfClass:[NSTextFieldCell class]]) {
        NSTextFieldCell *text = (NSTextFieldCell *)cell;
        [text setDrawsBackground:[v[0] boolValue]];
        if ([self _color:v[1]]) [text setBackgroundColor:[self _color:v[1]]];
        if ([self _color:v[2]]) [text setTextColor:[self _color:v[2]]];
    }
    if ([cell isKindOfClass:[NSFormCell class]] && (v = [reader takeIf:@"f@"])) {
        NSFormCell *field = (NSFormCell *)cell;
        if ([v[1] isKindOfClass:[DSArchivedObject class]]) {
            DSArchivedObject *title = v[1];
            NSCell *titleCell = [[NSCell alloc] initTextCell:@""];
            [self _readCell:title into:titleCell];
            [field setTitle:[titleCell stringValue]];
            if ([titleCell font]) [field setTitleFont:[titleCell font]];
            [field setTitleAlignment:[titleCell alignment]];
        }
        [field setTitleWidth:[v[0] doubleValue]];
    }
    if ([cell isKindOfClass:[NSSliderCell class]] && (v = [reader takeIf:@"dddfd@@"])) {
        NSSliderCell *slider = (NSSliderCell *)cell;
        [slider setMinValue:[v[1] doubleValue]];
        [slider setMaxValue:[v[0] doubleValue]];
        [slider setDoubleValue:[v[2] doubleValue]];
        [slider setAltIncrementValue:[v[4] doubleValue]];
        if ([v[6] isKindOfClass:[DSArchivedObject class]]) {
            [slider setTitle:[self _string:[self _titleOf:v[6]]] ?: @""];
        }
    }
    if ([cell isKindOfClass:[NSComboBoxCell class]] && (v = [reader takeIf:@"icc"])) {
        NSComboBoxCell *combo = (NSComboBoxCell *)cell;
        [combo setNumberOfVisibleItems:[v[0] intValue]];
        [combo setHasVerticalScroller:[v[1] boolValue]];
        for (id item in [self _array:[reader take:@"@"][0]]) {
            id contents = [self _contents:item];
            if (contents) [combo addItemWithObjectValue:contents];
        }
        // After the items: with a source of data they cannot be added.
        [combo setUsesDataSource:[v[2] boolValue]];
    }
}

- (id)_titleOf:(DSArchivedObject *)cell {
    for (DSArchivedGroup *group in cell.groups) if ([group.types isEqualToString:@"@@@@"]) return group.values[0];
    return nil;
}

- (void)_readButton:(NSArray *)v into:(NSButtonCell *)button {
    uint32_t flags = [v[3] intValue];
    [button setPeriodicDelay:[v[0] intValue] / 1000.0 interval:[v[1] intValue] / 1000.0];
    [button setTransparent:DSBit(flags, 15)];
    NSUInteger highlights = 0, shows = 0;
    if (DSBit(flags, 31)) highlights |= NSPushInCellMask;
    if (DSBit(flags, 27)) highlights |= NSContentsCellMask;
    if (DSBit(flags, 26)) highlights |= NSChangeBackgroundCellMask;
    if (DSBit(flags, 25)) highlights |= NSChangeGrayCellMask;
    if (DSBit(flags, 30)) shows |= NSContentsCellMask;
    if (DSBit(flags, 29)) shows |= NSChangeBackgroundCellMask;
    if (DSBit(flags, 28)) shows |= NSChangeGrayCellMask;
    [button setHighlightsBy:highlights];
    [button setShowsStateBy:shows];
    [button setBordered:DSBit(flags, 23)];
    if (DSBit(flags, 23)) [button setBezelStyle:NSNeXTBezelStyle];
    [button setImageDimsWhenDisabled:!DSBit(flags, 12)];

    NSString *other = [self _string:v[4]], *key = [self _string:v[5]];
    if ([other length]) [button setAlternateTitle:other];
    if ([key length]) {
        [button setKeyEquivalent:key];
        [button setKeyEquivalentModifierMask:[v[2] unsignedIntValue] & 0xffff0000];
    }
    NSImage *image = [self _image:v[6]], *otherImage = [self _image:v[7]];
    if ([self _font:v[7]]) [button setKeyEquivalentFont:[self _font:v[7]]];
    if (image) [button setImage:image];
    if (otherImage) [button setAlternateImage:otherImage];

    BOOL horizontal = DSBit(flags, 21), first = DSBit(flags, 20);
    NSCellImagePosition place = NSNoImage;
    if (DSBit(flags, 22)) place = DSBit(flags, 19) ? NSImageOverlaps : NSImageOnly;
    else if (DSBit(flags, 19)) {
        place = horizontal ? (first ? NSImageLeft : NSImageRight) : (first ? NSImageBelow : NSImageAbove);
    }
    [button setImagePosition:place];
    if ([self _string:v[8]] == nil && DSObject(v[8])) [self _note:@"The sounds of the buttons were left out."];
}

- (NSCell *)_cell:(DSArchivedObject *)object {
    NSCell *cell = [_made objectForKey:object];
    if (cell) return cell;
    Class class = [NSCell class];
    for (NSString *name in @[ @"NSSecureTextFieldCell", @"NSComboBoxCell", @"NSFormCell", @"NSTextFieldCell", @"NSSliderCell",
                              @"NSButtonCell", @"NSImageCell", @"NSBrowserCell", @"NSActionCell" ]) {
        if (![object isKindOf:name]) continue;
        class = NSClassFromString(name);
        break;
    }
    if (class == [NSFormCell class]) cell = [[NSFormCell alloc] initTextCell:@""];
    else if (class == [NSImageCell class]) cell = [[NSImageCell alloc] init];
    else cell = [[class alloc] initTextCell:@""];
    [_made setObject:cell forKey:object];
    [self _readCell:object into:cell];
    return cell;
}

#pragma mark Views

static NSRect DSRect(NSArray *v, NSUInteger at) {
    return NSMakeRect([v[at] doubleValue], [v[at + 1] doubleValue], [v[at + 2] doubleValue], [v[at + 3] doubleValue]);
}

// The class that is known here: its own, or the first of those above it.
static NSString *DSKnownView(DSArchivedClass *class) {
    static NSSet *known;
    if (!known) {
        known = [NSSet setWithArray:@[ @"NSView", @"NSCustomView", @"NSBox", @"NSScrollView", @"NSSplitView",
            @"NSTextTemplate", @"NSTextField", @"NSSecureTextField", @"NSButton", @"NSPopUpButton", @"NSSlider",
            @"NSImageView", @"NSColorWell", @"NSComboBox", @"NSForm", @"NSMatrix", @"NSBrowser", @"NSScroller",
            @"NSTableView", @"NSClipView" ]];
    }
    for (; class; class = class.superclass) if ([known containsObject:class.name]) return class.name;
    return nil;
}

- (NSView *)_view:(id)value {
    if (![value isKindOfClass:[DSArchivedObject class]]) return nil;
    DSArchivedObject *object = value;
    NSView *view = [_made objectForKey:object];
    if (view) return view;
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:object];

    // An object of a class of the application is archived as one of AppKit.
    NSString *own = nil;
    DSArchivedClass *class = object.archivedClass;
    if ([object isKindOf:@"NSClassSwapper"]) {
        NSArray *v = [reader take:@"@#"];
        own = [self _string:v[0]];
        class = DSObject(v[1]);
    }
    NSString *kind = DSKnownView(class);
    if (!kind) return nil;
    if (!own && ![kind isEqualToString:class.name]) own = class.name;

    [reader take:@"@"];
    uint32_t flags = [[reader take:@"i"][0] intValue];
    NSArray *v = [reader take:@"@@@@ffffffff"];
    for (int i = 0; i < 4; i++) [reader take:@"@"];
    NSRect frame = DSRect(v, 4);
    NSArray *subviews = [self _array:v[0]];

    if ([kind isEqualToString:@"NSView"]) {
        if (own) {
            DSCustomView *custom = [[DSCustomView alloc] initWithFrame:frame];
            custom.className = own;
            view = custom;
            own = nil;
        } else view = [[NSView alloc] initWithFrame:frame];
        [_made setObject:view forKey:object];
        [self _add:subviews to:view];
    } else if ([kind isEqualToString:@"NSCustomView"]) {
        NSString *name = [self _string:[reader take:@"@@"][0]] ?: @"NSView";
        if ([@[ @"NSText", @"NSTextView" ] containsObject:name]) {
            view = [self _textWithFrame:frame];
        } else {
            DSCustomView *custom = [[DSCustomView alloc] initWithFrame:frame];
            custom.className = own ?: name;
            view = custom;
        }
        own = nil;
        [_made setObject:view forKey:object];
        [self _add:subviews to:view];
    } else {
        SEL maker = NSSelectorFromString([NSString stringWithFormat:@"_make%@:frame:subviews:object:", kind]);
        NSView *(*make)(id, SEL, DSGroupReader *, NSRect, NSArray *, DSArchivedObject *) = (void *)[self methodForSelector:maker];
        view = make(self, maker, reader, frame, subviews, object);
        [_made setObject:view forKey:object];
    }
    [view setAutoresizingMask:flags >> 24 & 63];
    [view setAutoresizesSubviews:YES];
    if (own) [_custom setObject:own forKey:view];
    return view;
}

- (void)_add:(NSArray *)subviews to:(NSView *)view {
    for (DSArchivedObject *one in subviews) {
        NSView *subview = [self _view:one];
        if (subview) [view addSubview:subview];
        else [self _note:[NSString stringWithFormat:@"A view %@ was left out.", one.className]];
    }
}

// The tag and the cell of a control.
- (void)_readControl:(DSGroupReader *)reader into:(NSControl *)control {
    NSArray *v = [reader take:@"icc@"];
    if ([v[3] isKindOfClass:[DSArchivedObject class]] && [control cell]) {
        [_made setObject:[control cell] forKey:v[3]];
        [self _readCell:v[3] into:[control cell]];
    }
    if ([v[0] intValue]) [control setTag:[v[0] intValue]];
    if (![v[1] boolValue]) [control setEnabled:NO];
}

- (NSView *)_makeNSTextField:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSTextField *field = [[NSTextField alloc] initWithFrame:frame];
    [self _readControl:reader into:field];
    return field;
}

- (NSView *)_makeNSSecureTextField:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSTextField *field = [[NSSecureTextField alloc] initWithFrame:frame];
    [self _readControl:reader into:field];
    return field;
}

- (NSView *)_makeNSButton:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSButton *button = [[NSButton alloc] initWithFrame:frame];
    [self _readControl:reader into:button];
    return button;
}

- (NSView *)_makeNSSlider:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSSlider *slider = [[NSSlider alloc] initWithFrame:frame];
    [self _readControl:reader into:slider];
    return slider;
}

- (NSView *)_makeNSImageView:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSImageView *view = [[NSImageView alloc] initWithFrame:frame];
    [self _readControl:reader into:view];
    NSArray *v = [reader takeIf:@"c"];
    if (v) [view setEditable:[v[0] boolValue]];
    return view;
}

- (NSView *)_makeNSColorWell:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSColorWell *well = [[NSColorWell alloc] initWithFrame:frame];
    [self _readControl:reader into:well];
    [reader take:@"c"];
    [well setBordered:[[reader take:@"c"][0] boolValue]];
    [well setContinuous:![[reader take:@"c"][0] boolValue]];
    NSColor *color = [self _color:[reader take:@"@"][0]];
    if (color) [well setColor:color];
    return well;
}

- (NSView *)_makeNSComboBox:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSComboBox *combo = [[NSComboBox alloc] initWithFrame:frame];
    [self _readControl:reader into:combo];
    return combo;
}

- (NSView *)_makeNSScroller:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSScroller *scroller = [[NSScroller alloc] initWithFrame:frame];
    NSArray *v = [reader take:@"icc@"];
    [scroller setTag:[v[0] intValue]];
    [reader take:@"@"];
    v = [reader take:@"ff:"];
    [scroller setEnabled:YES];
    [scroller setFloatValue:[v[0] floatValue] knobProportion:[v[1] floatValue]];
    int arrows = [[reader take:@"c"][0] intValue];
    [scroller setArrowsPosition:arrows == 2 ? NSScrollerArrowsNone : arrows == 1 ? NSScrollerArrowsMinEnd : NSScrollerArrowsMaxEnd];
    return scroller;
}

// The menu of a pop-up list is archived as another menu, that the cell has as
// its target.
- (NSView *)_makeNSPopUpButton:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
    NSArray *v = [reader take:@"icc@"];
    [reader takeIf:@":"];
    [reader takeIf:@"@"];
    [popUp setPullsDown:[[reader takeIf:@"c"][0] boolValue]];
    if ([v[0] intValue]) [popUp setTag:[v[0] intValue]];
    DSArchivedObject *cell = DSObject(v[3]);
    if (!cell) return popUp;
    DSGroupReader *parts = [[DSGroupReader alloc] initWithObject:cell];
    if (![parts takeIf:@"ii"]) [parts take:@"q"];
    NSArray *base = [parts take:@"@@@@"];
    if ([self _font:base[1]]) [popUp setFont:[self _font:base[1]]];
    [parts take:@"i:"];
    DSArchivedObject *menu = DSObject([parts take:@"@"][0]);
    if (menu && [menu isKindOf:@"NSMenuTemplate"]) {
        [_popUpMenus addObject:menu];
        [_made setObject:[popUp menu] forKey:menu];
        for (DSArchivedObject *one in [self _itemsOf:menu]) {
            NSString *title = [self _string:[self _titleOf:one]] ?: @"";
            // An item is taken out if another one has its title.
            if ([popUp itemWithTitle:title]) [[popUp menu] addItemWithTitle:title action:NULL keyEquivalent:@""];
            else [popUp addItemWithTitle:title];
            [_made setObject:[popUp lastItem] forKey:one];
            [self _readItem:one into:(NSMenuItem *)[popUp lastItem]];
        }
    }
    NSString *shown = [self _string:base[0]];
    if (shown && ![popUp pullsDown] && [popUp itemWithTitle:shown]) [popUp selectItemWithTitle:shown];
    if (![v[1] boolValue]) [popUp setEnabled:NO];
    return popUp;
}

static NSString *const kMatrixTypes = @"#iiii:::ffffi@@@@@";

- (void)_readMatrix:(NSArray *)v into:(NSMatrix *)matrix {
    uint32_t flags = [v[12] intValue];
    [matrix setMode:DSBit(flags, 30) ? NSRadioModeMatrix : DSBit(flags, 29) ? NSListModeMatrix
                  : DSBit(flags, 31) ? NSHighlightModeMatrix : NSTrackModeMatrix];
    [matrix setAllowsEmptySelection:DSBit(flags, 28)];
    [matrix setAutoscroll:DSBit(flags, 27)];
    [matrix setSelectionByRect:DSBit(flags, 26)];
    [matrix setDrawsCellBackground:DSBit(flags, 25)];
    [matrix setDrawsBackground:DSBit(flags, 24)];
    if ([self _color:v[14]]) [matrix setBackgroundColor:[self _color:v[14]]];
    if ([self _color:v[15]]) [matrix setCellBackgroundColor:[self _color:v[15]]];
    [matrix setCellSize:NSMakeSize([v[8] doubleValue], [v[9] doubleValue])];
    [matrix setIntercellSpacing:NSMakeSize([v[10] doubleValue], [v[11] doubleValue])];
    [matrix setAutosizesCells:DSBit(flags, 23)];
    [matrix setTabKeyTraversesCells:DSBit(flags, 21)];
}

- (void)_selectCellOf:(NSArray *)v in:(NSMatrix *)matrix {
    NSInteger row = [v[1] intValue], column = [v[2] intValue];
    if (row >= 0 && column >= 0 && row < [matrix numberOfRows] && column < [matrix numberOfColumns]) {
        [matrix selectCellAtRow:row column:column];
    } else [matrix deselectAllCells];
}

- (NSView *)_makeNSMatrix:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSArray *control = [reader take:@"icc@"], *v = [reader take:kMatrixTypes];
    NSArray *cells = [self _array:v[13]];
    NSInteger rows = [v[3] intValue], columns = [v[4] intValue];
    DSArchivedObject *model = DSObject(v[17]) ?: [cells firstObject];
    NSCell *prototype = nil;
    if (model) {
        NSCell *made = [self _cell:model];
        prototype = [cells containsObject:model] ? [made copy] : made;
        [prototype setState:NSOffState];
    } else prototype = [[NSButtonCell alloc] initTextCell:@""];
    NSMatrix *matrix = [[NSMatrix alloc] initWithFrame:frame mode:NSTrackModeMatrix prototype:prototype
                                          numberOfRows:rows numberOfColumns:columns];
    [self _readMatrix:v into:matrix];
    NSUInteger i = 0;
    for (NSInteger row = 0; row < rows; row++) {
        for (NSInteger column = 0; column < columns && i < [cells count]; column++) {
            [matrix putCell:[self _cell:cells[i++]] atRow:row column:column];
        }
    }
    [self _selectCellOf:v in:matrix];
    if ([control[0] intValue]) [matrix setTag:[control[0] intValue]];
    if (![control[1] boolValue]) [matrix setEnabled:NO];
    [matrix setFrame:frame];
    return matrix;
}

- (NSView *)_makeNSForm:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSForm *form = [[NSForm alloc] initWithFrame:frame];
    NSArray *control = [reader take:@"icc@"], *v = [reader take:kMatrixTypes];
    for (DSArchivedObject *one in [self _array:v[13]]) {
        NSFormCell *cell = [form addEntry:@""];
        [_made setObject:cell forKey:one];
        [self _readCell:one into:cell];
    }
    [self _readMatrix:v into:form];
    if ([control[0] intValue]) [form setTag:[control[0] intValue]];
    [form setFrame:frame];
    return form;
}

- (NSView *)_makeNSBox:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSArray *v = [reader take:@"ff@@ccc"];
    NSBox *box = [[NSBox alloc] initWithFrame:frame];
    [box setAutoresizesSubviews:NO];
    DSArchivedObject *title = DSObject(v[2]), *content = DSObject(v[3]);
    if (title) {
        NSCell *cell = [[NSCell alloc] initTextCell:@""];
        [self _readCell:title into:cell];
        [box setTitle:[cell stringValue] ?: @""];
        if ([cell font]) [box setTitleFont:[cell font]];
    }
    [box setTitlePosition:[v[5] intValue]];
    [box setContentViewMargins:NSMakeSize([v[0] doubleValue], [v[1] doubleValue])];
    [box setBorderType:[v[4] intValue]];
    // A line is a box without height.
    if (![v[5] intValue] && MIN(NSWidth(frame), NSHeight(frame)) <= 4) [box setBoxType:NSBoxSeparator];
    [box setFrame:frame];
    if (content) {
        [_made setObject:[box contentView] forKey:content];
        for (DSArchivedGroup *group in content.groups) {
            if (![group.types isEqualToString:@"@@@@ffffffff"]) continue;
            // The same places over the window, though the inside of the box is
            // not exactly the same as in OPENSTEP.
            NSRect old = DSRect(group.values, 4), new = [[box contentView] frame];
            NSView *inside = [box contentView];
            [self _add:[self _array:group.values[0]] to:inside];
            for (NSView *subview in [inside subviews]) {
                NSRect r = [subview frame];
                r.origin.x += round(NSMinX(old) - NSMinX(new));
                r.origin.y += round(NSMinY(old) - NSMinY(new));
                [subview setFrame:r];
            }
            // GNUstep leaves less room under the title: down what does not fit.
            CGFloat top = 0, bottom = NSHeight(old);
            for (NSView *subview in [inside subviews]) {
                top = MAX(top, NSMaxY([subview frame]));
                bottom = MIN(bottom, NSMinY([subview frame]));
            }
            CGFloat down = MIN(top - NSHeight(new), bottom);
            for (NSView *subview in down > 0 ? [inside subviews] : @[]) {
                NSPoint origin = [subview frame].origin;
                [subview setFrameOrigin:NSMakePoint(origin.x, origin.y - down)];
            }
            break;
        }
    }
    [box setAutoresizesSubviews:YES];
    return box;
}

- (NSView *)_makeNSSplitView:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSSplitView *split = [[NSSplitView alloc] initWithFrame:frame];
    [self _add:subviews to:split];
    return split;
}

- (NSView *)_makeNSClipView:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSClipView *clip = [[NSClipView alloc] initWithFrame:frame];
    [clip setDocumentView:[self _view:[reader take:@"@"][0]]];
    return clip;
}

- (NSView *)_makeNSScrollView:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    [reader take:@"@"];
    [reader take:@"@"];
    DSArchivedObject *clip = DSObject([reader take:@"@"][0]);
    [reader take:@"@"];
    [reader take:@"@"];
    NSArray *v = [reader take:@"ffi"];
    uint32_t flags = [v[2] intValue];
    [scroll setHasVerticalScroller:DSBit(flags, 31)];
    [scroll setHasHorizontalScroller:DSBit(flags, 30)];
    [scroll setScrollsDynamically:!DSBit(flags, 27)];
    [scroll setBorderType:flags >> 25 & 3];
    [scroll setLineScroll:[v[1] doubleValue]];
    [scroll setPageScroll:[v[0] doubleValue]];
    if (clip) {
        DSGroupReader *inside = [[DSGroupReader alloc] initWithObject:clip];
        if ([clip isKindOf:@"NSClassSwapper"]) [inside take:@"@#"];
        [inside take:@"@"];
        [inside take:@"i"];
        [inside take:@"@@@@ffffffff"];
        for (int i = 0; i < 4; i++) [inside take:@"@"];
        NSView *inner = [self _view:[inside take:@"@"][0]];
        v = [inside takeIf:@"@@ccc"];
        if ([self _color:v[0]]) [scroll setBackgroundColor:[self _color:v[0]]];
        if (v) [scroll setDrawsBackground:[v[4] boolValue]];
        if (inner) {
            [inner setFrameOrigin:NSZeroPoint];
            [scroll setDocumentView:inner];
        }
    }
    [scroll tile];
    return scroll;
}

- (NSTextView *)_textWithFrame:(NSRect)frame {
    NSTextView *text = [[NSTextView alloc] initWithFrame:frame];
    [text setVerticallyResizable:YES];
    [text setAutoresizingMask:NSViewWidthSizable];
    return text;
}

- (NSView *)_makeNSTextTemplate:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSTextView *text = [self _textWithFrame:frame];
    NSString *name = [self _string:[reader take:@"@"][0]];
    NSString *contents = [self _string:[reader take:@"@"][0]];
    NSColor *color = [self _color:[reader take:@"@"][0]];
    NSFont *font = [self _font:[reader take:@"@"][0]];
    NSTextAlignment alignment = DSAlignment([[reader take:@"i"][0] intValue]);
    NSColor *background = [self _color:[reader take:@"@"][0]];
    NSArray *min = [reader take:@"ff"], *max = [reader take:@"ff"];
    [reader take:@"@"];
    BOOL flags[10];
    for (int i = 0; i < 10; i++) flags[i] = [[reader take:@"c"][0] boolValue];
    [text setMinSize:NSMakeSize([min[0] doubleValue], [min[1] doubleValue])];
    [text setMaxSize:NSMakeSize([max[0] doubleValue], [max[1] doubleValue])];
    [text setDrawsBackground:flags[0]];
    [text setSelectable:flags[1]];
    [text setEditable:flags[2]];
    [text setRichText:flags[3]];
    [text setImportsGraphics:flags[4]];
    [text setHorizontallyResizable:flags[5]];
    [text setVerticallyResizable:flags[6]];
    [text setFieldEditor:flags[7]];
    [text setUsesFontPanel:flags[8]];
    if (contents) [text setString:contents];
    if (color) [text setTextColor:color];
    if (font) [text setFont:font];
    if (background) [text setBackgroundColor:background];
    [text setAlignment:alignment];
    [text setFrame:frame];
    if ([name length] && ![@[ @"NSText", @"NSTextView" ] containsObject:name]) [_custom setObject:name forKey:text];
    return text;
}

- (NSView *)_makeNSBrowser:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSBrowser *browser = [[NSBrowser alloc] initWithFrame:frame];
    NSArray *control = [reader take:@"icc@"];
    [reader take:@"@"];
    [reader take:@"@"];
    [reader take:@"i"];    // the titles, in an array of bytes
    while (![reader takeIf:@"@@@::#sssi"]) {
        // The size of that array changes its type.
        if (![reader takeIf:@"[8c]"]) break;
        NSArray *v = [reader takeIf:@"@@@::#sssi"];
        if (!v) break;
        uint32_t flags = [v[9] intValue];
        BOOL titled = DSBit(flags, 28);
        if ([[self _string:v[1]] length]) [browser setPathSeparator:[self _string:v[1]]];
        [browser setMinColumnWidth:[v[6] intValue]];
        [browser setMaxVisibleColumns:MAX(1, [v[7] intValue])];
        [browser setTitled:titled];
        if (titled && [[self _string:v[2]] length]) [browser setTitle:[self _string:v[2]] ofColumn:0];
        [browser setTakesTitleFromPreviousColumn:DSBit(flags, 27)];
        [browser setSeparatesColumns:DSBit(flags, 26)];
        [browser setAllowsMultipleSelection:DSBit(flags, 31)];
        [browser setAllowsBranchSelection:DSBit(flags, 30)];
        [browser setReusesColumns:DSBit(flags, 29)];
        [browser setAllowsEmptySelection:!DSBit(flags, 17)];
        [browser setHasHorizontalScroller:DSBit(flags, 16)];
        break;
    }
    if ([control[0] intValue]) [browser setTag:[control[0] intValue]];
    [browser setFrame:frame];
    return browser;
}

- (NSView *)_makeNSTableView:(DSGroupReader *)reader frame:(NSRect)frame subviews:(NSArray *)subviews object:(DSArchivedObject *)object {
    NSTableView *table = [[NSTableView alloc] initWithFrame:frame];
    NSArray *control = [reader take:@"icc@"], *v = [reader take:@"@@@ff@@f::i"];
    uint32_t flags = [v[10] intValue];
    [table setAutoresizesAllColumnsToFit:NO];
    for (DSArchivedObject *one in [self _array:v[2]]) {
        NSArray *c = [[[DSGroupReader alloc] initWithObject:one] take:@"@fff@@cc"];
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:[[self _contents:c[0]] description] ?: @""];
        [_made setObject:column forKey:one];
        [column setMinWidth:[c[2] doubleValue]];
        [column setMaxWidth:[c[3] doubleValue]];
        [column setWidth:[c[1] doubleValue]];
        if (DSObject(c[4])) {
            NSCell *header = [column headerCell], *read = [[NSCell alloc] initTextCell:@""];
            [self _readCell:c[4] into:read];
            [header setStringValue:[read stringValue]];
            [header setAlignment:[read alignment]];
        }
        if (DSObject(c[5])) [column setDataCell:[self _cell:c[5]]];
        [column setResizable:[c[6] boolValue]];
        [column setEditable:[c[7] boolValue]];
        [table addTableColumn:column];
    }
    if (!DSObject(v[0])) [table setHeaderView:nil];
    if (!DSObject(v[1])) [table setCornerView:nil];
    [table setIntercellSpacing:NSMakeSize([v[3] doubleValue], [v[4] doubleValue])];
    if ([self _color:v[5]]) [table setBackgroundColor:[self _color:v[5]]];
    if ([self _color:v[6]]) [table setGridColor:[self _color:v[6]]];
    if ([v[7] doubleValue] > 0) [table setRowHeight:[v[7] doubleValue]];
    [table setAllowsColumnReordering:DSBit(flags, 31)];
    [table setAllowsColumnResizing:DSBit(flags, 30)];
    [table setDrawsGrid:DSBit(flags, 29)];
    [table setAllowsEmptySelection:DSBit(flags, 28)];
    [table setAllowsMultipleSelection:DSBit(flags, 27)];
    [table setAllowsColumnSelection:DSBit(flags, 26)];
    [table setAutoresizesAllColumnsToFit:DSBit(flags, 15)];
    if ([control[0] intValue]) [table setTag:[control[0] intValue]];
    return table;
}

#pragma mark Menus

static NSString *const kMenuTypes = @"ffccc@@@@";

- (NSArray *)_itemsOf:(DSArchivedObject *)menu {
    DSArchivedObject *matrix = DSObject([[[DSGroupReader alloc] initWithObject:menu] take:kMenuTypes][7]);
    for (DSArchivedGroup *group in matrix.groups) {
        if ([group.types isEqualToString:kMatrixTypes]) return [self _array:group.values[13]];
    }
    return @[];
}

- (void)_readItem:(DSArchivedObject *)object into:(NSMenuItem *)item {
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:object];
    NSArray *v = [reader takeIf:@"ii"];
    uint32_t flags = v ? [v[0] unsignedIntValue] : [[reader take:@"q"][0] longLongValue] >> 32;
    [reader take:@"@@@@"];
    v = [reader take:@"i:"];
    [item setTag:[v[0] intValue]];
    [reader take:@"@"];
    [reader take:@"@"];
    v = [reader take:@"ssIi@@@@@"];
    NSString *key = [self _string:v[5]];
    if ([key length]) {
        [item setKeyEquivalent:key];
        [item setKeyEquivalentModifierMask:[v[2] unsignedIntValue] & 0xffff0000];
    }
    // The state of an item is the one a pop-up list shows.
    if (DSBit(flags, 29)) [item setEnabled:NO];
    v = [reader takeIf:@"@"];
    DSArchivedObject *submenu = DSObject(v[0]);
    if (submenu && [submenu isKindOf:@"NSMenuTemplate"]) [item setSubmenu:[self _menu:submenu]];
}

- (NSMenu *)_menu:(DSArchivedObject *)object {
    NSMenu *menu = [_made objectForKey:object];
    if (menu) return menu;
    NSArray *v = [[[DSGroupReader alloc] initWithObject:object] take:kMenuTypes];
    menu = [[NSMenu alloc] initWithTitle:[self _string:v[5]] ?: @""];
    [_made setObject:menu forKey:object];
    if (DSObject(v[7])) [_made setObject:menu forKey:v[7]];
    for (DSArchivedObject *one in [self _itemsOf:object]) {
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:[self _string:[self _titleOf:one]] ?: @"" action:NULL keyEquivalent:@""];
        [_made setObject:item forKey:one];
        [menu addItem:item];
        [self _readItem:one into:item];
    }
    return menu;
}

#pragma mark Windows

- (NSWindow *)_window:(DSArchivedObject *)object {
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:object];
    NSArray *v = [reader take:@"iiffffi@@@@@c"], *screen = [reader takeIf:@"ffff"];
    [reader takeIf:@"c"];
    NSArray *min = [reader takeIf:@"ff"];
    NSString *class = [self _string:v[8]] ?: @"NSWindow";
    NSRect frame = DSRect(v, 2);
    // From the top of the screen, that is not of the same size.
    if ([screen[3] doubleValue] > 0) frame.origin.y += NSHeight([[NSScreen mainScreen] frame]) - [screen[3] doubleValue];

    Class real = [class isEqualToString:@"NSPanel"] || [[class lowercaseString] hasSuffix:@"panel"]
        ? [NSPanel class] : [NSWindow class];
    NSUInteger style = [v[0] unsignedIntValue] & (NSTitledWindowMask | NSClosableWindowMask |
                                                   NSMiniaturizableWindowMask | NSResizableWindowMask);
    // There, the buttons were enough to have a title bar; here it has to be said.
    if (style) style |= NSTitledWindowMask;
    NSBackingStoreType backing = [v[1] intValue];
    GSWindowTemplateFlags flags;
    int32_t word = [v[6] intValue];
    memcpy(&flags, &word, sizeof(flags));
    NSWindow *window = [[real alloc] initWithContentRect:frame styleMask:style
                                                 backing:NSBackingStoreBuffered defer:NO];
    [_made setObject:window forKey:object];
    [window setTitle:[self _string:v[7]] ?: @""];
    [window setReleasedWhenClosed:!flags.isNotReleasedOnClose];
    [window setHidesOnDeactivate:flags.isHiddenOnDeactivate];
    [window setOneShot:flags.isOneShot];
    [window setAutoPositionMask:flags.autoPositionMask];
    [window setDynamicDepthLimit:flags.dynamicDepthLimit];
    if (min) {
        // Of the window with its frame, as it was in OPENSTEP; it may be larger
        // than the window, that here would grow.
        CGFloat bars = (style & NSTitledWindowMask ? 23 : 0) + (style & NSResizableWindowMask ? 9 : 1);
        [window setContentMinSize:NSMakeSize(MAX(1, MIN(NSWidth(frame), [min[0] doubleValue] - 2)),
                                             MAX(1, MIN(NSHeight(frame), [min[1] doubleValue] - bars)))];
    }

    DSArchivedObject *inside = DSObject(v[10]);
    NSView *content = [self _view:inside];
    if (content && [content isMemberOfClass:[NSView class]]) {
        [window setContentView:content];
        [content setFrame:NSMakeRect(0, 0, NSWidth(frame), NSHeight(frame))];
    } else if (content) {
        [[window contentView] addSubview:content];
    }
    [_document addTopLevelObject:window];
    [_document setDesignValue:@(backing) forKey:@"backingType" ofWindow:window];
    [_document setDesignValue:@(flags.isDeferred) forKey:@"deferred" ofWindow:window];
    if (![@[ @"NSWindow", @"NSPanel" ] containsObject:class]) [_custom setObject:class forKey:window];
    return window;
}

#pragma mark The interface

- (id)_objectFor:(id)value {
    if (!DSObject(value)) return _document.firstResponder;
    if (value == _owner) return _document.owner;
    return [_made objectForKey:value];
}

- (void)_readRoot:(DSArchivedObject *)root {
    // The File's Owner; n pairs of object and the one that has it; n pairs of
    // object and name; the visible windows, the connections and the font manager.
    DSGroupReader *reader = [[DSGroupReader alloc] initWithObject:root];
    _owner = DSObject([reader take:@"@"][0]);
    NSString *class = [self _string:[_owner.groups firstObject].values[0]];
    if ([class length]) _document.owner.className = class;

    NSMutableArray<DSArchivedObject *> *objects = [NSMutableArray array];
    NSMapTable *names = DSIdentityMapTable();
    for (int count = [[reader take:@"i"][0] intValue]; count > 0; count--) {
        DSArchivedObject *object = DSObject([reader take:@"@@"][0]);
        if (object) [objects addObject:object];
    }
    DSArchivedObject *mainMenu = nil;
    for (int count = [[reader take:@"i"][0] intValue]; count > 0; count--) {
        NSArray *pair = [reader take:@"@@"];
        DSArchivedObject *object = DSObject(pair[0]);
        NSString *name = [self _string:pair[1]];
        if (!object || ![name length]) continue;
        if ([name isEqualToString:@"MainMenu"] && [object isKindOf:@"NSMenuTemplate"]) mainMenu = object;
        else [names setObject:name forKey:object];
    }
    NSArray *visible = [self _array:[reader take:@"@"][0]];
    NSArray *connections = [self _array:[reader take:@"@"][0]];

    // The windows, first: they have the pop-up lists, whose menus are not the
    // document's.
    if (mainMenu) [_document addTopLevelObject:[self _menu:mainMenu]];
    for (DSArchivedObject *object in objects) {
        if ([object isKindOf:@"NSWindowTemplate"] && ![_made objectForKey:object]) [self _window:object];
    }
    for (DSArchivedObject *object in objects) {
        if (object == _owner || [_made objectForKey:object]) continue;
        if ([object isKindOf:@"NSMenuTemplate"]) {
            NSArray *v = [[[DSGroupReader alloc] initWithObject:object] take:kMenuTypes];
            if ([_popUpMenus containsObject:object] || [[self _string:v[6]] isEqualToString:@"NSPopUpList"]) continue;
            // A submenu is made by the menu that has it.
            DSArchivedObject *above = DSObject(v[8]);
            if (above && [above isKindOf:@"NSMenuTemplate"] && [objects containsObject:above]) continue;
            [_document addTopLevelObject:[self _menu:object]];
        } else if ([object isKindOf:@"NSCustomObject"]) {
            NSString *name = [self _string:[object.groups firstObject].values[0]] ?: @"NSObject";
            DSObjectProxy *proxy = [[DSObjectProxy alloc] initWithClassName:name];
            [_made setObject:proxy forKey:object];
            [_document addTopLevelObject:proxy];
        }
    }
    [self _tellOfLost:objects];

    for (DSArchivedObject *window in visible) {
        NSWindow *made = [_made objectForKey:window];
        if ([made isKindOfClass:[NSWindow class]]) [_document setVisibleAtLaunch:YES forWindow:made];
    }
    for (id object in _custom) [_document setCustomClass:[_custom objectForKey:object] forObject:object];
    for (DSArchivedObject *object in names) {
        id made = [_made objectForKey:object];
        NSString *name = [names objectForKey:object];
        if (made && ![_document objectForName:name]) [_document setName:name forObject:made];
    }
    for (DSArchivedObject *connection in connections) [self _connect:connection];
}

- (void)_tellOfLost:(NSArray *)objects {
    for (DSArchivedObject *object in objects) {
        if (object == _owner || [_made objectForKey:object] || [_popUpMenus containsObject:object]) continue;
        BOOL isView = [object isKindOf:@"NSView"] || [object isKindOf:@"NSClassSwapper"];
        if (!isView || [object isKindOf:@"NSClipView"] || [object isKindOf:@"NSScroller"] || [object isKindOf:@"NSMatrix"]) continue;
        // A view without window, as those of the pop-up lists, is not an object of the interface.
        DSArchivedObject *above = DSObject([object.groups firstObject].values[0]);
        if (above) [self _note:[NSString stringWithFormat:@"An object %@ was left out.", object.className]];
    }
}

- (void)_connect:(DSArchivedObject *)connection {
    NSArray *v = [connection.groups firstObject].values;
    if ([v count] != 3) return;
    if ([connection isKindOf:@"NSIBHelpConnector"]) {
        id object = DSObject(v[0]) ? [self _objectFor:v[0]] : nil;
        NSString *file = [self _string:v[1]], *marker = [self _string:v[2]];
        if ([file isEqualToString:@"NSToolTipHelpKey"]) {
            if ([object respondsToSelector:@selector(setToolTip:)]) [object setToolTip:marker];
        } else if (object) [_document _adoptHelpTopic:file forObject:object];
        return;
    }
    BOOL action = [connection isKindOf:@"NSIBControlConnector"];
    if (!action && ![connection isKindOf:@"NSIBOutletConnector"]) return;
    NSString *label = [self _string:v[2]];
    id source = DSObject(v[0]) ? [self _objectFor:v[0]] : nil, destination = [self _objectFor:v[1]];
    if (!source || !destination || ![label length] || (!action && !DSObject(v[1]))) {
        [self _note:[NSString stringWithFormat:@"The connection %@ was left out.", label ?: @"without a name"]];
        return;
    }
    for (id end in @[ source, destination ]) {
        // The cells and columns are named when they are used.
        if (![end isKindOfClass:[DSPlaceholder class]] && ![_document nameForObject:end]) [_document _registerObject:end];
    }
    [_document.connections addObject:[DSConnection connectionWithSource:source destination:destination
                                                                  label:label action:action]];
}

@end

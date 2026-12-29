/*
   Project: Designer
   Module:  DSClassInfo

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSClassInfo.h"
#import "DSDocument.h"

NSString *const DSTargetOutlet = @"target";

static NSString *const kFirstResponderClass = @"FirstResponder";

// ── Built-in AppKit knowledge ─────────────────────────────────────────────────

static NSDictionary<NSString *, NSArray *> *DSBuiltinOutlets(void) {
    static NSDictionary *outlets;
    if (!outlets) {
        outlets = @{
            @"NSView"        : @[ @"nextKeyView" ],
            @"NSControl"     : @[ DSTargetOutlet ],
            @"NSActionCell"  : @[ DSTargetOutlet ],
            @"NSTextField"   : @[ @"delegate" ],
            @"NSText"        : @[ @"delegate" ],
            @"NSBrowser"     : @[ @"delegate" ],
            @"NSTableView"   : @[ @"dataSource", @"delegate" ],
            @"NSComboBox"    : @[ @"dataSource", @"delegate" ],
            @"NSTabView"     : @[ @"delegate" ],
            @"NSSplitView"   : @[ @"delegate" ],
            @"NSWindow"      : @[ @"delegate", @"initialFirstResponder" ],
            @"NSApplication" : @[ @"delegate" ],
            @"NSMenu"        : @[ @"delegate" ],
            @"NSMenuItem"    : @[ DSTargetOutlet ],
        };
    }
    return outlets;
}

static NSArray *DSControlActions(void) {
    return @[ @"performClick:", @"takeDoubleValueFrom:", @"takeFloatValueFrom:",
              @"takeIntValueFrom:", @"takeIntegerValueFrom:", @"takeObjectValueFrom:",
              @"takeStringValueFrom:" ];
}

static NSArray *DSTextActions(void) {
    return @[ @"alignCenter:", @"alignLeft:", @"alignRight:", @"copy:", @"cut:",
              @"delete:", @"paste:", @"selectAll:", @"selectText:", @"toggleRuler:",
              @"underline:", @"changeFont:" ];
}

static NSArray *DSWindowActions(void) {
    return @[ @"makeKeyAndOrderFront:", @"orderBack:", @"orderFront:", @"orderOut:",
              @"performClose:", @"performMiniaturize:", @"performZoom:", @"print:" ];
}

static NSArray *DSApplicationActions(void) {
    return @[ @"arrangeInFront:", @"hide:", @"hideOtherApplications:",
              @"orderFrontColorPanel:", @"orderFrontStandardAboutPanel:",
              @"orderFrontStandardInfoPanel:", @"runPageLayout:", @"stop:",
              @"terminate:", @"unhide:", @"unhideAllApplications:" ];
}

static NSDictionary<NSString *, NSArray *> *DSBuiltinActions(void) {
    static NSDictionary *actions;
    if (!actions) {
        actions = @{
            @"NSView"        : @[ @"print:" ],
            @"NSControl"     : DSControlActions(),
            @"NSText"        : DSTextActions(),
            @"NSWindow"      : DSWindowActions(),
            @"NSApplication" : DSApplicationActions(),
        };
    }
    return actions;
}

// Actions every responder chain usually handles: offered by First Responder.
static NSArray *DSStandardResponderActions(void) {
    NSMutableSet *set = [NSMutableSet set];
    for (NSArray *list in [DSBuiltinActions() allValues]) [set addObjectsFromArray:list];
    [set addObjectsFromArray:@[ @"undo:", @"redo:", @"newDocument:", @"openDocument:",
                                @"saveDocument:", @"saveDocumentAs:", @"saveAllDocuments:",
                                @"revertDocumentToSaved:", @"orderFrontFontPanel:",
                                @"addFontTrait:", @"modifyFont:", @"showHelp:",
                                @"capitalizeWord:", @"lowercaseWord:", @"uppercaseWord:",
                                @"checkSpelling:", @"showGuessPanel:", @"selectAll:" ]];
    return [set allObjects];
}

@implementation DSClassInfo

+ (NSDictionary *)_definitionOf:(NSString *)className document:(DSDocument *)document {
    id definition = document.classes[className];
    return [definition isKindOfClass:[NSDictionary class]] ? definition : nil;
}

+ (BOOL)isCustomClass:(NSString *)className document:(DSDocument *)document {
    if ([className isEqualToString:kFirstResponderClass]) return NO;
    return [self _definitionOf:className document:document] != nil &&
           NSClassFromString(className) == Nil;
}

+ (NSString *)superclassOf:(NSString *)className document:(DSDocument *)document {
    if ([className isEqualToString:kFirstResponderClass]) return nil;
    NSDictionary *definition = [self _definitionOf:className document:document];
    if (definition[@"Super"]) return definition[@"Super"];
    Class cls = NSClassFromString(className);
    Class superclass = cls ? class_getSuperclass(cls) : Nil;
    return superclass ? NSStringFromClass(superclass) : nil;
}

+ (BOOL)isClass:(NSString *)className kindOf:(NSString *)ancestor document:(DSDocument *)document {
    NSString *c = className;
    for (int depth = 0; c && depth < 64; depth++) {
        if ([c isEqualToString:ancestor]) return YES;
        c = [self superclassOf:c document:document];
    }
    return NO;
}

// Calls `block` with the class and each of its superclasses.
+ (void)_walk:(NSString *)className document:(DSDocument *)document
         with:(void (^)(NSString *cls, NSDictionary *definition))block {
    NSString *c = className;
    for (int depth = 0; c && depth < 64; depth++) {
        block(c, [self _definitionOf:c document:document]);
        c = [self superclassOf:c document:document];
    }
}

+ (NSArray<NSString *> *)outletsOfClass:(NSString *)className document:(DSDocument *)document {
    NSMutableSet *outlets = [NSMutableSet set];
    [self _walk:className document:document with:^(NSString *cls, NSDictionary *definition) {
        [outlets addObjectsFromArray:definition[@"Outlets"] ?: @[]];
        [outlets addObjectsFromArray:DSBuiltinOutlets()[cls] ?: @[]];
    }];
    return [[outlets allObjects] sortedArrayUsingSelector:@selector(compare:)];
}

+ (NSArray<NSString *> *)actionsOfClass:(NSString *)className document:(DSDocument *)document {
    NSMutableSet *actions = [NSMutableSet set];
    if ([className isEqualToString:kFirstResponderClass]) {
        [actions addObjectsFromArray:DSStandardResponderActions()];
        for (NSString *name in document.classes) {
            [actions addObjectsFromArray:[self _definitionOf:name document:document][@"Actions"] ?: @[]];
        }
    } else {
        [self _walk:className document:document with:^(NSString *cls, NSDictionary *definition) {
            [actions addObjectsFromArray:definition[@"Actions"] ?: @[]];
            [actions addObjectsFromArray:DSBuiltinActions()[cls] ?: @[]];
        }];
    }
    return [[actions allObjects] sortedArrayUsingSelector:@selector(compare:)];
}

static NSArray *DSBrowsableBuiltins(void);

// The base, then its subclasses, the AppKit ones too (NSPanel for a window),
// as Interface Builder lists them.
+ (NSArray<NSString *> *)classesKindOf:(NSString *)base document:(DSDocument *)document {
    NSMutableArray *classes = [NSMutableArray arrayWithObject:base];
    for (NSString *name in [[[[NSSet setWithArray:[document.classes allKeys]] setByAddingObjectsFromArray:DSBrowsableBuiltins()]
                              allObjects] sortedArrayUsingSelector:@selector(compare:)]) {
        if ([name isEqualToString:kFirstResponderClass] || [name isEqualToString:base]) continue;
        if ([self isClass:name kindOf:base document:document]) [classes addObject:name];
    }
    return classes;
}

+ (void)defineClass:(NSString *)className superclass:(NSString *)superclass
           document:(DSDocument *)document {
    if (![className length] || document.classes[className] || NSClassFromString(className)) return;
    document.classes[className] = [@{ @"Super" : superclass,
                                      @"Outlets" : [NSMutableArray array],
                                      @"Actions" : [NSMutableArray array] } mutableCopy];
}

#pragma mark - Classes browser

// AppKit classes always offered as superclasses.
static NSArray *DSBrowsableBuiltins(void) {
    return @[ @"NSObject", @"NSResponder", @"NSView", @"NSControl", @"NSButton", @"NSTextField",
              @"NSWindow", @"NSPanel", @"NSApplication", @"NSDocument", @"NSWindowController",
              @"NSTableView", @"NSMatrix", @"NSTextView", @"NSImageView", @"NSBox",
              @"NSScrollView", @"NSSlider", @"NSPopUpButton", @"NSBrowser", @"NSMenu" ];
}

+ (NSArray<NSString *> *)subclassesOf:(NSString *)className document:(DSDocument *)document {
    NSMutableSet *all = [NSMutableSet setWithArray:DSBrowsableBuiltins()];
    // The superclass chains of the document's classes.
    for (NSString *name in document.classes) {
        if ([name isEqualToString:kFirstResponderClass]) continue;
        NSString *c = name;
        for (int depth = 0; c && depth < 64; depth++) {
            [all addObject:c];
            c = [self superclassOf:c document:document];
        }
    }
    NSMutableArray *result = [NSMutableArray array];
    if (!className) {
        [result addObject:kFirstResponderClass];
    }
    for (NSString *name in all) {
        NSString *superclass = [self superclassOf:name document:document];
        if (className ? [superclass isEqualToString:className] : superclass == nil) {
            [result addObject:name];
        }
    }
    // Intermediate AppKit classes nobody shows (NSResponder under NSObject…)
    // are kept: they lead to the classes that matter.
    return [result sortedArrayUsingSelector:@selector(compare:)];
}

+ (NSArray<NSString *> *)ownOutletsOfClass:(NSString *)className document:(DSDocument *)document {
    NSArray *own = [self _definitionOf:className document:document][@"Outlets"];
    return own ?: DSBuiltinOutlets()[className] ?: @[];
}

+ (NSArray<NSString *> *)ownActionsOfClass:(NSString *)className document:(DSDocument *)document {
    if ([className isEqualToString:kFirstResponderClass]) {
        return [self _definitionOf:className document:document][@"Actions"] ?: @[];
    }
    NSArray *own = [self _definitionOf:className document:document][@"Actions"];
    return own ?: DSBuiltinActions()[className] ?: @[];
}

+ (void)setOwnOutlets:(NSArray<NSString *> *)outlets actions:(NSArray<NSString *> *)actions
              ofClass:(NSString *)className document:(DSDocument *)document {
    NSMutableDictionary *definition = [[self _definitionOf:className document:document] mutableCopy];
    if (!definition) return;
    NSMutableArray *cleanActions = [NSMutableArray array];
    for (NSString *action in actions) {
        NSString *a = [action stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (![a length]) continue;
        if (![a hasSuffix:@":"]) a = [a stringByAppendingString:@":"];
        if (![cleanActions containsObject:a]) [cleanActions addObject:a];
    }
    NSMutableArray *cleanOutlets = [NSMutableArray array];
    for (NSString *outlet in outlets) {
        NSString *o = [outlet stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([o length] && ![cleanOutlets containsObject:o]) [cleanOutlets addObject:o];
    }
    definition[@"Outlets"] = cleanOutlets;
    definition[@"Actions"] = cleanActions;
    document.classes[className] = definition;
}

#pragma mark - Source files

+ (NSString *)headerForClass:(NSString *)className document:(DSDocument *)document {
    NSString *superclass = [self superclassOf:className document:document] ?: @"NSObject";
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"/* %@.h */\n\n#import <AppKit/AppKit.h>\n\n", className];
    [s appendFormat:@"@interface %@ : %@\n{\n", className, superclass];
    for (NSString *outlet in [self ownOutletsOfClass:className document:document]) {
        [s appendFormat:@"    IBOutlet id %@;\n", outlet];
    }
    [s appendString:@"}\n"];
    NSArray *actions = [self ownActionsOfClass:className document:document];
    if ([actions count]) [s appendString:@"\n"];
    for (NSString *action in actions) {
        [s appendFormat:@"- (IBAction)%@(id)sender;\n", action];
    }
    [s appendString:@"@end\n"];
    return s;
}

+ (NSString *)implementationForClass:(NSString *)className document:(DSDocument *)document {
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"/* %@.m */\n\n#import \"%@.h\"\n\n@implementation %@\n", className, className, className];
    for (NSString *action in [self ownActionsOfClass:className document:document]) {
        [s appendFormat:@"\n- (IBAction)%@(id)sender\n{\n}\n", action];
    }
    [s appendString:@"\n@end\n"];
    return s;
}

// Removes comments, so that the scanner only sees declarations.
static NSString *DSStripComments(NSString *source) {
    NSMutableString *out = [NSMutableString string];
    NSUInteger i = 0, n = [source length];
    while (i < n) {
        unichar c = [source characterAtIndex:i];
        unichar next = i + 1 < n ? [source characterAtIndex:i + 1] : 0;
        if (c == '/' && next == '/') {
            while (i < n && [source characterAtIndex:i] != '\n') i++;
        } else if (c == '/' && next == '*') {
            NSRange end = [source rangeOfString:@"*/" options:0 range:NSMakeRange(i + 2, n - i - 2)];
            i = end.location == NSNotFound ? n : NSMaxRange(end);
            [out appendString:@" "];
        } else {
            [out appendFormat:@"%C", c];
            i++;
        }
    }
    return out;
}

+ (NSArray<NSString *> *)defineClassesFromHeader:(NSString *)source document:(DSDocument *)document {
    NSMutableArray *names = [NSMutableArray array];
    NSString *text = DSStripComments(source);
    NSScanner *scanner = [NSScanner scannerWithString:text];
    NSCharacterSet *identifier = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"];
    while (![scanner isAtEnd]) {
        if (![scanner scanUpToString:@"@interface" intoString:NULL] && ![scanner isAtEnd] &&
            ![[text substringFromIndex:[scanner scanLocation]] hasPrefix:@"@interface"]) {
            break;
        }
        if (![scanner scanString:@"@interface" intoString:NULL]) break;
        NSString *name = nil, *superclass = nil;
        [scanner scanCharactersFromSet:identifier intoString:&name];
        NSUInteger afterName = [scanner scanLocation];
        // A category "@interface X (Y)" adds no class.
        if ([scanner scanString:@":" intoString:NULL]) {
            [scanner scanCharactersFromSet:identifier intoString:&superclass];
        } else {
            [scanner setScanLocation:afterName];
        }
        NSRange endRange = [text rangeOfString:@"@end" options:0
                                         range:NSMakeRange([scanner scanLocation],
                                                           [text length] - [scanner scanLocation])];
        NSUInteger end = endRange.location == NSNotFound ? [text length] : endRange.location;
        NSString *body = [text substringWithRange:NSMakeRange([scanner scanLocation],
                                                              end - [scanner scanLocation])];
        [scanner setScanLocation:end];
        if (![name length] || ![superclass length]) continue;

        NSMutableArray *outlets = [NSMutableArray array];
        NSMutableArray *actions = [NSMutableArray array];
        // Instance variables: "IBOutlet Type *name;" or "id name;".
        NSRange open = [body rangeOfString:@"{"];
        NSRange close = [body rangeOfString:@"}"];
        if (open.location != NSNotFound && close.location != NSNotFound && close.location > open.location) {
            NSString *ivars = [body substringWithRange:NSMakeRange(NSMaxRange(open),
                                                                   close.location - NSMaxRange(open))];
            for (NSString *decl in [ivars componentsSeparatedByString:@";"]) {
                NSString *d = [decl stringByTrimmingCharactersInSet:
                               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                for (NSString *access in @[ @"@public", @"@protected", @"@private", @"@package" ]) {
                    if ([d hasPrefix:access]) d = [[d substringFromIndex:[access length]] stringByTrimmingCharactersInSet:
                                                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                }
                // Protocols, that can have commas.
                NSRange less, more;
                while ((less = [d rangeOfString:@"<"]).location != NSNotFound &&
                       (more = [d rangeOfString:@">" options:NSBackwardsSearch]).location != NSNotFound &&
                       more.location > less.location) {
                    d = [d stringByReplacingCharactersInRange:NSMakeRange(less.location, NSMaxRange(more) - less.location)
                                                   withString:@" "];
                }
                BOOL isOutlet = [d hasPrefix:@"IBOutlet"] || [d hasPrefix:@"id "] ||
                                [d hasPrefix:@"id\t"] || [d hasPrefix:@"id\n"];
                if (!isOutlet) continue;
                // One declaration can have many: "id a, b, *c;".
                for (NSString *part in [d componentsSeparatedByString:@","]) {
                    NSString *last = nil;
                    for (NSString *p in [part componentsSeparatedByCharactersInSet:[identifier invertedSet]])
                        if ([p length]) last = p;
                    if (last && ![last isEqualToString:@"id"]) [outlets addObject:last];
                }
            }
            body = [body substringFromIndex:NSMaxRange(close)];
        }
        // Actions: "- (IBAction)name:(id)sender;" or "- (void)name:(id)sender;".
        // A void method that takes something else, as setTotals:, is not one.
        for (NSString *line in [body componentsSeparatedByString:@";"]) {
            NSString *l = [line stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (![l hasPrefix:@"-"]) continue;
            NSRange ret = [l rangeOfString:@")"];
            if (ret.location == NSNotFound) continue;
            NSString *returnType = [l substringToIndex:ret.location];
            BOOL isAction = [returnType rangeOfString:@"IBAction"].location != NSNotFound;
            if (!isAction && [returnType rangeOfString:@"void"].location == NSNotFound) continue;
            NSString *rest = [[l substringFromIndex:NSMaxRange(ret)]
                              stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSArray *colons = [rest componentsSeparatedByString:@":"];
            if ([colons count] != 2) continue;          // exactly one argument
            NSString *argument = [colons[1] stringByReplacingOccurrencesOfString:@" " withString:@""];
            if (!isAction && ![argument hasPrefix:@"(id)"] && ![argument hasSuffix:@"sender"]) continue;
            NSString *selector = [colons[0] stringByTrimmingCharactersInSet:
                                  [NSCharacterSet whitespaceCharacterSet]];
            if ([selector length] && [selector rangeOfCharacterFromSet:[identifier invertedSet]].location == NSNotFound) {
                [actions addObject:[selector stringByAppendingString:@":"]];
            }
        }
        if (!document.classes[name]) {
            document.classes[name] = [NSMutableDictionary dictionary];
        }
        NSMutableDictionary *definition = [document.classes[name] mutableCopy];
        definition[@"Super"] = superclass;
        document.classes[name] = definition;
        [self setOwnOutlets:outlets actions:actions ofClass:name document:document];
        [names addObject:name];
    }
    return names;
}

@end

@implementation DSClassRef

+ (instancetype)refWithName:(NSString *)name {
    DSClassRef *ref = [[self alloc] init];
    ref->_name = [name copy];
    return ref;
}

- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[DSClassRef class]] && [((DSClassRef *)other).name isEqualToString:_name];
}

- (NSUInteger)hash {
    return [_name hash];
}

@end

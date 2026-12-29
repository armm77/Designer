/*
   Project: Designer
   Module:  DSInspectorSpecs

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSInspectorSpecs.h"
#import "DSResourcesView.h"
#import "DSDocument.h"
#import "DSPlaceholders.h"
#import "DSClassInfo.h"

@implementation DSAttributeSpec

+ (instancetype)key:(NSString *)key label:(NSString *)label type:(DSAttributeType)type {
    DSAttributeSpec *spec = [[self alloc] init];
    spec.label = label;
    spec.type = type;
    spec.getter = ^id(id object, DSDocument *document) {
        return [object valueForKey:key];
    };
    spec.setter = ^(id object, id value, DSDocument *document) {
        [object setValue:value forKey:key];
    };
    return spec;
}

+ (instancetype)key:(NSString *)key label:(NSString *)label options:(NSArray<NSArray *> *)options {
    DSAttributeSpec *spec = [self key:key label:label type:DSAttributeEnum];
    spec.options = options;
    return spec;
}

+ (instancetype)label:(NSString *)label type:(DSAttributeType)type
               getter:(DSAttributeGetter)getter setter:(DSAttributeSetter)setter {
    DSAttributeSpec *spec = [[self alloc] init];
    spec.label = label;
    spec.type = type;
    spec.getter = getter;
    spec.setter = setter;
    return spec;
}

+ (instancetype)label:(NSString *)label options:(NSArray<NSArray *> *)options
               getter:(DSAttributeGetter)getter setter:(DSAttributeSetter)setter {
    DSAttributeSpec *spec = [self label:label type:DSAttributeEnum getter:getter setter:setter];
    spec.options = options;
    return spec;
}

- (instancetype)withImages:(NSArray<NSString *> *)images columns:(NSInteger)columns {
    self.images = images;
    self.columns = columns;
    return self;
}

+ (instancetype)heading:(NSString *)title {
    return [self label:title type:DSAttributeHeading
                getter:^id(id o, DSDocument *d) { return nil; } setter:nil];
}

@end

// ── Option tables ─────────────────────────────────────────────────────────────

static NSArray *DSAlignmentOptions(void) {
    return @[ @[ @"Left", @(NSLeftTextAlignment) ], @[ @"Center", @(NSCenterTextAlignment) ],
              @[ @"Right", @(NSRightTextAlignment) ], @[ @"Justified", @(NSJustifiedTextAlignment) ],
              @[ @"Natural", @(NSNaturalTextAlignment) ] ];
}

static NSArray *DSButtonTypeOptions(void) {
    return @[ @[ @"Momentary Push", @(NSMomentaryPushInButton) ],
              @[ @"Momentary Light", @(NSMomentaryLightButton) ],
              @[ @"Momentary Change", @(NSMomentaryChangeButton) ],
              @[ @"Push On/Push Off", @(NSPushOnPushOffButton) ],
              @[ @"Toggle", @(NSToggleButton) ],
              @[ @"On/Off", @(NSOnOffButton) ],
              @[ @"Switch", @(NSSwitchButton) ],
              @[ @"Radio", @(NSRadioButton) ] ];
}

static NSArray *DSBezelOptions(void) {
    return @[ @[ @"NeXT", @(NSNeXTBezelStyle) ],
              @[ @"Rounded", @(NSRoundedBezelStyle) ],
              @[ @"Regular Square", @(NSRegularSquareBezelStyle) ],
              @[ @"Thick Square", @(NSThickSquareBezelStyle) ],
              @[ @"Thicker Square", @(NSThickerSquareBezelStyle) ],
              @[ @"Shadowless Square", @(NSShadowlessSquareBezelStyle) ],
              @[ @"Circular", @(NSCircularBezelStyle) ],
              @[ @"Textured Square", @(NSTexturedSquareBezelStyle) ],
              @[ @"Small Square", @(NSSmallSquareBezelStyle) ] ];
}

static NSArray *DSImagePositionOptions(void) {
    return @[ @[ @"Title only", @(NSNoImage) ], @[ @"Icon only", @(NSImageOnly) ],
              @[ @"Icon left", @(NSImageLeft) ], @[ @"Icon right", @(NSImageRight) ],
              @[ @"Icon below", @(NSImageBelow) ], @[ @"Icon above", @(NSImageAbove) ],
              @[ @"Icon overlaps", @(NSImageOverlaps) ] ];
}

static NSArray *DSStateOptions(void) {
    return @[ @[ @"Off", @(NSOffState) ], @[ @"On", @(NSOnState) ], @[ @"Mixed", @(NSMixedState) ] ];
}

static NSArray *DSBorderOptions(void) {
    return @[ @[ @"None", @(NSNoBorder) ], @[ @"Line", @(NSLineBorder) ],
              @[ @"Bezel", @(NSBezelBorder) ], @[ @"Groove", @(NSGrooveBorder) ] ];
}

// Interface Builder's art for the options above, in the same order.
static NSArray *DSAlignmentImages(void) {
    return @[ @"leftalign_nib", @"centeralign_nib", @"rightalign_nib", @"justifyalign_nib",
              @"naturalalign_nib" ];
}

static NSArray *DSBorderImages(void) {
    return @[ @"noborder_nib", @"line_nib", @"bezel_nib", @"ridge_nib" ];
}

static NSArray *DSImagePositionImages(void) {
    return @[ @"titleOnly_nib", @"iconOnly_nib", @"iconLeft_nib", @"iconRight_nib",
              @"iconBelow_nib", @"iconAbove_nib", @"iconCenter_nib" ];
}

// A text field's border, one choice as Interface Builder: none, line or bezel.
static DSAttributeSpec *DSTextBorderSpec(void) {
    DSAttributeSpec *spec = [DSAttributeSpec label:@"Border" type:DSAttributeEnum
        getter:^id(NSTextField *f, DSDocument *d) {
            return @([f isBezeled] ? NSBezelBorder : [f isBordered] ? NSLineBorder : NSNoBorder);
        }
        setter:^(NSTextField *f, id v, DSDocument *d) {
            NSInteger border = [v integerValue];
            [f setBezeled:border == NSBezelBorder];
            [f setBordered:border == NSLineBorder];
        }];
    spec.options = @[ @[ @"None", @(NSNoBorder) ], @[ @"Line", @(NSLineBorder) ],
                      @[ @"Bezel", @(NSBezelBorder) ] ];
    return [spec withImages:@[ @"noborder_nib", @"line_nib", @"bezel_nib" ] columns:0];
}

// The button type is not readable: find the type whose cell configuration
// matches the button's cell.
static NSButtonType DSButtonTypeOfButton(id button) {
    NSButtonCell *cell = [button isKindOfClass:[NSCell class]] ? button : [button cell];
    NSString *imageName = [[cell image] name];
    for (NSArray *option in DSButtonTypeOptions()) {
        NSButtonType type = [option[1] integerValue];
        NSButtonCell *probe = [[NSButtonCell alloc] init];
        [probe setButtonType:type];
        BOOL sameImage = (type == NSSwitchButton || type == NSRadioButton)
                         ? [[[probe image] name] isEqualToString:imageName]
                         : (imageName == nil || ![imageName hasPrefix:@"NS"]);
        if ([probe highlightsBy] == [cell highlightsBy] &&
            [probe showsStateBy] == [cell showsStateBy] && sameImage) {
            return type;
        }
    }
    return NSMomentaryPushInButton;
}

static DSAttributeSpec *DSKeySpec(void) {
    // The keys that cannot be seen are written as in a string of C.
    NSArray *names = @[ @"\\r", @"\\t", @"\\e", @"\\d" ], *keys = @[ @"\r", @"\t", @"\033", @"\177" ];
    return [DSAttributeSpec label:@"Key" type:DSAttributeString
        getter:^id(id o, DSDocument *d) {
            NSString *key = [o keyEquivalent] ?: @"";
            NSUInteger i = [keys indexOfObject:key];
            return i == NSNotFound ? key : names[i];
        }
        setter:^(id o, id v, DSDocument *d) {
            NSUInteger i = [names indexOfObject:v ?: @""];
            [(NSButtonCell *)o setKeyEquivalent:i == NSNotFound ? (v ?: @"") : keys[i]];
        }];
}

static DSAttributeSpec *DSImageNameSpec(NSString *label, NSString *key) {
    return [DSAttributeSpec label:label type:DSAttributeString
        getter:^id(id o, DSDocument *d) { return [[o valueForKey:key] name] ?: @""; }
        setter:^(id o, id v, DSDocument *d) {
            NSImage *image = [v length] ? [NSImage imageNamed:v] : nil;
            if ([v length] && !image) { NSBeep(); return; }
            [o setValue:image forKey:key];
        }];
}

static DSAttributeSpec *DSWindowStyleSpec(NSString *label, NSUInteger bit) {
    return [DSAttributeSpec label:label type:DSAttributeBool
        getter:^id(NSWindow *w, DSDocument *d) { return @(([w styleMask] & bit) != 0); }
        setter:^(NSWindow *w, id v, DSDocument *d) {
            NSUInteger mask = [v boolValue] ? ([w styleMask] | bit) : ([w styleMask] & ~bit);
            // Without a title bar the buttons have no place.
            if (mask) mask |= NSTitledWindowMask;
            [d replaceWindow:w withStyleMask:mask];
        }];
}

static DSAttributeSpec *DSWindowDesignSpec(NSString *label, NSString *key) {
    return [DSAttributeSpec label:label type:DSAttributeBool
        getter:^id(NSWindow *w, DSDocument *d) { return [d designValueForKey:key ofWindow:w]; }
        setter:^(NSWindow *w, id v, DSDocument *d) {
            [d setDesignValue:@([v boolValue]) forKey:key ofWindow:w];
        }];
}


@interface DSDocument (DSInspectorSpecsPrivate)
- (void)_registerViewTree:(NSView *)view;
@end

// A cell of a matrix changes through it: in a radio matrix turning one on
// turns the others off.
static DSAttributeSpec *DSCellStateSpec(void) {
    DSAttributeSpec *spec = [DSAttributeSpec label:@"State" type:DSAttributeEnum
        getter:^id(NSCell *c, DSDocument *d) { return @([c state]); }
        setter:^(NSCell *c, id v, DSDocument *d) {
            NSMatrix *matrix = (NSMatrix *)[d viewOfPart:c];
            NSInteger row, column;
            if ([matrix isKindOfClass:[NSMatrix class]] && [matrix mode] == NSRadioModeMatrix &&
                [v integerValue] == NSOnState && [matrix getRow:&row column:&column ofCell:c]) {
                [matrix selectCellAtRow:row column:column];
            } else {
                [c setState:[v integerValue]];
            }
        }];
    spec.options = DSStateOptions();
    return spec;
}

// The attributes of a cell, those of the control of its kind.
static NSArray *DSCellSpecs(NSCell *cell) {
    NSMutableArray *specs = [NSMutableArray array];
    DSAttributeSpec *alignment =
        [[DSAttributeSpec key:@"alignment" label:@"Alignment" options:DSAlignmentOptions()]
            withImages:DSAlignmentImages() columns:0];
    NSArray *options = @[
        [DSAttributeSpec heading:@"Options"],
        [DSAttributeSpec key:@"enabled" label:@"Enabled" type:DSAttributeBool],
    ];
    DSAttributeSpec *tag = [DSAttributeSpec key:@"tag" label:@"Tag" type:DSAttributeInteger];
    DSAttributeSpec *font = [DSAttributeSpec key:@"font" label:@"Font" type:DSAttributeFont];
    if ([cell isKindOfClass:[NSButtonCell class]]) {
        DSAttributeSpec *type = [DSAttributeSpec label:@"Type" type:DSAttributeEnum
            getter:^id(NSButtonCell *c, DSDocument *d) { return @(DSButtonTypeOfButton(c)); }
            setter:^(NSButtonCell *c, id v, DSDocument *d) { [c setButtonType:[v integerValue]]; }];
        type.options = DSButtonTypeOptions();
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"title" label:@"Title" type:DSAttributeString],
            [DSAttributeSpec key:@"alternateTitle" label:@"Alt. title" type:DSAttributeString],
            DSImageNameSpec(@"Icon", @"image"),
            DSImageNameSpec(@"Alt. icon", @"alternateImage"),
            DSKeySpec(),
            type, DSCellStateSpec(), tag, font,
        ]];
        [specs addObjectsFromArray:options];
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"continuous" label:@"Continuous" type:DSAttributeBool],
            [DSAttributeSpec key:@"bordered" label:@"Bordered" type:DSAttributeBool],
            [DSAttributeSpec key:@"transparent" label:@"Transparent" type:DSAttributeBool],
            alignment,
            [[DSAttributeSpec key:@"imagePosition" label:@"Icon Position"
                          options:DSImagePositionOptions()]
                withImages:DSImagePositionImages() columns:0],
        ]];
    } else {
        if ([cell isKindOfClass:[NSFormCell class]]) {
            [specs addObject:[DSAttributeSpec key:@"title" label:@"Title" type:DSAttributeString]];
        }
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"stringValue" label:@"Text" type:DSAttributeString], tag, font ]];
        [specs addObjectsFromArray:options];
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"editable" label:@"Editable" type:DSAttributeBool],
            [DSAttributeSpec key:@"selectable" label:@"Selectable" type:DSAttributeBool],
            alignment,
        ]];
    }
    return specs;
}

static NSArray *DSColumnSpecs(void) {
    return @[
        [DSAttributeSpec label:@"Title" type:DSAttributeString
            getter:^id(NSTableColumn *c, DSDocument *d) { return [[c headerCell] stringValue]; }
            setter:^(NSTableColumn *c, id v, DSDocument *d) { [[c headerCell] setStringValue:v ?: @""]; }],
        [DSAttributeSpec key:@"identifier" label:@"Identifier" type:DSAttributeString],
        [DSAttributeSpec key:@"width" label:@"Width" type:DSAttributeDouble],
        [DSAttributeSpec key:@"minWidth" label:@"Minimum" type:DSAttributeDouble],
        [DSAttributeSpec key:@"maxWidth" label:@"Maximum" type:DSAttributeDouble],
        [DSAttributeSpec heading:@"Options"],
        [DSAttributeSpec key:@"editable" label:@"Editable" type:DSAttributeBool],
        [DSAttributeSpec key:@"resizable" label:@"Resizable" type:DSAttributeBool],
        [[DSAttributeSpec label:@"Title Alignment" options:DSAlignmentOptions()
            getter:^id(NSTableColumn *c, DSDocument *d) { return @([[c headerCell] alignment]); }
            setter:^(NSTableColumn *c, id v, DSDocument *d) { [[c headerCell] setAlignment:[v integerValue]]; }]
            withImages:DSAlignmentImages() columns:0],
        [[DSAttributeSpec label:@"Contents Alignment" options:DSAlignmentOptions()
            getter:^id(NSTableColumn *c, DSDocument *d) { return @([[c dataCell] alignment]); }
            setter:^(NSTableColumn *c, id v, DSDocument *d) { [[c dataCell] setAlignment:[v integerValue]]; }]
            withImages:DSAlignmentImages() columns:0],
    ];
}

// A Bool attribute of a scroll view's document view (table, text).
static DSAttributeSpec *DSDocumentViewBool(NSString *label, NSString *key) {
    return [DSAttributeSpec label:label type:DSAttributeBool
        getter:^id(NSScrollView *s, DSDocument *d) { return [[s documentView] valueForKey:key]; }
        setter:^(NSScrollView *s, id v, DSDocument *d) {
            [[s documentView] setValue:@([v boolValue]) forKey:key];
        }];
}

static NSArray *DSTableSpecs(void) {
    return @[
        [DSAttributeSpec heading:@"Table"],
        [DSAttributeSpec label:@"Columns" type:DSAttributeText
            getter:^id(NSScrollView *s, DSDocument *d) {
                NSMutableArray *titles = [NSMutableArray array];
                for (NSTableColumn *c in [[s documentView] tableColumns]) {
                    [titles addObject:[[c headerCell] stringValue] ?: @""];
                }
                return [titles componentsJoinedByString:@"\n"];
            }
            setter:^(NSScrollView *s, id v, DSDocument *d) {
                NSTableView *table = [s documentView];
                NSArray *lines = [v componentsSeparatedByString:@"\n"];
                NSMutableArray *titles = [NSMutableArray array];
                for (NSString *line in lines) if ([line length]) [titles addObject:line];
                if (![titles count]) [titles addObject:@"Column"];
                NSUInteger count = [[table tableColumns] count];
                while ([[table tableColumns] count] > [titles count]) {
                    [table removeTableColumn:[[table tableColumns] lastObject]];
                }
                while ([[table tableColumns] count] < [titles count]) {
                    NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier:
                        [NSString stringWithFormat:@"%lu", (unsigned long)[[table tableColumns] count]]];
                    [table addTableColumn:c];
                }
                // The widths set in a column's inspector stay while the
                // number of columns does.
                CGFloat width = ([s contentSize].width - 4) / [titles count];
                BOOL sameCount = count == [titles count];
                [[table tableColumns] enumerateObjectsUsingBlock:^(NSTableColumn *c, NSUInteger i, BOOL *stop) {
                    [[c headerCell] setStringValue:titles[i]];
                    if (!sameCount) [c setWidth:width];
                }];
                [table tile];
            }],
        DSDocumentViewBool(@"Multiple selection", @"allowsMultipleSelection"),
        DSDocumentViewBool(@"Empty selection", @"allowsEmptySelection"),
        DSDocumentViewBool(@"Column reordering", @"allowsColumnReordering"),
        DSDocumentViewBool(@"Column resizing", @"allowsColumnResizing"),
        DSDocumentViewBool(@"Draws grid", @"drawsGrid"),
    ];
}

static NSArray *DSTextViewSpecs(void) {
    return @[
        [DSAttributeSpec heading:@"Text"],
        [DSAttributeSpec label:@"Text" type:DSAttributeText
            getter:^id(NSScrollView *s, DSDocument *d) { return [[s documentView] string]; }
            setter:^(NSScrollView *s, id v, DSDocument *d) { [[s documentView] setString:v ?: @""]; }],
        DSDocumentViewBool(@"Editable", @"editable"),
        DSDocumentViewBool(@"Selectable", @"selectable"),
        DSDocumentViewBool(@"Rich text", @"richText"),
        DSDocumentViewBool(@"Draws background", @"drawsBackground"),
    ];
}

static void DSSetMatrixTitles(NSMatrix *matrix, NSString *text) {
    NSMutableArray *titles = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if ([line length]) [titles addObject:line];
    }
    if (![titles count]) return;
    NSInteger columns = MAX(1, [matrix numberOfColumns]);
    NSInteger rows = ([titles count] + columns - 1) / columns;
    BOOL form = [matrix isKindOfClass:[NSForm class]];
    while ([matrix numberOfRows] > rows) [matrix removeRow:[matrix numberOfRows] - 1];
    while ([matrix numberOfRows] < rows) {
        if (form) [(NSForm *)matrix addEntry:@""];
        else [matrix addRow];
    }
    for (NSUInteger i = 0; i < [titles count]; i++) {
        [[matrix cellAtRow:i / columns column:i % columns] setTitle:titles[i]];
    }
    [matrix sizeToCells];
}

static void DSSetTabLabels(NSTabView *tabs, NSString *text, DSDocument *document) {
    NSMutableArray *labels = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if ([line length]) [labels addObject:line];
    }
    if (![labels count]) return;
    while ([tabs numberOfTabViewItems] > (NSInteger)[labels count]) {
        [tabs removeTabViewItem:[[tabs tabViewItems] lastObject]];
    }
    while ([tabs numberOfTabViewItems] < (NSInteger)[labels count]) {
        NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:
            [NSString stringWithFormat:@"%ld", (long)[tabs numberOfTabViewItems]]];
        [tabs addTabViewItem:item];
    }
    [[tabs tabViewItems] enumerateObjectsUsingBlock:^(NSTabViewItem *item, NSUInteger i, BOOL *stop) {
        [item setLabel:labels[i]];
    }];
    [tabs setNeedsDisplay:YES];
    [document _registerViewTree:tabs];
}

@implementation DSInspectorSpecs

+ (NSString *)inspectorTitleForObject:(id)object document:(DSDocument *)document {
    if (object == document.owner) return @"File's Owner Inspector";
    if (object == document.firstResponder) return @"First Responder Inspector";
    if ([object isKindOfClass:[DSResourceRef class]]) {
        return ((DSResourceRef *)object).sound ? @"Sound Inspector" : @"Image Inspector";
    }
    if ([object isKindOfClass:[DSClassRef class]]) {
        return @"Class Inspector";   // as Interface Builder
    }
    if ([object isKindOfClass:[DSObjectProxy class]] || [document customClassForObject:object]) {
        return [NSString stringWithFormat:@"%@ Inspector", [document classNameForObject:object]];
    }
    // As Interface Builder: "Window Inspector", "Button Inspector".
    NSString *className = NSStringFromClass([object class]);
    if ([className hasPrefix:@"NS"] && [className length] > 2) {
        className = [className substringFromIndex:2];
    }
    return [NSString stringWithFormat:@"%@ Inspector", className];
}

+ (NSArray<DSAttributeSpec *> *)attributesForObject:(id)object document:(DSDocument *)document {
    NSMutableArray *specs = [NSMutableArray array];

    if ([object isKindOfClass:[DSClassRef class]]) {
        NSString *name = ((DSClassRef *)object).name;
        BOOL custom = [DSClassInfo isCustomClass:name document:document];
        DSAttributeSetter renamer = ^(DSClassRef *r, id v, DSDocument *d) {
            if (![d renameClass:r.name to:v]) { NSBeep(); return; }
            [d setSelection:@[ [DSClassRef refWithName:v] ]];
        };
        DSAttributeSetter superSetter = ^(DSClassRef *r, id v, DSDocument *d) {
            if (![v length] || [v isEqualToString:r.name] ||
                [DSClassInfo isClass:v kindOf:r.name document:d]) { NSBeep(); return; }
            NSMutableDictionary *def = [d.classes[r.name] mutableCopy];
            def[@"Super"] = v;
            d.classes[r.name] = def;
            [d classesDidChange];
        };
        DSAttributeSetter outletSetter = ^(DSClassRef *r, id v, DSDocument *d) {
            [DSClassInfo setOwnOutlets:[v componentsSeparatedByString:@"\n"]
                               actions:[DSClassInfo ownActionsOfClass:r.name document:d]
                               ofClass:r.name document:d];
            [d classesDidChange];
        };
        DSAttributeSetter actionSetter = ^(DSClassRef *r, id v, DSDocument *d) {
            [DSClassInfo setOwnOutlets:[DSClassInfo ownOutletsOfClass:r.name document:d]
                               actions:[v componentsSeparatedByString:@"\n"]
                               ofClass:r.name document:d];
            [d classesDidChange];
        };
        BOOL firstResponder = [name isEqualToString:@"FirstResponder"];
        if (firstResponder && !document.classes[name]) {
            document.classes[name] = [@{ @"Super" : @"NSObject", @"Actions" : @[] } mutableCopy];
        }
        [specs addObjectsFromArray:@[
            [DSAttributeSpec label:@"Class" type:DSAttributeString
                getter:^id(DSClassRef *r, DSDocument *d) { return r.name; }
                setter:custom ? renamer : nil],
            [DSAttributeSpec label:@"Superclass" type:DSAttributeString
                getter:^id(DSClassRef *r, DSDocument *d) {
                    return [DSClassInfo superclassOf:r.name document:d] ?: @"";
                }
                setter:custom ? superSetter : nil],
            [DSAttributeSpec label:@"Outlets" type:DSAttributeText
                getter:^id(DSClassRef *r, DSDocument *d) {
                    return [[DSClassInfo ownOutletsOfClass:r.name document:d] componentsJoinedByString:@"\n"];
                }
                setter:custom ? outletSetter : nil],
            [DSAttributeSpec label:@"Actions" type:DSAttributeText
                getter:^id(DSClassRef *r, DSDocument *d) {
                    return [[DSClassInfo ownActionsOfClass:r.name document:d] componentsJoinedByString:@"\n"];
                }
                setter:(custom || firstResponder) ? actionSetter : nil],
            [DSAttributeSpec label:@"Inherited outlets" type:DSAttributeText
                getter:^id(DSClassRef *r, DSDocument *d) {
                    NSMutableArray *all = [[DSClassInfo outletsOfClass:r.name document:d] mutableCopy];
                    [all removeObjectsInArray:[DSClassInfo ownOutletsOfClass:r.name document:d]];
                    return [all componentsJoinedByString:@"\n"];
                }
                setter:nil],
        ]];
        return specs;
    }

    // Name of top-level objects and class of placeholders and custom objects.
    BOOL topLevel = [object isKindOfClass:[NSWindow class]] ||
                    [object isKindOfClass:[NSMenu class]] ||
                    [object isKindOfClass:[DSObjectProxy class]];
    if (topLevel) {
        [specs addObject:[DSAttributeSpec label:@"Name" type:DSAttributeString
            getter:^id(id o, DSDocument *d) { return [d nameForObject:o]; }
            setter:^(id o, id v, DSDocument *d) { if (![d setName:v forObject:o]) NSBeep(); }]];
    }
    if (object == document.owner || [object isKindOfClass:[DSObjectProxy class]] ||
        [object isKindOfClass:[DSCustomView class]]) {
        [specs addObject:[DSAttributeSpec label:@"Class" type:DSAttributeString
            getter:^id(id o, DSDocument *d) { return [d classNameForObject:o]; }
            setter:^(id o, id v, DSDocument *d) {
                if ([v length]) [d setCustomClass:v forObject:o]; else NSBeep();
            }]];
    }
    if (object == document.firstResponder || object == document.owner ||
        [object isKindOfClass:[DSObjectProxy class]]) {
        return specs;
    }

    if ([object isKindOfClass:[NSCell class]]) return DSCellSpecs(object);
    if ([object isKindOfClass:[NSTableColumn class]]) return DSColumnSpecs();

    if ([object isKindOfClass:[NSMenuItem class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec label:@"Title" type:DSAttributeString
                getter:^id(NSMenuItem *i, DSDocument *d) { return [i title]; }
                setter:^(NSMenuItem *i, id v, DSDocument *d) {
                    [i setTitle:v ?: @""];
                    if ([i submenu]) [[i submenu] setTitle:v ?: @""];
                }],
            DSKeySpec(),
            [DSAttributeSpec key:@"tag" label:@"Tag" type:DSAttributeInteger],
            [DSAttributeSpec key:@"enabled" label:@"Enabled" type:DSAttributeBool],
            [DSAttributeSpec key:@"state" label:@"State" options:@[
                @[ @"Off", @(NSOffState) ], @[ @"On", @(NSOnState) ], @[ @"Mixed", @(NSMixedState) ] ]],
        ]];
        return specs;
    }
    if ([object isKindOfClass:[NSMenu class]]) {
        [specs addObject:[DSAttributeSpec key:@"title" label:@"Title" type:DSAttributeString]];
        return specs;
    }

    if ([object isKindOfClass:[NSWindow class]]) {
        // Interface Builder 4.2's attributes, in its order: DSInspectorController
        // lays them out as IB does (Title; Backing and Controls side by side;
        // Options), so a window's pane has no headings here.
        DSAttributeSpec *backing = [DSAttributeSpec label:@"Backing" type:DSAttributeEnum
            getter:^id(NSWindow *w, DSDocument *d) {
                return [d designValueForKey:@"backingType" ofWindow:w];
            }
            setter:^(NSWindow *w, id v, DSDocument *d) {
                [d setDesignValue:v forKey:@"backingType" ofWindow:w];
            }];
        backing.options = @[ @[ @"Nonretained", @(NSBackingStoreNonretained) ],
                             @[ @"Retained",    @(NSBackingStoreRetained) ],
                             @[ @"Buffered",    @(NSBackingStoreBuffered) ] ];
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"title" label:@"Title" type:DSAttributeString],
            backing,
            DSWindowStyleSpec(@"Miniaturize", NSMiniaturizableWindowMask),
            DSWindowStyleSpec(@"Close", NSClosableWindowMask),
            DSWindowStyleSpec(@"Resize bar", NSResizableWindowMask),
            DSWindowDesignSpec(@"Release when closed", @"releasedWhenClosed"),
            DSWindowDesignSpec(@"Hide on deactivate", @"hidesOnDeactivate"),
            [DSAttributeSpec label:@"Visible at launch time" type:DSAttributeBool
                getter:^id(NSWindow *w, DSDocument *d) { return @([d isVisibleAtLaunch:w]); }
                setter:^(NSWindow *w, id v, DSDocument *d) {
                    [d setVisibleAtLaunch:[v boolValue] forWindow:w];
                }],
            DSWindowDesignSpec(@"Deferred", @"deferred"),
            DSWindowDesignSpec(@"One shot", @"oneShot"),
            [DSAttributeSpec label:@"Dynamic depth limit" type:DSAttributeBool
                getter:^id(NSWindow *w, DSDocument *d) { return @([w hasDynamicDepthLimit]); }
                setter:^(NSWindow *w, id v, DSDocument *d) { [w setDynamicDepthLimit:[v boolValue]]; }],
            // In the place of IB's "Wants to be color", which GNUstep has not.
            [DSAttributeSpec key:@"excludedFromWindowsMenu" label:@"Not in Windows menu"
                            type:DSAttributeBool],
        ]];
        return specs;
    }

    if ([object isKindOfClass:[NSScrollView class]]) {
        [specs addObjectsFromArray:@[
            [[DSAttributeSpec key:@"borderType" label:@"Border" options:DSBorderOptions()]
                withImages:DSBorderImages() columns:0],
            [DSAttributeSpec heading:@"Scrollers"],
            [DSAttributeSpec key:@"hasVerticalScroller" label:@"Vertical" type:DSAttributeBool],
            [DSAttributeSpec key:@"hasHorizontalScroller" label:@"Horizontal" type:DSAttributeBool],
        ]];
        id document = [(NSScrollView *)object documentView];
        if ([document isKindOfClass:[NSTableView class]]) {
            [specs addObjectsFromArray:DSTableSpecs()];
        } else if ([document isKindOfClass:[NSTextView class]]) {
            [specs addObjectsFromArray:DSTextViewSpecs()];
        }
    }
    if ([object isKindOfClass:[NSBrowser class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec label:@"Title" type:DSAttributeString
                getter:^id(NSBrowser *b, DSDocument *d) { return [b titleOfColumn:0] ?: @""; }
                setter:^(NSBrowser *b, id v, DSDocument *d) { [b setTitle:v ?: @"" ofColumn:0]; }],
            [DSAttributeSpec key:@"maxVisibleColumns" label:@"Columns" type:DSAttributeInteger],
            [DSAttributeSpec key:@"titled" label:@"Titled" type:DSAttributeBool],
            [DSAttributeSpec key:@"separatesColumns" label:@"Separate columns" type:DSAttributeBool],
            [DSAttributeSpec key:@"allowsMultipleSelection" label:@"Multiple selection"
                            type:DSAttributeBool],
            [DSAttributeSpec key:@"hasHorizontalScroller" label:@"Horizontal scroller"
                            type:DSAttributeBool],
        ]];
    }
    if ([object isKindOfClass:[NSMatrix class]]) {
        BOOL form = [object isKindOfClass:[NSForm class]];
        [specs addObject:[DSAttributeSpec label:form ? @"Fields" : @"Cells" type:DSAttributeText
            getter:^id(NSMatrix *m, DSDocument *d) {
                NSMutableArray *titles = [NSMutableArray array];
                for (NSCell *cell in [m cells]) [titles addObject:[cell title] ?: @""];
                return [titles componentsJoinedByString:@"\n"];
            }
            setter:^(NSMatrix *m, id v, DSDocument *d) { DSSetMatrixTitles(m, v); }]];
        if (!form) {
            [specs addObject:[DSAttributeSpec key:@"mode" label:@"Mode" options:@[
                @[ @"Radio", @(NSRadioModeMatrix) ], @[ @"Highlight", @(NSHighlightModeMatrix) ],
                @[ @"List", @(NSListModeMatrix) ], @[ @"Track", @(NSTrackModeMatrix) ] ]]];
        }
    }
    if ([object isKindOfClass:[NSTabView class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec label:@"Tabs" type:DSAttributeText
                getter:^id(NSTabView *t, DSDocument *d) {
                    NSMutableArray *labels = [NSMutableArray array];
                    for (NSTabViewItem *item in [t tabViewItems]) [labels addObject:[item label] ?: @""];
                    return [labels componentsJoinedByString:@"\n"];
                }
                setter:^(NSTabView *t, id v, DSDocument *d) { DSSetTabLabels(t, v, d); }],
            [DSAttributeSpec label:@"Selected tab" type:DSAttributeInteger
                getter:^id(NSTabView *t, DSDocument *d) {
                    return @([t indexOfTabViewItem:[t selectedTabViewItem]]);
                }
                setter:^(NSTabView *t, id v, DSDocument *d) {
                    NSInteger i = [v integerValue];
                    if (i >= 0 && i < [t numberOfTabViewItems]) [t selectTabViewItemAtIndex:i];
                    [d _registerViewTree:t];
                }],
            [DSAttributeSpec key:@"tabViewType" label:@"Tab position" options:@[
                @[ @"Top", @(NSTopTabsBezelBorder) ], @[ @"Bottom", @(NSBottomTabsBezelBorder) ],
                @[ @"Left", @(NSLeftTabsBezelBorder) ], @[ @"Right", @(NSRightTabsBezelBorder) ],
                @[ @"None", @(NSNoTabsBezelBorder) ] ]],
        ]];
    }
    if ([object isKindOfClass:[NSComboBox class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec label:@"Items" type:DSAttributeText
                getter:^id(NSComboBox *c, DSDocument *d) {
                    return [[c objectValues] componentsJoinedByString:@"\n"];
                }
                setter:^(NSComboBox *c, id v, DSDocument *d) {
                    [c removeAllItems];
                    for (NSString *line in [v componentsSeparatedByString:@"\n"]) {
                        if ([line length]) [c addItemWithObjectValue:line];
                    }
                }],
            [DSAttributeSpec key:@"numberOfVisibleItems" label:@"Visible items" type:DSAttributeInteger],
        ]];
    }
    if ([object isKindOfClass:[NSProgressIndicator class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"minValue" label:@"Minimum" type:DSAttributeDouble],
            [DSAttributeSpec key:@"maxValue" label:@"Maximum" type:DSAttributeDouble],
            [DSAttributeSpec key:@"doubleValue" label:@"Value" type:DSAttributeDouble],
            [DSAttributeSpec key:@"indeterminate" label:@"Indeterminate" type:DSAttributeBool],
            [DSAttributeSpec key:@"bezeled" label:@"Bezeled" type:DSAttributeBool],
        ]];
    }
    if ([object isKindOfClass:[NSStepper class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"minValue" label:@"Minimum" type:DSAttributeDouble],
            [DSAttributeSpec key:@"maxValue" label:@"Maximum" type:DSAttributeDouble],
            [DSAttributeSpec key:@"doubleValue" label:@"Value" type:DSAttributeDouble],
            [DSAttributeSpec key:@"increment" label:@"Increment" type:DSAttributeDouble],
            [DSAttributeSpec key:@"autorepeat" label:@"Autorepeat" type:DSAttributeBool],
            [DSAttributeSpec key:@"valueWraps" label:@"Wraps" type:DSAttributeBool],
        ]];
    }

    if ([object isKindOfClass:[NSPopUpButton class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"pullsDown" label:@"Pull down" type:DSAttributeBool],
            [DSAttributeSpec label:@"Items" type:DSAttributeText
                getter:^id(NSPopUpButton *p, DSDocument *d) {
                    return [[p itemTitles] componentsJoinedByString:@"\n"];
                }
                setter:^(NSPopUpButton *p, id v, DSDocument *d) {
                    NSMutableArray *titles = [NSMutableArray array];
                    for (NSString *line in [v componentsSeparatedByString:@"\n"]) {
                        NSString *t = [line stringByTrimmingCharactersInSet:
                                       [NSCharacterSet whitespaceCharacterSet]];
                        if ([t length]) [titles addObject:t];
                    }
                    // The items keep their tag, key and connections.
                    for (NSInteger i = [p numberOfItems] - 1; i >= (NSInteger)[titles count]; i--) {
                        [d removeObjects:@[ [p itemAtIndex:i] ]];
                        if (i < [p numberOfItems]) [p removeItemAtIndex:i];
                    }
                    for (NSUInteger i = 0; i < [titles count]; i++) {
                        if ((NSInteger)i < [p numberOfItems]) {
                            [[p itemAtIndex:i] setTitle:titles[i]];
                        } else {
                            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:titles[i] action:NULL
                                                                   keyEquivalent:@""];
                            [d insertItem:item inMenu:[p menu] atIndex:i];
                        }
                    }
                    if (![p selectedItem] && [p numberOfItems]) [p selectItemAtIndex:0];
                }],
        ]];
    } else if ([object isKindOfClass:[NSButton class]]) {
        DSAttributeSpec *type = [DSAttributeSpec label:@"Type" type:DSAttributeEnum
            getter:^id(NSButton *b, DSDocument *d) { return @(DSButtonTypeOfButton(b)); }
            setter:^(NSButton *b, id v, DSDocument *d) { [b setButtonType:[v integerValue]]; }];
        type.options = DSButtonTypeOptions();
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"title" label:@"Title" type:DSAttributeString],
            [DSAttributeSpec key:@"alternateTitle" label:@"Alt. title" type:DSAttributeString],
            DSImageNameSpec(@"Icon", @"image"),
            DSImageNameSpec(@"Alt. icon", @"alternateImage"),
            DSKeySpec(),
            type,
            [DSAttributeSpec key:@"bezelStyle" label:@"Bezel" options:DSBezelOptions()],
            [DSAttributeSpec key:@"state" label:@"State" options:DSStateOptions()],
            [DSAttributeSpec heading:@"Options"],
            [DSAttributeSpec key:@"bordered" label:@"Bordered" type:DSAttributeBool],
            [DSAttributeSpec key:@"transparent" label:@"Transparent" type:DSAttributeBool],
            [DSAttributeSpec key:@"allowsMixedState" label:@"Mixed state" type:DSAttributeBool],
            [[DSAttributeSpec key:@"alignment" label:@"Alignment" options:DSAlignmentOptions()]
                withImages:DSAlignmentImages() columns:0],
            [[DSAttributeSpec key:@"imagePosition" label:@"Icon Position"
                          options:DSImagePositionOptions()]
                withImages:DSImagePositionImages() columns:0],
        ]];
    } else if ([object isKindOfClass:[NSTextField class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"stringValue" label:@"Text" type:DSAttributeString],
            [DSAttributeSpec key:@"placeholderString" label:@"Placeholder" type:DSAttributeString],
            [DSAttributeSpec key:@"textColor" label:@"Text Color" type:DSAttributeColor],
            [DSAttributeSpec key:@"backgroundColor" label:@"Background" type:DSAttributeColor],
            [[DSAttributeSpec key:@"alignment" label:@"Alignment" options:DSAlignmentOptions()]
                withImages:DSAlignmentImages() columns:0],
            DSTextBorderSpec(),
            [DSAttributeSpec heading:@"Options"],
            [DSAttributeSpec key:@"editable" label:@"Editable" type:DSAttributeBool],
            [DSAttributeSpec key:@"selectable" label:@"Selectable" type:DSAttributeBool],
            [DSAttributeSpec key:@"drawsBackground" label:@"Background" type:DSAttributeBool],
        ]];
    } else if ([object isKindOfClass:[NSSlider class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"minValue" label:@"Minimum" type:DSAttributeDouble],
            [DSAttributeSpec key:@"maxValue" label:@"Maximum" type:DSAttributeDouble],
            [DSAttributeSpec key:@"doubleValue" label:@"Current" type:DSAttributeDouble],
            [DSAttributeSpec key:@"numberOfTickMarks" label:@"Tick marks" type:DSAttributeInteger],
            [DSAttributeSpec key:@"allowsTickMarkValuesOnly" label:@"Stop on tick marks"
                            type:DSAttributeBool],
        ]];
    } else if ([object isKindOfClass:[NSColorWell class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"color" label:@"Color" type:DSAttributeColor],
            [DSAttributeSpec key:@"bordered" label:@"Bordered" type:DSAttributeBool],
        ]];
    } else if ([object isKindOfClass:[NSImageView class]]) {
        [specs addObjectsFromArray:@[
            DSImageNameSpec(@"Icon", @"image"),
            [DSAttributeSpec key:@"imageScaling" label:@"Scaling" options:@[
                @[ @"Proportionally", @(NSImageScaleProportionallyDown) ],
                @[ @"To fit", @(NSImageScaleAxesIndependently) ],
                @[ @"None", @(NSImageScaleNone) ] ]],
            [[DSAttributeSpec key:@"imageFrameStyle" label:@"Border" options:@[
                @[ @"None", @(NSImageFrameNone) ], @[ @"Photo", @(NSImageFramePhoto) ],
                @[ @"Gray bezel", @(NSImageFrameGrayBezel) ], @[ @"Groove", @(NSImageFrameGroove) ],
                @[ @"Button", @(NSImageFrameButton) ] ]]
                withImages:@[ @"noborder_nib", @"photoframe_nib", @"bezel_nib", @"ridge_nib",
                              @"button_nib" ] columns:0],
            // In a 3 x 3 grid, as the image sits in the view.
            [[DSAttributeSpec key:@"imageAlignment" label:@"Alignment" options:@[
                @[ @"Top left", @(NSImageAlignTopLeft) ], @[ @"Top", @(NSImageAlignTop) ],
                @[ @"Top right", @(NSImageAlignTopRight) ], @[ @"Left", @(NSImageAlignLeft) ],
                @[ @"Center", @(NSImageAlignCenter) ], @[ @"Right", @(NSImageAlignRight) ],
                @[ @"Bottom left", @(NSImageAlignBottomLeft) ], @[ @"Bottom", @(NSImageAlignBottom) ],
                @[ @"Bottom right", @(NSImageAlignBottomRight) ] ]]
                withImages:@[ @"iconTopLeft_nib", @"iconTop_nib", @"iconTopRight_nib",
                              @"iconCenterLeft_nib", @"iconCenter_nib", @"iconCenterRight_nib",
                              @"iconBottomLeft_nib", @"iconBottom_nib", @"iconBottomRight_nib" ]
                   columns:3],
            [DSAttributeSpec heading:@"Options"],
            [DSAttributeSpec key:@"editable" label:@"Editable" type:DSAttributeBool],
        ]];
    } else if ([object isKindOfClass:[NSBox class]]) {
        [specs addObjectsFromArray:@[
            [DSAttributeSpec key:@"title" label:@"Title" type:DSAttributeString],
            [DSAttributeSpec key:@"titlePosition" label:@"Title position" options:@[
                @[ @"No title", @(NSNoTitle) ], @[ @"Above top", @(NSAboveTop) ],
                @[ @"At top", @(NSAtTop) ], @[ @"Below top", @(NSBelowTop) ],
                @[ @"Above bottom", @(NSAboveBottom) ], @[ @"At bottom", @(NSAtBottom) ],
                @[ @"Below bottom", @(NSBelowBottom) ] ]],
            [DSAttributeSpec key:@"boxType" label:@"Box type" options:@[
                @[ @"Primary", @(NSBoxPrimary) ], @[ @"Secondary", @(NSBoxSecondary) ],
                @[ @"Separator", @(NSBoxSeparator) ], @[ @"Old style", @(NSBoxOldStyle) ] ]],
            [[DSAttributeSpec key:@"borderType" label:@"Border" options:DSBorderOptions()]
                withImages:DSBorderImages() columns:0],
        ]];
    }

    // Shared attributes, placed as Interface Builder: Tag and Font with the
    // fields at the top, the switches in the Options box.
    NSMutableArray *fields = [NSMutableArray array];
    NSMutableArray *switches = [NSMutableArray array];
    if ([object isKindOfClass:[NSControl class]]) {
        [fields addObjectsFromArray:@[
            [DSAttributeSpec key:@"tag" label:@"Tag" type:DSAttributeInteger],
            [DSAttributeSpec key:@"font" label:@"Font" type:DSAttributeFont],
        ]];
        [switches addObjectsFromArray:@[
            [DSAttributeSpec key:@"enabled" label:@"Enabled" type:DSAttributeBool],
            [DSAttributeSpec key:@"continuous" label:@"Continuous" type:DSAttributeBool],
        ]];
    }
    if ([object isKindOfClass:[NSView class]]) {
        [switches addObject:[DSAttributeSpec key:@"hidden" label:@"Hidden" type:DSAttributeBool]];
    }
    if ([fields count] || [switches count]) {
        // The top fields end at the first box (a heading or a set of images).
        NSUInteger top = [specs indexOfObjectPassingTest:^BOOL(DSAttributeSpec *s, NSUInteger i, BOOL *stop) {
            return s.type == DSAttributeHeading || s.images != nil || s.type == DSAttributeBool;
        }];
        if (top == NSNotFound) top = [specs count];
        [specs insertObjects:fields atIndexes:
            [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(top, [fields count])]];

        // Then the switches go at the end of the Options box, made if missing.
        NSUInteger options = [specs indexOfObjectPassingTest:^BOOL(DSAttributeSpec *s, NSUInteger i, BOOL *stop) {
            return s.type == DSAttributeHeading && [s.label isEqualToString:@"Options"];
        }];
        if (options == NSNotFound) {
            // Switches left without a box join the new Options box.
            NSMutableArray *loose = [NSMutableArray array];
            for (DSAttributeSpec *s in specs) {
                if (s.type == DSAttributeHeading) break;
                if (s.type == DSAttributeBool) [loose addObject:s];
            }
            [specs removeObjectsInArray:loose];
            [specs addObject:[DSAttributeSpec heading:@"Options"]];
            [specs addObjectsFromArray:loose];
            [specs addObjectsFromArray:switches];
        } else {
            NSUInteger end = options + 1;
            while (end < [specs count] && ((DSAttributeSpec *)specs[end]).type == DSAttributeBool &&
                   !((DSAttributeSpec *)specs[end]).images) {
                end++;
            }
            [specs insertObjects:switches atIndexes:
                [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(end, [switches count])]];
        }
    }
    return specs;
}

@end

/*
   Project: Designer
   Module:  DSPaletteItems

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSPaletteItems.h"
#import "DSFormatters.h"
#import "DSPlaceholders.h"
#import "DSIcons.h"

NSString *const DSPaletteItemPboardType = @"DSPaletteItemPboardType";

NSString *const DSPaletteWindows = @"Windows";
NSString *const DSPaletteViews   = @"Views";
NSString *const DSPaletteMenus   = @"Menus";
NSString *const DSPaletteTabulation = @"Tabulation";
NSString *const DSPaletteData    = @"Data";
NSString *const DSPaletteMore    = @"More";

NSString *const DSPaletteItemWindow = @"Window";
NSString *const DSPaletteItemPanel  = @"Panel";
NSString *const DSPaletteItemObject = @"Object";
NSString *const DSPaletteItemNumberFormatter = @"NumberFormatter";
NSString *const DSPaletteItemDateFormatter   = @"DateFormatter";

static NSString *const kButton     = @"Button";
static NSString *const kSwitch     = @"Switch";
static NSString *const kRadio      = @"Radio";
static NSString *const kTextField  = @"TextField";
static NSString *const kTitle      = @"Title";
static NSString *const kSecure     = @"SecureTextField";
static NSString *const kPopUp      = @"PopUpButton";
static NSString *const kSliderH    = @"HorizontalSlider";
static NSString *const kSliderV    = @"VerticalSlider";
static NSString *const kColorWell  = @"ColorWell";
static NSString *const kImageView  = @"ImageView";
static NSString *const kBox        = @"Box";
static NSString *const kSeparator  = @"Separator";
static NSString *const kCustomView = @"CustomView";
// Tabulation and data views
static NSString *const kBrowser   = @"Browser";
static NSString *const kTable     = @"TableView";
static NSString *const kOutline   = @"OutlineView";
static NSString *const kForm      = @"Form";
static NSString *const kMatrix    = @"RadioMatrix";
static NSString *const kTabView   = @"TabView";
static NSString *const kTextView  = @"TextView";
static NSString *const kScroll    = @"ScrollView";
static NSString *const kComboBox  = @"ComboBox";
static NSString *const kProgress  = @"ProgressIndicator";
static NSString *const kStepper   = @"Stepper";
static NSString *const kSearch    = @"SearchField";
// Menus
static NSString *const kMenuItem     = @"Menu:Item";
static NSString *const kMenuSubmenu  = @"Menu:Submenu";
static NSString *const kMenuInfo     = @"Menu:Info";
static NSString *const kMenuDocument = @"Menu:Document";
static NSString *const kMenuEdit     = @"Menu:Edit";
static NSString *const kMenuFormat   = @"Menu:Format";
static NSString *const kMenuFind     = @"Menu:Find";
static NSString *const kMenuWindows  = @"Menu:Windows";
static NSString *const kMenuServices = @"Menu:Services";
static NSString *const kMenuPrint    = @"Menu:Print";
static NSString *const kMenuHide     = @"Menu:Hide";
static NSString *const kMenuQuit     = @"Menu:Quit";
static NSString *const kMenuFont     = @"Menu:Font";
static NSString *const kMenuText     = @"Menu:Text";
static NSString *const kMenuColors   = @"Menu:Colors...";

static NSArray *DSMenuSpec(NSString *item);

@implementation DSPaletteItems

static NSMutableArray<Class> *gProviders;

+ (BOOL)registerPaletteClass:(Class)providerClass {
    if (![providerClass respondsToSelector:@selector(paletteName)] ||
        ![providerClass respondsToSelector:@selector(paletteItems)] ||
        ![providerClass respondsToSelector:@selector(frameForPaletteItem:)] ||
        ![providerClass respondsToSelector:@selector(createViewForPaletteItem:)]) {
        return NO;
    }
    if (!gProviders) gProviders = [NSMutableArray array];
    if (![gProviders containsObject:providerClass]) [gProviders addObject:providerClass];
    return YES;
}

// Items of loaded palettes are "Ext:<palette>:<item>".
static Class DSProviderNamed(NSString *palette) {
    for (Class c in gProviders) if ([[c paletteName] isEqualToString:palette]) return c;
    return Nil;
}

static Class DSProviderForItem(NSString *item, NSString **localItem) {
    if (![item hasPrefix:@"Ext:"]) return Nil;
    NSArray *parts = [item componentsSeparatedByString:@":"];
    if ([parts count] < 3) return Nil;
    if (localItem) *localItem = [[parts subarrayWithRange:NSMakeRange(2, [parts count] - 2)]
                                 componentsJoinedByString:@":"];
    return DSProviderNamed(parts[1]);
}

+ (NSArray<NSString *> *)palettes {
    // The order of Interface Builder 4.2.
    NSMutableArray *palettes = [@[ DSPaletteMenus, DSPaletteViews, DSPaletteWindows,
                                   DSPaletteData, DSPaletteTabulation, DSPaletteMore ] mutableCopy];
    for (Class c in gProviders) [palettes addObject:[c paletteName]];
    return palettes;
}

+ (NSString *)titleForPalette:(NSString *)palette {
    NSDictionary *titles = @{ DSPaletteData : @"DataViews", DSPaletteTabulation : @"TabulationViews",
                              DSPaletteMore : @"MoreViews" };
    return titles[palette] ?: palette;
}

+ (NSImage *)iconForPalette:(NSString *)palette {
    Class provider = DSProviderNamed(palette);
    if (provider) {
        NSImage *icon = [provider respondsToSelector:@selector(paletteIcon)] ? [provider paletteIcon] : nil;
        return icon ?: [DSIcons iconNamed:DSIconPaletteViews];
    }
    if ([palette isEqualToString:DSPaletteWindows]) return [DSIcons iconNamed:DSIconPaletteWindows];
    if ([palette isEqualToString:DSPaletteMenus]) return [DSIcons iconNamed:DSIconPaletteMenus];
    if ([palette isEqualToString:DSPaletteTabulation]) return [DSIcons iconNamed:DSIconPaletteTabulation];
    if ([palette isEqualToString:DSPaletteData]) return [DSIcons iconNamed:DSIconPaletteData];
    if ([palette isEqualToString:DSPaletteMore]) return [DSIcons iconNamed:DSIconPaletteMore];
    return [DSIcons iconNamed:DSIconPaletteViews];
}

+ (NSArray<NSString *> *)itemsForPalette:(NSString *)palette {
    Class provider = DSProviderNamed(palette);
    if (provider) {
        NSMutableArray *items = [NSMutableArray array];
        for (NSString *item in [provider paletteItems]) {
            [items addObject:[NSString stringWithFormat:@"Ext:%@:%@", palette, item]];
        }
        return items;
    }
    if ([palette isEqualToString:DSPaletteWindows]) {
        // As Interface Builder: only windows; Classes > Instantiate adds objects.
        return @[ DSPaletteItemWindow, DSPaletteItemPanel ];
    }
    if ([palette isEqualToString:DSPaletteMenus]) {
        return @[ kMenuInfo, kMenuDocument, kMenuEdit, kMenuFormat, kMenuWindows, kMenuServices,
                  kMenuFont, kMenuText, kMenuFind, kMenuColors, kMenuItem, kMenuSubmenu ];
    }
    if ([palette isEqualToString:DSPaletteTabulation]) {
        return @[ kBrowser, kTable ];
    }
    if ([palette isEqualToString:DSPaletteData]) {
        return @[ kTextView, kImageView, kScroll, DSPaletteItemNumberFormatter,
                  DSPaletteItemDateFormatter, kComboBox, kSecure ];
    }
    if ([palette isEqualToString:DSPaletteMore]) {
        return @[ kRadio, kSeparator, kProgress, kStepper, kSearch, kOutline, kTabView ];
    }
    return @[ kTextField, kTitle, kPopUp, kButton, kBox, kSliderV, kForm, kSwitch,
              kColorWell, kMatrix, kCustomView, kSliderH ];
}

+ (NSRect)paletteFrameForItem:(NSString *)item {
    NSString *local = nil;
    Class provider = DSProviderForItem(item, &local);
    if (provider) return [provider frameForPaletteItem:local];
    static NSDictionary *frames;
    if (!frames) {
        frames = @{
            // Measured on Interface Builder 4.2 (content 262 x 152).
            DSPaletteItemWindow : [NSValue valueWithRect:NSMakeRect(43, 44, 80, 64)],
            DSPaletteItemPanel  : [NSValue valueWithRect:NSMakeRect(143, 44, 80, 64)],
            DSPaletteItemObject : [NSValue valueWithRect:NSMakeRect(178, 44, 80, 64)],
            kTextField  : [NSValue valueWithRect:NSMakeRect(5, 121, 55, 20)],
            kTitle      : [NSValue valueWithRect:NSMakeRect(87, 118, 70, 26)],
            kPopUp      : [NSValue valueWithRect:NSMakeRect(167, 121, 88, 20)],
            kButton     : [NSValue valueWithRect:NSMakeRect(5, 84, 55, 24)],
            kBox        : [NSValue valueWithRect:NSMakeRect(73, 72, 53, 43)],
            kSliderV    : [NSValue valueWithRect:NSMakeRect(140, 36, 16, 76)],
            kForm       : [NSValue valueWithRect:NSMakeRect(168, 68, 87, 43)],
            kSwitch     : [NSValue valueWithRect:NSMakeRect(5, 54, 64, 16)],
            kColorWell  : [NSValue valueWithRect:NSMakeRect(73, 37, 53, 28)],
            kMatrix     : [NSValue valueWithRect:NSMakeRect(7, 10, 60, 34)],
            kCustomView : [NSValue valueWithRect:NSMakeRect(167, 12, 88, 44)],
            kSliderH    : [NSValue valueWithRect:NSMakeRect(73, 15, 82, 16)],
            kMenuInfo     : [NSValue valueWithRect:NSMakeRect(28, 114, 96, 18)],
            kMenuDocument : [NSValue valueWithRect:NSMakeRect(28, 94, 96, 18)],
            kMenuEdit     : [NSValue valueWithRect:NSMakeRect(28, 74, 96, 18)],
            kMenuFormat   : [NSValue valueWithRect:NSMakeRect(28, 54, 96, 18)],
            kMenuWindows  : [NSValue valueWithRect:NSMakeRect(28, 34, 96, 18)],
            kMenuServices : [NSValue valueWithRect:NSMakeRect(28, 14, 96, 18)],
            kMenuFont     : [NSValue valueWithRect:NSMakeRect(138, 114, 96, 18)],
            kMenuText     : [NSValue valueWithRect:NSMakeRect(138, 94, 96, 18)],
            kMenuFind     : [NSValue valueWithRect:NSMakeRect(138, 74, 96, 18)],
            kMenuColors   : [NSValue valueWithRect:NSMakeRect(138, 54, 96, 18)],
            kMenuItem     : [NSValue valueWithRect:NSMakeRect(138, 34, 96, 18)],
            kMenuSubmenu  : [NSValue valueWithRect:NSMakeRect(138, 14, 96, 18)],
            kBrowser   : [NSValue valueWithRect:NSMakeRect(6, 19, 123, 115)],
            kTable     : [NSValue valueWithRect:NSMakeRect(135, 19, 122, 115)],
            kTextView  : [NSValue valueWithRect:NSMakeRect(6, 8, 80, 136)],
            kImageView : [NSValue valueWithRect:NSMakeRect(98, 82, 72, 62)],
            kScroll    : [NSValue valueWithRect:NSMakeRect(182, 82, 74, 62)],
            kComboBox  : [NSValue valueWithRect:NSMakeRect(98, 8, 74, 22)],
            kSecure    : [NSValue valueWithRect:NSMakeRect(182, 8, 74, 22)],
            DSPaletteItemNumberFormatter : [NSValue valueWithRect:NSMakeRect(125, 34, 44, 44)],
            DSPaletteItemDateFormatter   : [NSValue valueWithRect:NSMakeRect(185, 34, 44, 44)],
            kRadio     : [NSValue valueWithRect:NSMakeRect(6, 126, 90, 18)],
            kSeparator : [NSValue valueWithRect:NSMakeRect(106, 132, 150, 5)],
            kProgress  : [NSValue valueWithRect:NSMakeRect(6, 100, 150, 16)],
            kStepper   : [NSValue valueWithRect:NSMakeRect(170, 94, 19, 27)],
            kSearch    : [NSValue valueWithRect:NSMakeRect(6, 68, 150, 22)],
            kOutline   : [NSValue valueWithRect:NSMakeRect(6, 6, 122, 54)],
            kTabView   : [NSValue valueWithRect:NSMakeRect(136, 6, 120, 54)],
        };
    }
    return [frames[item] rectValue];
}

+ (BOOL)isFormatterItem:(NSString *)item {
    return [item isEqualToString:DSPaletteItemNumberFormatter] ||
           [item isEqualToString:DSPaletteItemDateFormatter];
}

+ (BOOL)isViewItem:(NSString *)item {
    if ([self isMenuItem:item] || [self isFormatterItem:item]) return NO;
    return ![item isEqualToString:DSPaletteItemWindow] &&
           ![item isEqualToString:DSPaletteItemPanel] &&
           ![item isEqualToString:DSPaletteItemObject];
}

+ (BOOL)isMenuItem:(NSString *)item {
    return [item hasPrefix:@"Menu:"];
}

// A menu item of the palette, drawn as a NeXT menu cell.
+ (NSImage *)_menuCellImageForItem:(NSString *)item {
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    if (cache[item]) return cache[item];
    NSRect r = [self paletteFrameForItem:item];
    r.origin = NSZeroPoint;
    NSImage *image = [[NSImage alloc] initWithSize:r.size];
    [image lockFocus];
    [[NSColor lightGrayColor] set];
    NSRectFill(r);
    [[NSColor whiteColor] set];
    NSRectFill(NSMakeRect(0, NSMaxY(r) - 1, NSWidth(r), 1));
    NSRectFill(NSMakeRect(0, 0, 1, NSHeight(r)));
    [[NSColor darkGrayColor] set];
    NSRectFill(NSMakeRect(0, 0, NSWidth(r), 1));
    NSRectFill(NSMakeRect(NSMaxX(r) - 1, 0, 1, NSHeight(r)));
    NSString *title = [item substringFromIndex:5];
    NSDictionary *attrs = @{ NSFontAttributeName : [NSFont menuFontOfSize:0] ?: [NSFont systemFontOfSize:12] };
    NSSize ts = [title sizeWithAttributes:attrs];
    [title drawAtPoint:NSMakePoint(5, (NSHeight(r) - ts.height) / 2) withAttributes:attrs];
    BOOL submenu = [DSMenuSpec(item)[1] isKindOfClass:[NSArray class]];
    if (submenu) {
        NSImage *arrow = [NSImage imageNamed:@"NSMenuArrow"];
        NSSize as = [arrow size];
        [arrow drawAtPoint:NSMakePoint(NSWidth(r) - as.width - 5, (NSHeight(r) - as.height) / 2)
                  fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];
    }
    [image unlockFocus];
    cache[item] = image;
    return image;
}

+ (NSImage *)iconForItem:(NSString *)item {
    if ([self isMenuItem:item]) return [self _menuCellImageForItem:item];
    if ([item isEqualToString:DSPaletteItemWindow]) return [DSIcons iconNamed:DSIconPaletteWindowItem];
    if ([item isEqualToString:DSPaletteItemPanel]) return [DSIcons iconNamed:DSIconPalettePanelItem];
    if ([item isEqualToString:DSPaletteItemObject]) return [DSIcons iconNamed:DSIconPaletteObjectItem];
    if ([item isEqualToString:DSPaletteItemNumberFormatter]) return [DSIcons artworkNamed:@"formatterMoney"];
    if ([item isEqualToString:DSPaletteItemDateFormatter]) return [DSIcons artworkNamed:@"formatterDate"];
    return nil;
}

+ (NSString *)titleForItem:(NSString *)item {
    if ([self isMenuItem:item] || [self isFormatterItem:item]) return @"";
    return item;
}

+ (NSWindow *)createWindowOfKind:(NSString *)item {
    static NSInteger cascade = 0;
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    CGFloat offset = 24.0 * (cascade++ % 8);
    BOOL panel = [item isEqualToString:DSPaletteItemPanel];
    NSSize size = panel ? NSMakeSize(300, 200) : NSMakeSize(400, 300);
    NSRect content = NSMakeRect(screen.origin.x + 160 + offset,
                                NSMaxY(screen) - size.height - 120 - offset,
                                size.width, size.height);
    NSUInteger style = NSTitledWindowMask | NSClosableWindowMask;
    if (!panel) style |= NSMiniaturizableWindowMask | NSResizableWindowMask;
    Class cls = panel ? [NSPanel class] : [NSWindow class];
    NSWindow *window = [[cls alloc] initWithContentRect:content styleMask:style
                                                backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:panel ? @"Panel" : @"Window"];
    [window setReleasedWhenClosed:!panel];
    return window;
}

+ (id)createObjectForItem:(NSString *)item {
    id object = [self _createObjectForItem:item];
    // Containers start larger than their palette sample.
    NSDictionary *sizes = @{ kTabView : @"{220, 160}", kTable : @"{220, 140}",
                             kOutline : @"{220, 140}", kTextView : @"{220, 120}",
                             kScroll : @"{200, 120}", kBrowser : @"{220, 130}" };
    if (sizes[item] && [object isKindOfClass:[NSView class]]) {
        [object setFrameSize:NSSizeFromString(sizes[item])];
    }
    return object;
}

+ (id)_createObjectForItem:(NSString *)item {
    if ([item isEqualToString:DSPaletteItemWindow] || [item isEqualToString:DSPaletteItemPanel]) {
        return [self createWindowOfKind:item];
    }
    if ([item isEqualToString:DSPaletteItemObject]) {
        return [[DSObjectProxy alloc] initWithClassName:@"NSObject"];
    }
    if ([item isEqualToString:DSPaletteItemNumberFormatter]) return [DSFormatters newNumberFormatter];
    if ([item isEqualToString:DSPaletteItemDateFormatter]) return [DSFormatters newDateFormatter];

    NSString *local = nil;
    Class provider = DSProviderForItem(item, &local);
    if (provider) return [provider createViewForPaletteItem:local];

    NSRect frame = [self paletteFrameForItem:item];
    frame.origin = NSZeroPoint;

    if ([item isEqualToString:kButton] || [item isEqualToString:kSwitch] ||
        [item isEqualToString:kRadio]) {
        NSButton *button = [[NSButton alloc] initWithFrame:frame];
        if ([item isEqualToString:kButton]) {
            [button setButtonType:NSMomentaryPushInButton];
            // The raised NeXT button of Interface Builder's palette (GNUstep
            // draws the square styles flat).
            [button setBezelStyle:NSNeXTBezelStyle];
            [button setTitle:@"Button"];
        } else if ([item isEqualToString:kSwitch]) {
            [button setButtonType:NSSwitchButton];
            [button setTitle:@"Switch"];
        } else {
            [button setButtonType:NSRadioButton];
            [button setTitle:@"Radio"];
        }
        return button;
    }
    if ([item isEqualToString:kTextField] || [item isEqualToString:kSecure]) {
        Class cls = [item isEqualToString:kSecure] ? [NSSecureTextField class] : [NSTextField class];
        NSTextField *field = [[cls alloc] initWithFrame:frame];
        [field setEditable:YES];
        [field setSelectable:YES];
        [field setBezeled:YES];
        [field setDrawsBackground:YES];
        if (cls == [NSTextField class]) [field setStringValue:@"Text"];
        return field;
    }
    if ([item isEqualToString:kTitle]) {
        NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
        [label setStringValue:@"Title"];
        [label setFont:[NSFont systemFontOfSize:18]];   // as Interface Builder
        [label setAlignment:NSCenterTextAlignment];
        [label setEditable:NO];
        [label setSelectable:NO];
        [label setBezeled:NO];
        [label setBordered:NO];
        [label setDrawsBackground:NO];
        return label;
    }
    if ([item isEqualToString:kPopUp]) {
        NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
        [popUp addItemsWithTitles:@[ @"Item 1", @"Item 2", @"Item 3" ]];
        return popUp;
    }
    if ([item isEqualToString:kSliderH] || [item isEqualToString:kSliderV]) {
        NSSlider *slider = [[NSSlider alloc] initWithFrame:frame];
        [slider setMinValue:0];
        [slider setMaxValue:100];
        [slider setDoubleValue:50];
        return slider;
    }
    if ([item isEqualToString:kColorWell]) {
        NSColorWell *well = [[NSColorWell alloc] initWithFrame:frame];
        [well setColor:[NSColor whiteColor]];
        return well;
    }
    if ([item isEqualToString:kImageView]) {
        NSImageView *imageView = [[NSImageView alloc] initWithFrame:frame];
        [imageView setImageFrameStyle:NSImageFrameGrayBezel];
        return imageView;
    }
    if ([item isEqualToString:kBox]) {
        NSBox *box = [[NSBox alloc] initWithFrame:frame];
        [box setTitle:@"Box"];
        return box;
    }
    if ([item isEqualToString:kSeparator]) {
        NSBox *box = [[NSBox alloc] initWithFrame:frame];
        [box setBoxType:NSBoxSeparator];
        [box setTitlePosition:NSNoTitle];
        return box;
    }
    if ([item isEqualToString:kBrowser]) {
        NSBrowser *browser = [[NSBrowser alloc] initWithFrame:frame];
        [browser setMaxVisibleColumns:2];
        [browser setTitle:@"Title" ofColumn:0];
        return browser;
    }
    if ([item isEqualToString:kTable] || [item isEqualToString:kOutline]) {
        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
        [scroll setHasVerticalScroller:YES];
        [scroll setBorderType:NSBezelBorder];
        NSSize size = [scroll contentSize];
        BOOL outline = [item isEqualToString:kOutline];
        NSTableView *table = outline
            ? [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)]
            : [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
        NSInteger columns = outline ? 1 : 2;
        for (NSInteger i = 0; i < columns; i++) {
            NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:
                                     [NSString stringWithFormat:@"%ld", (long)i]];
            [[column headerCell] setStringValue:[NSString stringWithFormat:@"Column %ld", (long)i + 1]];
            [column setWidth:(size.width - 4) / columns];
            [table addTableColumn:column];
        }
        if (outline) [(NSOutlineView *)table setOutlineTableColumn:[table tableColumns][0]];
        [scroll setDocumentView:table];
        return scroll;
    }
    if ([item isEqualToString:kForm]) {
        NSForm *form = [[NSForm alloc] initWithFrame:frame];
        [form addEntry:@"Field1"];
        [form addEntry:@"Field2"];
        [form setCellSize:NSMakeSize(frame.size.width, 21)];
        [form setIntercellSpacing:NSMakeSize(0, 4)];
        [form sizeToCells];
        return form;
    }
    if ([item isEqualToString:kMatrix]) {
        NSButtonCell *prototype = [[NSButtonCell alloc] init];
        [prototype setButtonType:NSRadioButton];
        [prototype setTitle:@"Radio"];
        NSMatrix *matrix = [[NSMatrix alloc] initWithFrame:frame mode:NSRadioModeMatrix
                                                 prototype:prototype numberOfRows:2
                                           numberOfColumns:1];
        [matrix setCellSize:NSMakeSize(frame.size.width, 18)];
        [matrix setIntercellSpacing:NSMakeSize(0, 2)];
        [matrix sizeToCells];
        return matrix;
    }
    if ([item isEqualToString:kTabView]) {
        NSTabView *tabs = [[NSTabView alloc] initWithFrame:frame];
        for (NSString *label in @[ @"Tab", @"View" ]) {
            NSTabViewItem *tab = [[NSTabViewItem alloc] initWithIdentifier:label];
            [tab setLabel:label];
            [tabs addTabViewItem:tab];
        }
        return tabs;
    }
    if ([item isEqualToString:kTextView] || [item isEqualToString:kScroll]) {
        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
        [scroll setHasVerticalScroller:YES];
        [scroll setBorderType:NSBezelBorder];
        if ([item isEqualToString:kTextView]) {
            NSSize size = [scroll contentSize];
            NSTextView *text = [[NSTextView alloc] initWithFrame:
                NSMakeRect(0, 0, size.width, size.height)];
            [text setVerticallyResizable:YES];
            [text setAutoresizingMask:NSViewWidthSizable];
            [text setString:@"Text"];
            [scroll setDocumentView:text];
        }
        return scroll;
    }
    if ([item isEqualToString:kComboBox]) {
        NSComboBox *combo = [[NSComboBox alloc] initWithFrame:frame];
        [combo addItemsWithObjectValues:@[ @"Item 1", @"Item 2", @"Item 3" ]];
        return combo;
    }
    if ([item isEqualToString:kProgress]) {
        NSProgressIndicator *progress = [[NSProgressIndicator alloc] initWithFrame:frame];
        [progress setIndeterminate:NO];
        [progress setMinValue:0];
        [progress setMaxValue:100];
        [progress setDoubleValue:40];
        return progress;
    }
    if ([item isEqualToString:kStepper]) {
        NSStepper *stepper = [[NSStepper alloc] initWithFrame:frame];
        [stepper setMinValue:0];
        [stepper setMaxValue:100];
        return stepper;
    }
    if ([item isEqualToString:kSearch]) {
        NSSearchField *search = [[NSSearchField alloc] initWithFrame:frame];
        return search;
    }
    if ([item isEqualToString:kCustomView]) {
        return [[DSCustomView alloc] initWithFrame:frame];
    }
    return nil;
}


#pragma mark - Menus

// One entry: @[ title, action or @"", key ] or @[ title, submenu entries ].
static NSMenuItem *DSBuildItem(NSArray *spec, NSMutableArray *actions) {
    NSString *title = spec[0];
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:NULL keyEquivalent:@""];
    if ([spec count] > 1 && [spec[1] isKindOfClass:[NSArray class]]) {
        NSMenu *submenu = [[NSMenu alloc] initWithTitle:title];
        for (NSArray *child in spec[1]) [submenu addItem:DSBuildItem(child, actions)];
        [item setSubmenu:submenu];
        return item;
    }
    if ([spec count] > 2) [item setKeyEquivalent:spec[2]];
    if ([spec count] > 1 && [spec[1] length]) [actions addObject:@[ item, spec[1] ]];
    return item;
}

static NSArray *DSMenuSpec(NSString *item) {
    static NSDictionary *specs;
    if (!specs) {
        // Font and Text are both in the palette and in the Format menu.
        NSArray *font = @[ @"Font", @[ @[ @"Font Panel...", @"orderFrontFontPanel:", @"t" ],
                                         @[ @"Bold", @"addFontTrait:", @"b" ],
                                         @[ @"Italic", @"addFontTrait:", @"i" ],
                                         @[ @"Underline", @"underline:", @"u" ] ] ];
        NSArray *text = @[ @"Text", @[ @[ @"Align Left", @"alignLeft:", @"{" ],
                                         @[ @"Center", @"alignCenter:", @"|" ],
                                         @[ @"Align Right", @"alignRight:", @"}" ],
                                         @[ @"Justify", @"alignJustified:" ],
                                         @[ @"Show Ruler", @"toggleRuler:" ] ] ];
        specs = @{
            kMenuItem : @[ @"Item", @"" ],
            kMenuSubmenu : @[ @"Submenu", @[ @[ @"Item", @"" ] ] ],
            kMenuInfo : @[ @"Info", @[ @[ @"Info Panel...", @"orderFrontStandardInfoPanel:" ],
                                        @[ @"Preferences...", @"" ],
                                        @[ @"Help...", @"showHelp:", @"?" ] ] ],
            kMenuDocument : @[ @"Document", @[ @[ @"Open...", @"openDocument:", @"o" ],
                                                @[ @"New", @"newDocument:", @"n" ],
                                                @[ @"Save", @"saveDocument:", @"s" ],
                                                @[ @"Save As...", @"saveDocumentAs:", @"S" ],
                                                @[ @"Revert to Saved", @"revertDocumentToSaved:" ],
                                                @[ @"Close", @"performClose:", @"w" ] ] ],
            kMenuEdit : @[ @"Edit", @[ @[ @"Undo", @"undo:", @"z" ],
                                        @[ @"Redo", @"redo:", @"Z" ],
                                        @[ @"Cut", @"cut:", @"x" ],
                                        @[ @"Copy", @"copy:", @"c" ],
                                        @[ @"Paste", @"paste:", @"v" ],
                                        @[ @"Delete", @"delete:" ],
                                        @[ @"Select All", @"selectAll:", @"a" ] ] ],
            kMenuFormat : @[ @"Format", @[
                font, text ] ],
            kMenuFont : font,
            kMenuText : text,
            kMenuColors : @[ @"Colors...", @"orderFrontColorPanel:" ],
            kMenuFind : @[ @"Find", @[ @[ @"Find Panel...", @"performFindPanelAction:", @"f" ],
                                        @[ @"Find Next", @"performFindPanelAction:", @"g" ],
                                        @[ @"Find Previous", @"performFindPanelAction:", @"d" ],
                                        @[ @"Enter Selection", @"performFindPanelAction:", @"e" ],
                                        @[ @"Jump to Selection", @"centerSelectionInVisibleArea:", @"j" ] ] ],
            kMenuWindows : @[ @"Windows", @[ @[ @"Arrange in Front", @"arrangeInFront:" ],
                                              @[ @"Miniaturize Window", @"performMiniaturize:", @"m" ],
                                              @[ @"Close Window", @"performClose:", @"w" ] ] ],
            kMenuServices : @[ @"Services", @[] ],
            kMenuPrint : @[ @"Print...", @"print:", @"p" ],
            kMenuHide : @[ @"Hide", @"hide:", @"h" ],
            kMenuQuit : @[ @"Quit", @"terminate:", @"q" ],
        };
    }
    return specs[item];
}

+ (NSMenuItem *)createMenuItemForItem:(NSString *)item actions:(NSMutableArray *)actions {
    NSArray *spec = DSMenuSpec(item);
    return spec ? DSBuildItem(spec, actions) : nil;
}

+ (NSMenu *)createMainMenuWithTitle:(NSString *)title actions:(NSMutableArray *)actions {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
    for (NSString *item in @[ kMenuInfo, kMenuEdit, kMenuWindows, kMenuServices, kMenuHide, kMenuQuit ]) {
        [menu addItem:DSBuildItem(DSMenuSpec(item), actions)];
    }
    return menu;
}
@end

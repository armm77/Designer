/*
   Project: Designer
   Module:  DSFormatters

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSFormatters.h"
#import "DSDocument.h"

// Interface Builder's lists: numberFormats.plist (positive;zero;negative and
// the two examples) and dateFormats.plist.
static NSArray<NSArray *> *DSNumberFormats(void) {
    return @[ @[ @"$ #,##0.00;$ 0.00;-$ #,##0.00",      @9999.99, @-9999.99 ],
              @[ @"$ #,##0.00;$ 0.00;[Red]($ #,##0.00)", @9999.99, @-9999.99 ],
              @[ @"0.00;0.00;-0.00",                     @9999.99, @-9999.99 ],
              @[ @"0;0;-0",                              @99.99,   @-99.99 ],
              @[ @"00000;00000;-00000",                  @99.99,   @-99.99 ],
              @[ @"0%;0%;-0%",                           @99.99,   @-99.99 ],
              @[ @"0.00%;0.00%;-0.00%",                  @99.99,   @-99.99 ] ];
}

static NSArray<NSString *> *DSDateFormats(void) {
    return @[ @"%c", @"%A, %B %e, %Y", @"%B %e, %Y", @"%e %B %Y", @"%m/%d/%y",
              @"%b %d, %Y", @"%d %b %Y" ];
}

static NSString *const kRed = @"[Red]";

// ── Number formats ───────────────────────────────────────────────────────────

// What a number formatter is made of. The formatters are never changed in
// place: cells copied from one another share them.
@interface DSNumberFormat : NSObject
@property (nonatomic, copy) NSString *positive, *negative;
@property (nonatomic) BOOL red, thousands, swapped, localized;
@property (nonatomic, strong) NSNumber *minimum, *maximum;
+ (instancetype)formatWithString:(NSString *)format;
+ (instancetype)formatOfFormatter:(NSNumberFormatter *)formatter;
- (NSNumberFormatter *)formatterForCell:(NSCell *)cell;
/// Turns the "[Red]" of the negative format into its attribute.
- (void)takeRed;
@end

@implementation DSNumberFormat

+ (instancetype)formatWithString:(NSString *)format {
    NSArray *parts = [format componentsSeparatedByString:@";"];
    DSNumberFormat *f = [[self alloc] init];
    f.positive = parts[0];
    f.negative = [parts count] > 1 ? [parts lastObject] : [@"-" stringByAppendingString:parts[0]];
    f.thousands = [f.positive rangeOfString:@","].length > 0;
    [f takeRed];
    return f;
}

+ (instancetype)formatOfFormatter:(NSNumberFormatter *)formatter {
    DSNumberFormat *f = [[self alloc] init];
    f.positive = [formatter positiveFormat] ?: @"";
    f.negative = [formatter negativeFormat] ?: @"";
    f.thousands = [formatter hasThousandSeparators];
    f.swapped = [[formatter decimalSeparator] isEqualToString:@","];
    f.localized = [formatter localizesFormat];
    f.minimum = [formatter minimum];
    f.maximum = [formatter maximum];
    NSColor *color = [formatter textAttributesForNegativeValues][NSForegroundColorAttributeName];
    f.red = [color isEqual:[NSColor redColor]];
    [f takeRed];
    return f;
}

// "[Red]" in a format is the attribute of the negative values.
- (void)takeRed {
    if (![_negative hasPrefix:kRed]) return;
    self.negative = [_negative substringFromIndex:[kRed length]];
    _red = YES;
}

- (id)copy {
    DSNumberFormat *f = [[DSNumberFormat alloc] init];
    f.positive = _positive;
    f.negative = _negative;
    f.red = _red;
    f.thousands = _thousands;
    f.swapped = _swapped;
    f.localized = _localized;
    f.minimum = _minimum;
    f.maximum = _maximum;
    return f;
}

- (BOOL)isEqual:(id)other {
    if (![other isKindOfClass:[DSNumberFormat class]]) return NO;
    DSNumberFormat *f = other;
    return [f.positive isEqualToString:_positive] && [f.negative isEqualToString:_negative] &&
           f.red == _red && f.thousands == _thousands && f.swapped == _swapped &&
           f.localized == _localized &&
           (f.minimum == _minimum || [f.minimum isEqual:_minimum]) &&
           (f.maximum == _maximum || [f.maximum isEqual:_maximum]);
}

- (NSUInteger)hash { return [_positive hash]; }

// What zero looks like: the positive format without its optional places.
- (NSString *)_zero {
    NSMutableString *zero = [_positive mutableCopy];
    for (NSString *s in @[ @",", @"#" ]) {
        [zero replaceOccurrencesOfString:s withString:@"" options:0 range:NSMakeRange(0, [zero length])];
    }
    if ([zero rangeOfString:@"0"].length == 0) [zero appendString:@"0"];
    if (_swapped) {
        [zero replaceOccurrencesOfString:@"." withString:@"," options:0
                                   range:NSMakeRange(0, [zero length])];
    }
    return zero;
}

- (NSNumberFormatter *)formatterForCell:(NSCell *)cell {
    NSNumberFormatter *f = [[NSNumberFormatter alloc] init];
    // The only behavior in which GNUstep applies the formats.
    [f setFormatterBehavior:NSNumberFormatterBehavior10_0];
    [f setPositiveFormat:_positive];
    [f setNegativeFormat:_negative];
    [f setHasThousandSeparators:_thousands];
    [f setDecimalSeparator:_swapped ? @"," : @"."];
    [f setThousandSeparator:_swapped ? @"." : @","];
    [f setLocalizesFormat:_localized];
    [f setMinimum:_minimum];
    [f setMaximum:_maximum];

    NSMutableParagraphStyle *style = [[NSParagraphStyle defaultParagraphStyle] mutableCopy];
    [style setAlignment:cell ? [cell alignment] : NSNaturalTextAlignment];
    if (cell) [style setLineBreakMode:[cell lineBreakMode]];
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
    attributes[NSParagraphStyleAttributeName] = style;
    attributes[NSFontAttributeName] = [cell font] ?: [NSFont systemFontOfSize:12];
    if ([cell respondsToSelector:@selector(textColor)] && [(NSTextFieldCell *)cell textColor]) {
        attributes[NSForegroundColorAttributeName] = [(NSTextFieldCell *)cell textColor];
    }
    [f setAttributedStringForZero:[[NSAttributedString alloc] initWithString:[self _zero]
                                                                  attributes:attributes]];
    // An empty field is read as "not a number": it stays empty.
    [f setAttributedStringForNotANumber:[[NSAttributedString alloc] initWithString:@""]];
    if (_red) {
        attributes[NSForegroundColorAttributeName] = [NSColor redColor];
        [f setTextAttributesForNegativeValues:attributes];
    }
    return f;
}

@end

// ── DSFormatters ─────────────────────────────────────────────────────────────

@implementation DSFormatters

+ (NSCell *)cellForObject:(id)object {
    if ([object isKindOfClass:[NSTableColumn class]]) object = [object dataCell];
    else if ([object isKindOfClass:[NSTextField class]]) object = [object cell];
    if (![object isKindOfClass:[NSTextFieldCell class]] && ![object isKindOfClass:[NSFormCell class]]) {
        return nil;
    }
    // What is typed in a secure field is not shown.
    return [object isKindOfClass:[NSSecureTextFieldCell class]] ? nil : object;
}

+ (NSFormatter *)formatterOfObject:(id)object {
    NSFormatter *formatter = [[self cellForObject:object] formatter];
    return [formatter isKindOfClass:[NSNumberFormatter class]] ||
           [formatter isKindOfClass:[NSDateFormatter class]] ? formatter : nil;
}

+ (NSFormatter *)newNumberFormatter {
    return [[DSNumberFormat formatWithString:DSNumberFormats()[0][0]] formatterForCell:nil];
}

+ (NSFormatter *)newDateFormatter {
    return [[NSDateFormatter alloc] initWithDateFormat:DSDateFormats()[0] allowNaturalLanguage:NO];
}

+ (void)setFormatter:(NSFormatter *)formatter ofObject:(id)object {
    NSCell *cell = [self cellForObject:object];
    if (!cell) return;
    if ([formatter isKindOfClass:[NSNumberFormatter class]]) {
        formatter = [[DSNumberFormat formatOfFormatter:(NSNumberFormatter *)formatter]
                     formatterForCell:cell];
    }
    id value = [cell objectValue];
    NSString *text = [cell stringValue];
    [cell setFormatter:formatter];
    if (!formatter) {
        [cell setObjectValue:text ?: @""];
        return;
    }
    if ([formatter isKindOfClass:[NSNumberFormatter class]]) {
        if ([value isKindOfClass:[NSString class]]) {
            NSScanner *scanner = [NSScanner scannerWithString:value];
            double number;
            value = [scanner scanDouble:&number] && [scanner isAtEnd]
                    ? [NSDecimalNumber decimalNumberWithString:value] : nil;
        }
        if (![value isKindOfClass:[NSNumber class]]) value = nil;
    } else if (![value isKindOfClass:[NSDate class]]) {
        id date = nil;
        value = [text length] && [formatter getObjectValue:&date forString:text errorDescription:NULL]
                ? date : nil;
    }
    [cell setObjectValue:value];
}

+ (void)updateStyleOfObject:(id)object {
    NSFormatter *formatter = [self formatterOfObject:object];
    if (![formatter isKindOfClass:[NSNumberFormatter class]]) return;
    NSCell *cell = [self cellForObject:object];
    [cell setFormatter:[[DSNumberFormat formatOfFormatter:(NSNumberFormatter *)formatter]
                        formatterForCell:cell]];
}

@end

// ── The inspector ────────────────────────────────────────────────────────────

@implementation DSFormatterView {
    id _object;
    __weak DSDocument *_document;
    BOOL _isNumber, _refreshing;
    NSTableView *_table;
    NSTextField *_positiveSample, *_negativeSample;
    NSTextField *_positive, *_negative, *_minimum, *_maximum, *_custom;
    NSButton *_red, *_thousands, *_localize, *_swap, *_natural;
}

- (BOOL)isFlipped { return YES; }

- (NSTextField *)_label:(NSString *)text frame:(NSRect)frame alignment:(NSTextAlignment)alignment {
    NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
    [label setStringValue:text];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBezeled:NO];
    [label setDrawsBackground:NO];
    [label setAlignment:alignment];
    [label setFont:[NSFont systemFontOfSize:12]];
    [self addSubview:label];
    return label;
}

- (NSTextField *)_field:(NSRect)frame {
    NSTextField *field = [[NSTextField alloc] initWithFrame:frame];
    [field setFont:[NSFont systemFontOfSize:12]];
    [field setTarget:self];
    [field setAction:@selector(_apply:)];
    [field setDelegate:self];
    [self addSubview:field];
    return field;
}

- (NSTextField *)_sample:(NSRect)frame {
    NSTextField *field = [[NSTextField alloc] initWithFrame:frame];
    [field setFont:[NSFont systemFontOfSize:12]];
    [field setEditable:NO];
    [field setSelectable:NO];
    [field setBackgroundColor:[NSColor controlColor]];
    [self addSubview:field];
    return field;
}

- (NSButton *)_switch:(NSString *)title frame:(NSRect)frame {
    NSButton *button = [[NSButton alloc] initWithFrame:frame];
    [button setButtonType:NSSwitchButton];
    [button setTitle:title];
    [button setFont:[NSFont systemFontOfSize:12]];
    [button setTarget:self];
    [button setAction:@selector(_apply:)];
    [self addSubview:button];
    return button;
}

// A box whose top line is `line` down and `height` long, as measured on IB.
- (void)_box:(NSString *)title x:(CGFloat)x width:(CGFloat)width line:(CGFloat)line height:(CGFloat)height {
    NSBox *box = [[NSBox alloc] initWithFrame:NSMakeRect(x, line - 7, width, height + 8)];
    [box setTitle:title];
    [box setTitleFont:[NSFont systemFontOfSize:12]];
    [box setBorderType:NSGrooveBorder];
    [self addSubview:box];
}

- (void)_tableIn:(NSRect)frame columns:(NSArray<NSArray *> *)columns {
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    _table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    for (NSArray *c in columns) {
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:c[0]];
        [[column headerCell] setStringValue:c[0]];
        [[column headerCell] setAlignment:NSLeftTextAlignment];
        [column setWidth:[c[1] doubleValue]];
        [column setEditable:NO];
        [[column dataCell] setFont:[NSFont systemFontOfSize:12]];
        [_table addTableColumn:column];
    }
    [_table setRowHeight:16];
    [_table setIntercellSpacing:NSMakeSize(4, 0)];
    [_table setDrawsGrid:NO];
    [_table setAllowsColumnReordering:NO];
    [_table setAllowsMultipleSelection:NO];
    [_table setAllowsEmptySelection:YES];
    [_table setDataSource:(id)self];
    [_table setDelegate:(id)self];
    [_table setTarget:self];
    [_table setAction:@selector(_chooseFormat:)];
    [scroll setDocumentView:_table];
    [self addSubview:scroll];
}

- (instancetype)initWithObject:(id)object document:(DSDocument *)document width:(CGFloat)width {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, width, 378)])) return nil;
    _object = object;
    _document = document;
    _isNumber = [[DSFormatters formatterOfObject:object] isKindOfClass:[NSNumberFormatter class]];
    if (_isNumber) [self _buildNumber];
    else [self _buildDate];

    // Interface Builder had no button for it.
    NSButton *remove = [[NSButton alloc] initWithFrame:NSMakeRect(floor((width - 130) / 2), 348, 130, 24)];
    [remove setTitle:@"Remove Formatter"];
    [remove setFont:[NSFont systemFontOfSize:12]];
    [remove setTarget:self];
    [remove setAction:@selector(_remove:)];
    [self addSubview:remove];
    [self refresh];
    return self;
}

// Measured on IBNumberFormatterInspector.nib.
- (void)_buildNumber {
    [self _box:@"Appearance Samples" x:9 width:254 line:126 height:53];
    [self _box:@"Options" x:13 width:246 line:290 height:52];
    [self _tableIn:NSMakeRect(9, 6, 254, 108) columns:@[ @[ @"Positive", @107 ], @[ @"Negative", @112 ] ]];
    [self _label:@"Positive" frame:NSMakeRect(20, 133, 105, 16) alignment:NSLeftTextAlignment];
    [self _label:@"Negative" frame:NSMakeRect(139, 133, 105, 16) alignment:NSLeftTextAlignment];
    _positiveSample = [self _sample:NSMakeRect(20, 150, 108, 21)];
    _negativeSample = [self _sample:NSMakeRect(139, 150, 108, 21)];

    NSTextField *__strong *fields[4] = { &_positive, &_negative, &_minimum, &_maximum };
    NSArray *names = @[ @"Positive:", @"Negative:", @"Minimum:", @"Maximum:" ];
    for (int i = 0; i < 4; i++) {
        CGFloat y = 187 + 24 * i;
        [self _label:names[i] frame:NSMakeRect(8, y + 2, 70, 16) alignment:NSRightTextAlignment];
        *fields[i] = [self _field:NSMakeRect(80, y, 179, 21)];
        if (i > 0) [*fields[i - 1] setNextKeyView:*fields[i]];
    }
    [_maximum setNextKeyView:_positive];

    _red = [self _switch:@"" frame:NSMakeRect(18, 300, 144, 18)];
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc]
        initWithString:@"Negative in Red" attributes:@{ NSFontAttributeName : [NSFont systemFontOfSize:12] }];
    [title addAttribute:NSForegroundColorAttributeName value:[NSColor redColor] range:NSMakeRange(12, 3)];
    [_red setAttributedTitle:title];
    _thousands = [self _switch:@"Add 1000 Separators" frame:NSMakeRect(18, 319, 144, 18)];
    _localize = [self _switch:@"Localize" frame:NSMakeRect(165, 300, 90, 18)];
    _swap = [self _switch:@", <-->." frame:NSMakeRect(165, 319, 90, 18)];
}

// Measured on IBDateFormatterInspector.nib.
- (void)_buildDate {
    [self _box:@"Custom Format" x:50 width:170 line:161 height:35];
    [self _box:@"Options" x:50 width:170 line:205 height:35];
    [self _tableIn:NSMakeRect(8, 4, 256, 147) columns:@[ @[ @"Format", @110 ], @[ @"Date", @200 ] ]];
    [[_table enclosingScrollView] setHasHorizontalScroller:YES];
    _custom = [self _field:NSMakeRect(57, 169, 157, 21)];
    _natural = [self _switch:@"Allows Natural Language" frame:NSMakeRect(57, 214, 158, 18)];
    [_natural setImagePosition:NSImageRight];
    [_natural setAlignment:NSRightTextAlignment];
}

#pragma mark - Table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table {
    return _isNumber ? [DSNumberFormats() count] : [DSDateFormats() count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    BOOL first = [[table tableColumns] indexOfObjectIdenticalTo:column] == 0;
    if (_isNumber) {
        NSArray *entry = DSNumberFormats()[row];
        return [[[DSNumberFormat formatWithString:entry[0]] formatterForCell:nil]
                stringForObjectValue:entry[first ? 1 : 2]];
    }
    NSString *format = DSDateFormats()[row];
    return first ? format : [[NSDate date] descriptionWithCalendarFormat:format timeZone:nil locale:nil];
}

- (void)tableView:(NSTableView *)table willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column
              row:(NSInteger)row {
    BOOL red = _isNumber && [[table tableColumns] indexOfObjectIdenticalTo:column] == 1 &&
               [DSNumberFormats()[row][0] rangeOfString:kRed].length > 0;
    [cell setTextColor:red ? [NSColor redColor] : [NSColor controlTextColor]];
}

- (void)_chooseFormat:(id)sender {
    NSInteger row = [_table clickedRow];
    if (row < 0) row = [_table selectedRow];
    if (row < 0) return;
    // A text being typed must not be applied over the format chosen.
    _refreshing = YES;
    [[self window] makeFirstResponder:_table];
    _refreshing = NO;
    if (_isNumber) {
        DSNumberFormat *old = [self _numberFormat];
        DSNumberFormat *format = [DSNumberFormat formatWithString:DSNumberFormats()[row][0]];
        format.minimum = old.minimum;
        format.maximum = old.maximum;
        format.localized = old.localized;
        format.swapped = old.swapped;
        [self _setNumberFormat:format];
    } else {
        [self _setDateFormat:DSDateFormats()[row] natural:[_natural state] == NSOnState];
    }
}

#pragma mark - Values

- (DSNumberFormat *)_numberFormat {
    return [DSNumberFormat formatOfFormatter:(NSNumberFormatter *)[DSFormatters formatterOfObject:_object]];
}

- (void)refresh {
    NSFormatter *formatter = [DSFormatters formatterOfObject:_object];
    if (!formatter || [formatter isKindOfClass:[NSNumberFormatter class]] != _isNumber) return;
    NSInteger row = -1;
    if (_isNumber) {
        DSNumberFormat *format = [self _numberFormat];
        // Leave the field being typed in alone.
        void (^show)(NSTextField *, NSString *) = ^(NSTextField *field, NSString *text) {
            if (![field currentEditor]) [field setStringValue:text ?: @""];
        };
        show(_positive, format.positive);
        show(_negative, format.negative);
        show(_minimum, [format.minimum stringValue]);
        show(_maximum, [format.maximum stringValue]);
        [_red setState:format.red ? NSOnState : NSOffState];
        [_thousands setState:format.thousands ? NSOnState : NSOffState];
        [_localize setState:format.localized ? NSOnState : NSOffState];
        [_swap setState:format.swapped ? NSOnState : NSOffState];

        NSNumber *examples[2] = { @9999.99, @-9999.99 };
        for (NSUInteger i = 0; i < [DSNumberFormats() count]; i++) {
            DSNumberFormat *listed = [DSNumberFormat formatWithString:DSNumberFormats()[i][0]];
            if (![listed.positive isEqualToString:format.positive] ||
                ![listed.negative isEqualToString:format.negative] || listed.red != format.red) continue;
            row = i;
            examples[0] = DSNumberFormats()[i][1];
            examples[1] = DSNumberFormats()[i][2];
        }
        NSNumberFormatter *plain = [format formatterForCell:nil];
        NSTextField *samples[2] = { _positiveSample, _negativeSample };
        for (int i = 0; i < 2; i++) {
            NSString *text = @"";
            @try { text = [plain stringForObjectValue:examples[i]] ?: @""; }
            @catch (NSException *e) { }   // a format without a place for the number
            [samples[i] setStringValue:text];
        }
        [_negativeSample setTextColor:format.red ? [NSColor redColor] : [NSColor controlTextColor]];
    } else {
        NSDateFormatter *date = (NSDateFormatter *)formatter;
        if (![_custom currentEditor]) [_custom setStringValue:[date dateFormat] ?: @""];
        [_natural setState:[date allowsNaturalLanguage] ? NSOnState : NSOffState];
        NSUInteger i = [DSDateFormats() indexOfObject:[date dateFormat] ?: @""];
        if (i != NSNotFound) row = i;
    }
    if (row < 0) [_table deselectAll:nil];
    else if ([_table selectedRow] != row) {
        [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        [_table scrollRowToVisible:row];
    }
}

- (void)_changed {
    // Applied late, the object may no longer be in the document (or selected).
    if ([_document containsObject:_object]) [_document objectDidChange:_object];
    [self refresh];
}

- (void)_setNumberFormat:(DSNumberFormat *)format {
    if ([format isEqual:[self _numberFormat]]) {
        [self refresh];
        return;
    }
    [DSFormatters setFormatter:[format formatterForCell:nil] ofObject:_object];
    [self _changed];
}

- (void)_setDateFormat:(NSString *)format natural:(BOOL)natural {
    NSDateFormatter *old = (NSDateFormatter *)[DSFormatters formatterOfObject:_object];
    if ([format isEqualToString:[old dateFormat] ?: @""] && natural == [old allowsNaturalLanguage]) return;
    [DSFormatters setFormatter:[[NSDateFormatter alloc] initWithDateFormat:format
                                                      allowNaturalLanguage:natural]
                      ofObject:_object];
    [self _changed];
}

// A number typed as minimum or maximum; empty is no limit.
- (NSNumber *)_limitIn:(NSTextField *)field was:(NSNumber *)old {
    NSString *text = [[field stringValue] stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]];
    if ([text length] == 0) return nil;
    if (old && [text isEqualToString:[old stringValue]]) return old;
    NSScanner *scanner = [NSScanner scannerWithString:text];
    double number;
    if ([scanner scanDouble:&number] && [scanner isAtEnd]) {
        return [NSDecimalNumber decimalNumberWithString:text];
    }
    NSBeep();
    [field setStringValue:old ? [old stringValue] : @""];
    return old;
}

// A format needs a place for the number: "0" or "#".
- (NSString *)_formatIn:(NSTextField *)field was:(NSString *)old {
    NSString *text = [field stringValue];
    NSCharacterSet *places = [NSCharacterSet characterSetWithCharactersInString:@"0#"];
    if ([text rangeOfCharacterFromSet:places].length > 0 && [text rangeOfString:@";"].length == 0) {
        return text;
    }
    NSBeep();
    [field setStringValue:old];
    return old;
}

- (void)_apply:(id)sender {
    if (_refreshing || ![DSFormatters formatterOfObject:_object]) return;
    if (!_isNumber) {
        NSString *format = [_custom stringValue];
        if ([format length] == 0) {
            NSBeep();
            format = [(NSDateFormatter *)[DSFormatters formatterOfObject:_object] dateFormat];
            [_custom setStringValue:format];
        }
        [self _setDateFormat:format natural:[_natural state] == NSOnState];
        return;
    }
    DSNumberFormat *old = [self _numberFormat];
    DSNumberFormat *format = [old copy];
    if (sender == _positive) format.positive = [self _formatIn:_positive was:old.positive];
    if (sender == _negative) {
        format.negative = [self _formatIn:_negative was:old.negative];
        [format takeRed];
    }
    if (sender == _minimum) format.minimum = [self _limitIn:_minimum was:old.minimum];
    if (sender == _maximum) format.maximum = [self _limitIn:_maximum was:old.maximum];
    if (sender == _red) format.red = [_red state] == NSOnState;
    if (sender == _localize) format.localized = [_localize state] == NSOnState;
    if (sender == _swap) format.swapped = [_swap state] == NSOnState;
    if (sender == _thousands) {
        format.thousands = [_thousands state] == NSOnState;
        format.positive = [self _format:old.positive thousands:format.thousands];
        format.negative = [self _format:old.negative thousands:format.thousands];
    }
    [self _setNumberFormat:format];
}

// GNUstep separates the thousands only when the format has a comma:
// "0.00" becomes "#,##0.00" and back.
- (NSString *)_format:(NSString *)format thousands:(BOOL)thousands {
    BOOL has = [format rangeOfString:@","].length > 0;
    if (has == thousands) return format;
    if (!thousands) {
        format = [format stringByReplacingOccurrencesOfString:@"#,##" withString:@""];
        return [format stringByReplacingOccurrencesOfString:@"," withString:@""];
    }
    NSRange place = [format rangeOfCharacterFromSet:
                     [NSCharacterSet characterSetWithCharactersInString:@"0#"]];
    NSUInteger end = place.location;
    while (end < [format length] && strchr("0#", [format characterAtIndex:end])) end++;
    NSMutableString *digits = [[format substringWithRange:
        NSMakeRange(place.location, end - place.location)] mutableCopy];
    while ([digits length] < 4) [digits insertString:@"#" atIndex:0];
    for (NSInteger i = (NSInteger)[digits length] - 3; i > 0; i -= 3) [digits insertString:@"," atIndex:i];
    return [format stringByReplacingCharactersInRange:
            NSMakeRange(place.location, end - place.location) withString:digits];
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
    [self _apply:[note object]];
}

- (void)_remove:(id)sender {
    _refreshing = YES;
    [[self window] makeFirstResponder:nil];
    _refreshing = NO;
    [DSFormatters setFormatter:nil ofObject:_object];
    [self _changed];
}

@end

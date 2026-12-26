/*
   Project: Designer
   Module:  DSFormatters

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.

   The number and date formatters of Interface Builder's DataViews palette
   and their inspectors.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

@interface DSFormatters : NSObject

/// The cell that keeps the formatter of `object` (a text field, a cell of a
/// form or a matrix, a table column), or nil if it cannot have one.
+ (nullable NSCell *)cellForObject:(nullable id)object;
/// The number or date formatter of `object`, or nil.
+ (nullable NSFormatter *)formatterOfObject:(nullable id)object;
/// Sets or removes (nil) the formatter. A text it does not accept is cleared.
+ (void)setFormatter:(nullable NSFormatter *)formatter ofObject:(id)object;
/// A formatter with the first format of its list.
+ (NSFormatter *)newNumberFormatter;
+ (NSFormatter *)newDateFormatter;
/// GNUstep draws zero and the negative values in red without the font and the
/// alignment of the cell: they are kept in the formatter, brought up to date here.
+ (void)updateStyleOfObject:(nullable id)object;

@end

/// The Formatter inspector of an object, laid out as Interface Builder 4.2.
@interface DSFormatterView : NSView <NSTextFieldDelegate>
- (instancetype)initWithObject:(id)object document:(DSDocument *)document width:(CGFloat)width;
/// Shows the formatter as it is now.
- (void)refresh;
@end

NS_ASSUME_NONNULL_END

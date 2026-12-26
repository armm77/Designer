/*
   Project: Designer
   Module:  DSInspectorSpecs

   Copyright (C) 2020-2026 Andres Morales

   The attributes each class shows in the Attributes inspector, described as
   data: a label, a value type and how to read and write the value.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, DSAttributeType) {
    DSAttributeString,      ///< NSString, edited in a text field
    DSAttributeText,        ///< NSString, several lines (one item per line)
    DSAttributeInteger,     ///< NSNumber (integer)
    DSAttributeDouble,      ///< NSNumber (double)
    DSAttributeBool,        ///< NSNumber (BOOL), a switch
    DSAttributeEnum,        ///< NSNumber, a pop-up of options
    DSAttributeColor,       ///< NSColor, a color well
    DSAttributeFont,        ///< NSFont, edited as "Name Size"
    DSAttributeHeading,     ///< a section title, no value
};

typedef id _Nullable (^DSAttributeGetter)(id object, DSDocument *document);
typedef void (^DSAttributeSetter)(id object, id _Nullable value, DSDocument *document);

@interface DSAttributeSpec : NSObject
@property (nonatomic, copy) NSString *label;
@property (nonatomic) DSAttributeType type;
/// For DSAttributeEnum: pairs of @[ title, value ].
@property (nonatomic, copy, nullable) NSArray<NSArray *> *options;
/// For DSAttributeEnum: the IB art of each option. The options are then shown
/// as a row (or `columns` columns) of buttons with these images in their own box.
@property (nonatomic, copy, nullable) NSArray<NSString *> *images;
@property (nonatomic) NSInteger columns;
@property (nonatomic, copy) DSAttributeGetter getter;
@property (nonatomic, copy, nullable) DSAttributeSetter setter;

/// An attribute read and written with key-value coding.
+ (instancetype)key:(NSString *)key label:(NSString *)label type:(DSAttributeType)type;
+ (instancetype)key:(NSString *)key label:(NSString *)label options:(NSArray<NSArray *> *)options;
+ (instancetype)label:(NSString *)label type:(DSAttributeType)type
               getter:(DSAttributeGetter)getter setter:(nullable DSAttributeSetter)setter;
+ (instancetype)label:(NSString *)label options:(NSArray<NSArray *> *)options
               getter:(DSAttributeGetter)getter setter:(nullable DSAttributeSetter)setter;
+ (instancetype)heading:(NSString *)title;
/// The same spec, its options shown with images (see `images`).
- (instancetype)withImages:(NSArray<NSString *> *)images columns:(NSInteger)columns;
@end

@interface DSInspectorSpecs : NSObject
/// The attributes of `object`, most specific class first.
+ (NSArray<DSAttributeSpec *> *)attributesForObject:(id)object document:(DSDocument *)document;
/// The title of the inspector for `object`, e.g. "NSButton Inspector".
+ (NSString *)inspectorTitleForObject:(id)object document:(DSDocument *)document;
@end

NS_ASSUME_NONNULL_END

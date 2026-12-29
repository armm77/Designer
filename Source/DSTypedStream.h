/*
   Project: Designer
   Module:  DSTypedStream

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A class as it was archived.
@interface DSArchivedClass : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) NSInteger version;
@property (nonatomic, strong, nullable) DSArchivedClass *superclass;
@end

/// What an object wrote with one message: its types and the values, in order.
/// Numbers are NSNumber; a string of characters or bytes, NSData; a selector,
/// a C string or a name, NSString; an array or a structure, NSArray; an object,
/// DSArchivedObject; what is nil, NSNull.
@interface DSArchivedGroup : NSObject
@property (nonatomic, copy) NSString *types;
@property (nonatomic, strong) NSArray *values;
@end

@interface DSArchivedObject : NSObject
@property (nonatomic, strong) DSArchivedClass *archivedClass;
@property (nonatomic, readonly) NSMutableArray<DSArchivedGroup *> *groups;
@property (nonatomic, readonly) NSString *className;
/// Is it of the class, or of one that inherits from it?
- (BOOL)isKindOf:(NSString *)className;
@end

// The text of an archive: UTF-8 in the last ones, NEXTSTEP in the others.
extern NSString *DSArchivedText(NSData *data);

/// Reads the archives of NSArchiver in OPENSTEP ("typedstream"), without the
/// classes of the objects.
@interface DSTypedStream : NSObject
+ (BOOL)canReadData:(NSData *)data;
/// The first object of the archive; nil, and why, if it cannot be read.
+ (nullable DSArchivedObject *)rootOfData:(NSData *)data problem:(NSString *_Nullable *_Nonnull)problem;
@end

NS_ASSUME_NONNULL_END

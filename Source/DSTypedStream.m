/*
   Project: Designer
   Module:  DSTypedStream

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSTypedStream.h"

@implementation DSArchivedClass
@end

@implementation DSArchivedGroup
@end

@implementation DSArchivedObject
- (instancetype)init {
    if ((self = [super init])) _groups = [NSMutableArray array];
    return self;
}
- (NSString *)className { return _archivedClass.name; }
- (BOOL)isKindOf:(NSString *)className {
    for (DSArchivedClass *c = _archivedClass; c; c = c.superclass) if ([c.name isEqualToString:className]) return YES;
    return NO;
}
- (NSString *)description { return [NSString stringWithFormat:@"<%@ %p>", self.className, self]; }
@end

// An integer is one byte, or one of these and more bytes. The bytes from
// kFirstLabel are the numbers of what was already read.
enum { kShort = 0x81, kLong = 0x82, kFloat = 0x83, kNew = 0x84, kNil = 0x85, kEnd = 0x86, kLongLong = 0x87, kFirstLabel = 0x92 };

@implementation DSTypedStream {
    const uint8_t *_bytes;
    NSUInteger _length, _place, _depth;
    BOOL _isBig;
    NSMutableArray *_strings;    // types and names, by number
    NSMutableArray *_objects;    // objects, classes and C strings, by number
}

+ (BOOL)canReadData:(NSData *)data {
    if ([data length] < 16) return NO;
    const char *bytes = [data bytes];
    return bytes[1] == 11 && (!memcmp(bytes + 2, "typedstream", 11) || !memcmp(bytes + 2, "streamtyped", 11));
}

+ (DSArchivedObject *)rootOfData:(NSData *)data problem:(NSString **)problem {
    if (![self canReadData:data]) {
        *problem = @"it is not an archive of OPENSTEP.";
        return nil;
    }
    DSTypedStream *stream = [[self alloc] init];
    @try {
        return [stream _read:data];
    } @catch (NSException *exception) {
        *problem = [exception reason];
        return nil;
    }
}

- (DSArchivedObject *)_read:(NSData *)data {
    _bytes = [data bytes];
    _length = [data length];
    _isBig = _bytes[2] == 't';
    _place = 13;
    _strings = [NSMutableArray array];
    _objects = [NSMutableArray array];
    if (_bytes[0] != 4) [self _fail:[NSString stringWithFormat:@"version %d of the archive is not known", _bytes[0]]];
    [self _integer];    // the version of the system
    DSArchivedGroup *group = [self _group];
    id root = [group.values firstObject];
    if (![root isKindOfClass:[DSArchivedObject class]]) [self _fail:@"it has no object"];
    return root;
}

- (void)_fail:(NSString *)reason {
    [NSException raise:NSInvalidUnarchiveOperationException format:@"%@ (byte %lu).", reason, (unsigned long)_place];
}

- (const uint8_t *)_take:(NSUInteger)count {
    if (count > _length - _place) [self _fail:@"the archive is not complete"];
    _place += count;
    return _bytes + _place - count;
}

- (uint8_t)_peek {
    if (_place >= _length) [self _fail:@"the archive is not complete"];
    return _bytes[_place];
}

- (uint64_t)_word:(NSUInteger)size {
    const uint8_t *bytes = [self _take:size];
    uint64_t word = 0;
    for (NSUInteger i = 0; i < size; i++) word = word << 8 | bytes[_isBig ? i : size - 1 - i];
    return word;
}

- (int32_t)_integerFrom:(uint8_t)first {
    if (first == kShort) return (int16_t)[self _word:2];
    if (first == kLong) return (int32_t)[self _word:4];
    if (first >= kFloat && first < kFirstLabel) [self _fail:@"a number was expected"];
    return (int8_t)first;
}
- (int32_t)_integer { return [self _integerFrom:*[self _take:1]]; }

- (NSUInteger)_count {
    int32_t count = [self _integer];
    if (count < 0) [self _fail:@"a length is negative"];
    return count;
}

- (double)_real:(BOOL)isDouble {
    uint8_t first = *[self _take:1];
    if (first != kFloat) return [self _integerFrom:first];
    if (isDouble) {
        union { uint64_t word; double number; } d = { .word = [self _word:8] };
        return d.number;
    }
    union { uint32_t word; float number; } f = { .word = (uint32_t)[self _word:4] };
    return f.number;
}

- (id)_labelled:(uint8_t)first in:(NSArray *)table {
    NSInteger label = [self _integerFrom:first] - (int8_t)kFirstLabel;
    if (label < 0 || label >= (NSInteger)[table count]) [self _fail:@"it refers to what is not there"];
    return table[label];
}

NSString *DSArchivedText(NSData *data) {
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?:
           [[NSString alloc] initWithData:data encoding:NSNEXTSTEPStringEncoding];
}

static NSString *DSText(const void *bytes, NSUInteger length) {
    return DSArchivedText([NSData dataWithBytes:bytes length:length]) ?: @"";
}

- (NSString *)_sharedString {
    uint8_t first = *[self _take:1];
    if (first == kNil) return nil;
    if (first != kNew) return [self _labelled:first in:_strings];
    NSUInteger length = [self _count];
    NSString *string = DSText([self _take:length], length);
    [_strings addObject:string];
    return string;
}

- (DSArchivedClass *)_class {
    uint8_t first = *[self _take:1];
    if (first == kNil) return nil;
    if (first != kNew) {
        id old = [self _labelled:first in:_objects];
        if (![old isKindOfClass:[DSArchivedClass class]]) [self _fail:@"a class was expected"];
        return old;
    }
    DSArchivedClass *class = [[DSArchivedClass alloc] init];
    class.name = [self _sharedString] ?: @"";
    class.version = [self _integer];
    [_objects addObject:class];
    class.superclass = [self _class];
    return class;
}

- (id)_object {
    uint8_t first = *[self _take:1];
    if (first == kNil) return [NSNull null];
    if (first != kNew) return [self _labelled:first in:_objects];
    if (++_depth > 500) [self _fail:@"the objects are too deep"];
    DSArchivedObject *object = [[DSArchivedObject alloc] init];
    [_objects addObject:object];
    object.archivedClass = [self _class];
    while ([self _peek] != kEnd) [object.groups addObject:[self _group]];
    _place++;
    _depth--;
    return object;
}

- (id)_cString {
    uint8_t first = *[self _take:1];
    if (first == kNil) return [NSNull null];
    if (first != kNew) return [self _labelled:first in:_objects];
    NSString *string = [self _sharedString] ?: @"";
    [_objects addObject:string];
    return string;
}

- (DSArchivedGroup *)_group {
    DSArchivedGroup *group = [[DSArchivedGroup alloc] init];
    group.types = [self _sharedString] ?: @"";
    NSMutableArray *values = [NSMutableArray array];
    const char *types = [group.types UTF8String];
    while (*types) [values addObject:[self _valueOfType:&types]];
    group.values = values;
    return group;
}

- (id)_valueOfType:(const char **)types {
    char type = *(*types)++;
    switch (type) {
        case 'c': return @(*(const int8_t *)[self _take:1]);
        case 'C': return @(*[self _take:1]);
        case 's': case 'i': case 'l': return @([self _integer]);
        case 'S': return @((uint16_t)[self _integer]);
        case 'I': case 'L': return @((uint32_t)[self _integer]);
        case 'q': case 'Q': {
            uint8_t first = *[self _take:1];
            return @(first == kLongLong ? (int64_t)[self _word:8] : [self _integerFrom:first]);
        }
        case 'f': return @([self _real:NO]);
        case 'd': return @([self _real:YES]);
        case '@': return [self _object];
        case '#': return [self _class] ?: [NSNull null];
        case ':': case '%': return [self _sharedString] ?: [NSNull null];
        case '*': return [self _cString];
        case '+': {
            NSUInteger length = [self _count];
            return [NSData dataWithBytes:[self _take:length] length:length];
        }
        case '[': {
            NSUInteger count = strtoul(*types, (char **)types, 10);
            if (**types == 'c' || **types == 'C') {
                *types += 2;
                return [NSData dataWithBytes:[self _take:count] length:count];
            }
            const char *element = *types;
            NSMutableArray *values = [NSMutableArray array];
            for (NSUInteger i = 0; i < count; i++) {
                *types = element;
                [values addObject:[self _valueOfType:types]];
            }
            if (!count) while (**types && **types != ']') (*types)++;
            if (**types == ']') (*types)++;
            return values;
        }
        case '{': {
            const char *end = *types;
            while (*end && *end != '=' && *end != '}') end++;
            *types = *end == '=' ? end + 1 : end;
            NSMutableArray *values = [NSMutableArray array];
            while (**types && **types != '}') [values addObject:[self _valueOfType:types]];
            if (**types == '}') (*types)++;
            return values;
        }
    }
    [self _fail:[NSString stringWithFormat:@"the type %c is not known", type]];
    return nil;
}

@end

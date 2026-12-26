/*
   Project: Designer
   Module:  DSPlaceholders

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSPlaceholders.h"
#import <GNUstepGUI/GSGormLoading.h>

@implementation DSPlaceholder

- (instancetype)initWithKind:(DSPlaceholderKind)kind className:(NSString *)className {
    if ((self = [super init])) {
        _kind = kind;
        _className = [className copy];
    }
    return self;
}

@end

// ── GSNibItem wire format ─────────────────────────────────────────────────────
// GSNibItem version 1 archives: class name (id), frame (rect), autoresizing
// mask (unsigned int). Version 0 has no mask.

static void DSEncodeNibItem(NSCoder *coder, NSString *className, NSRect frame,
                            unsigned int mask) {
    NSString *name = className;
    [coder encodeValueOfObjCType:@encode(id) at:&name];
    [coder encodeRect:frame];
    [coder encodeValueOfObjCType:@encode(unsigned int) at:&mask];
}

static NSString *DSDecodeNibItem(NSCoder *coder, NSString *archivedClass,
                                 NSRect *frame, unsigned int *mask) {
    NSInteger version = [coder versionForClassName:archivedClass];
    id name = nil;
    [coder decodeValueOfObjCType:@encode(id) at:&name];
    *frame = [coder decodeRect];
    *mask = 0;
    if (version >= 1) {
        [coder decodeValueOfObjCType:@encode(unsigned int) at:mask];
    }
    return [name isKindOfClass:[NSString class]] ? name : @"NSObject";
}

@implementation DSObjectProxy

- (instancetype)initWithClassName:(NSString *)className {
    if ((self = [super init])) {
        _className = [className copy];
    }
    return self;
}

- (Class)classForArchiver { return [GSNibItem class]; }
- (Class)classForCoder    { return [GSNibItem class]; }

- (void)encodeWithCoder:(NSCoder *)coder {
    DSEncodeNibItem(coder, _className, NSZeroRect, 0);
}

- (id)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        NSRect frame;
        unsigned int mask;
        _className = [DSDecodeNibItem(coder, @"GSNibItem", &frame, &mask) copy];
    }
    return self;
}

@end

@implementation DSCustomView

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _className = @"CustomView";
    }
    return self;
}

- (Class)classForArchiver { return [GSCustomView class]; }
- (Class)classForCoder    { return [GSCustomView class]; }

- (void)encodeWithCoder:(NSCoder *)coder {
    DSEncodeNibItem(coder, _className, [self frame],
                    (unsigned int)[self autoresizingMask]);
}

- (id)initWithCoder:(NSCoder *)coder {
    NSRect frame;
    unsigned int mask;
    NSString *name = DSDecodeNibItem(coder, @"GSCustomView", &frame, &mask);
    if ((self = [super initWithFrame:frame])) {
        _className = [name copy];
        [self setAutoresizingMask:mask];
    }
    return self;
}

- (void)setClassName:(NSString *)className {
    _className = [className copy];
    [self setNeedsDisplay:YES];
}

- (BOOL)isOpaque { return YES; }

- (void)drawRect:(NSRect)rect {
    NSRect bounds = [self bounds];
    [[NSColor darkGrayColor] set];
    NSRectFill(bounds);
    [[NSColor blackColor] set];
    NSFrameRect(bounds);

    NSDictionary *attrs = @{
        NSFontAttributeName : [NSFont boldSystemFontOfSize:12],
        NSForegroundColorAttributeName : [NSColor whiteColor],
    };
    NSSize size = [_className sizeWithAttributes:attrs];
    NSPoint p = NSMakePoint(NSMidX(bounds) - size.width / 2.0,
                            NSMidY(bounds) - size.height / 2.0);
    [_className drawAtPoint:p withAttributes:attrs];
}

@end

// ── Test Interface ────────────────────────────────────────────────────────────

NSString *const DSTestActionNotification = @"DSTestAction";

@implementation DSTestObject

- (instancetype)initWithClassName:(NSString *)className {
    if ((self = [super init])) _className = [className copy];
    return self;
}

// Action messages take one argument: "name:".
static BOOL DSIsActionSelector(SEL selector) {
    NSString *name = NSStringFromSelector(selector);
    NSRange colon = [name rangeOfString:@":"];
    return colon.location == [name length] - 1 && ![name hasPrefix:@"set"] &&
           ![name hasPrefix:@"_"];
}

- (BOOL)respondsToSelector:(SEL)selector {
    return [super respondsToSelector:selector] || DSIsActionSelector(selector);
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *signature = [super methodSignatureForSelector:selector];
    if (!signature && DSIsActionSelector(selector)) {
        signature = [NSMethodSignature signatureWithObjCTypes:"v@:@"];
    }
    return signature;
}

- (void)forwardInvocation:(NSInvocation *)invocation {
    if (!DSIsActionSelector([invocation selector])) {
        [super forwardInvocation:invocation];
        return;
    }
    [[NSNotificationCenter defaultCenter]
        postNotificationName:DSTestActionNotification object:self
                    userInfo:@{ @"action" : NSStringFromSelector([invocation selector]) }];
}

// Its actions are only told: the items of the menus stay enabled.
- (BOOL)validateMenuItem:(id <NSMenuItem>)item { return YES; }

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ (test)>", _className];
}

@end

@implementation DSTestNibItem

- (void)encodeWithCoder:(NSCoder *)coder {}

- (id)initWithCoder:(NSCoder *)coder {
    NSRect frame;
    unsigned int mask;
    NSString *className = DSDecodeNibItem(coder, @"GSNibItem", &frame, &mask);
    Class cls = NSClassFromString(className);
    // Only library classes: Designer's own classes must not be instantiated.
    if (cls && [NSBundle bundleForClass:cls] != [NSBundle mainBundle] &&
        ![cls isSubclassOfClass:[NSView class]] && ![cls isSubclassOfClass:[NSWindow class]]) {
        @try {
            id object = [[cls alloc] init];
            if (object) return object;
        } @catch (NSException *e) {
        }
    }
    return (id)[[DSTestObject alloc] initWithClassName:className];
}

@end

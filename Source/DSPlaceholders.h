/*
   Project: Designer
   Module:  DSPlaceholders

   Copyright (C) 2020-2026 Andres Morales

   Design-time stand-ins for the objects of an interface that are not real
   AppKit objects while editing.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, DSPlaceholderKind) {
    DSPlaceholderOwner = 0,         ///< File's Owner (NSOwner)
    DSPlaceholderFirstResponder,    ///< First Responder (NSFirst)
};

/// File's Owner and First Responder. Neither is archived as an object:
/// the owner is stored as its class name and First Responder only appears
/// as a connection destination.
@interface DSPlaceholder : NSObject
- (instancetype)initWithKind:(DSPlaceholderKind)kind className:(NSString *)className;
@property (nonatomic, readonly) DSPlaceholderKind kind;
@property (nonatomic, copy) NSString *className;
@end

/// A custom object instantiated in the interface (a controller, a delegate).
/// It is archived as a GSNibItem, which the application turns into an
/// instance of `className` when the interface is loaded.
@interface DSObjectProxy : NSObject <NSCoding>
- (instancetype)initWithClassName:(NSString *)className;
@property (nonatomic, copy) NSString *className;
@end

/// A view whose class only exists in the application being designed.
/// Draws a gray box with the class name; archived as a GSCustomView.
@interface DSCustomView : NSView <NSCoding>
@property (nonatomic, copy) NSString *className;
@end

NS_ASSUME_NONNULL_END

NS_ASSUME_NONNULL_BEGIN

/// Posted (object: the DSTestObject) when a test object receives an action;
/// userInfo "action" holds the selector name.
extern NSString *const DSTestActionNotification;

/// Stands in, while testing an interface, for an object whose class is not
/// linked into Designer: it accepts every action message and ignores it.
@interface DSTestObject : NSObject
- (instancetype)initWithClassName:(NSString *)className;
@property (nonatomic, readonly, copy) NSString *className;
@end

/// Decodes a GSNibItem while testing: an instance of the class if AppKit or
/// Foundation provides it, a DSTestObject otherwise.
@interface DSTestNibItem : NSObject <NSCoding>
@end

NS_ASSUME_NONNULL_END

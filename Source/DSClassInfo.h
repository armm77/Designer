/*
   Project: Designer
   Module:  DSClassInfo

   Copyright (C) 2020-2026 Andres Morales

   Outlets, actions and superclasses of the classes an interface uses:
   custom classes come from the document (data.classes), AppKit classes
   from built-in tables.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

/// The outlet through which a control (or menu item) is connected to the
/// target of its action.
extern NSString *const DSTargetOutlet;

@interface DSClassInfo : NSObject

/// The superclass of `className`, or nil for a root class.
+ (nullable NSString *)superclassOf:(NSString *)className document:(DSDocument *)document;
/// Whether `className` is `ancestor` or one of its subclasses.
+ (BOOL)isClass:(NSString *)className kindOf:(NSString *)ancestor document:(DSDocument *)document;
/// Whether the class is defined in the document (not an AppKit class).
+ (BOOL)isCustomClass:(NSString *)className document:(DSDocument *)document;

/// Outlets of the class and its superclasses, sorted. Controls and menu
/// items include DSTargetOutlet.
+ (NSArray<NSString *> *)outletsOfClass:(NSString *)className document:(DSDocument *)document;
/// Action selectors ("name:") of the class and its superclasses, sorted.
/// The First Responder class answers every action known to the document.
+ (NSArray<NSString *> *)actionsOfClass:(NSString *)className document:(DSDocument *)document;

/// Custom classes of the document plus `base`, for the Custom Class
/// inspector: every class that is `base` or inherits from it.
+ (NSArray<NSString *> *)classesKindOf:(NSString *)base document:(DSDocument *)document;

/// Adds a custom class to the document if it does not exist.
+ (void)defineClass:(NSString *)className superclass:(NSString *)superclass
           document:(DSDocument *)document;


/// Classes shown in the Classes browser whose superclass is `className`
/// (nil for the roots), sorted.
+ (NSArray<NSString *> *)subclassesOf:(nullable NSString *)className document:(DSDocument *)document;

/// The outlets and actions declared by the class itself (not inherited).
+ (NSArray<NSString *> *)ownOutletsOfClass:(NSString *)className document:(DSDocument *)document;
+ (NSArray<NSString *> *)ownActionsOfClass:(NSString *)className document:(DSDocument *)document;
+ (void)setOwnOutlets:(NSArray<NSString *> *)outlets actions:(NSArray<NSString *> *)actions
              ofClass:(NSString *)className document:(DSDocument *)document;

/// Objective-C source for a custom class: its interface and implementation.
+ (NSString *)headerForClass:(NSString *)className document:(DSDocument *)document;
+ (NSString *)implementationForClass:(NSString *)className document:(DSDocument *)document;
/// Reads @interface declarations from a header and defines (or updates)
/// the classes, with their IBOutlet instance variables and action methods.
/// Returns the names of the classes read.
+ (NSArray<NSString *> *)defineClassesFromHeader:(NSString *)source document:(DSDocument *)document;

@end

/// A class of the document as a selectable object (Classes browser).
@interface DSClassRef : NSObject
+ (instancetype)refWithName:(NSString *)name;
@property (nonatomic, readonly, copy) NSString *name;
@end

NS_ASSUME_NONNULL_END

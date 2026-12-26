/*
   Project: Designer
   Module:  DSClassesView

   Copyright (C) 2020-2026 Andres Morales

   The Classes tab of a document window: the class hierarchy in a browser.
   Selecting a class makes it the document's selection, so that the
   Inspector edits its outlets and actions.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

@interface DSClassesView : NSView
- (instancetype)initWithFrame:(NSRect)frame document:(DSDocument *)document;
- (void)reload;
/// Shows a class, opening its superclasses in the outline.
- (void)revealClass:(NSString *)className;
/// The selected class, or nil.
- (nullable NSString *)selectedClass;
@end

NS_ASSUME_NONNULL_END

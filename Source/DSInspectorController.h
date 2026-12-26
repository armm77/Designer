/*
   Project: Designer
   Module:  DSInspectorController

   Copyright (C) 2020-2026 Andres Morales

   The Inspector panel: Attributes and Size of the selected object.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, DSInspectorPane) {
    DSInspectorAttributes = 0,
    DSInspectorConnections,
    DSInspectorSize,
    DSInspectorHelp,
    DSInspectorCustomClass,
    /// Only for an object with a number or date formatter.
    DSInspectorFormatter,
};

@interface DSInspectorController : NSObject <NSTextViewDelegate, NSTextFieldDelegate>
+ (instancetype)sharedController;
- (void)showPanel:(nullable id)sender;
- (void)showPane:(DSInspectorPane)pane;
@end

NS_ASSUME_NONNULL_END

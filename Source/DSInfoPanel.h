/*
   Project: Designer
   Module:  DSInfoPanel

   Copyright (C) 2020-2026 Andres Morales

   The Info Panel, with the look of Interface Builder's: a drawing behind the
   icon, the name in relief, and the credits, that roll up in the place of the
   name when the icon is clicked. Its texts are in DesignerInfo.plist.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@interface DSInfoPanel : NSObject <NSWindowDelegate>
+ (instancetype)sharedInfoPanel;
- (void)show;
@end

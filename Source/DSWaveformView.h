/*
   Project: Designer
   Module:  DSWaveformView

   Copyright (C) 2020-2026 Andres Morales

   The picture of a sound in the Sound inspector, as Interface Builder
   4.2's: black on white, from left to right, 128 frames a pixel. It goes
   in a scroll view, as wide as the sound.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DSWaveformView : NSView
/// Reads the samples of a sound file's contents (snd, au, wav, aiff) and
/// sizes the view to them; NO when they cannot be read.
- (BOOL)setSoundData:(nullable NSData *)data;
/// The length of the sound, in seconds.
@property (nonatomic, readonly) double duration;
@end

NS_ASSUME_NONNULL_END

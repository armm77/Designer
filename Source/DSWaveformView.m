/*
   Project: Designer
   Module:  DSWaveformView

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSWaveformView.h"
#ifdef DS_SNDFILE
#include <sndfile.h>
#endif

static const NSUInteger kFramesPerPixel = 128;

#ifdef DS_SNDFILE
// libsndfile reads the file's contents from memory.
typedef struct { const unsigned char *bytes; sf_count_t length, offset; } DSMemoryFile;

static sf_count_t DSLength(void *user) { return ((DSMemoryFile *)user)->length; }
static sf_count_t DSTell(void *user) { return ((DSMemoryFile *)user)->offset; }
static sf_count_t DSSeek(sf_count_t offset, int whence, void *user) {
    DSMemoryFile *f = user;
    sf_count_t to = whence == SEEK_SET ? offset : whence == SEEK_CUR ? f->offset + offset
                                                                     : f->length + offset;
    if (to < 0 || to > f->length) return -1;
    return f->offset = to;
}
static sf_count_t DSRead(void *ptr, sf_count_t count, void *user) {
    DSMemoryFile *f = user;
    sf_count_t n = MIN(count, f->length - f->offset);
    memcpy(ptr, f->bytes + f->offset, (size_t)n);
    f->offset += n;
    return n;
}
static sf_count_t DSWrite(const void *ptr, sf_count_t count, void *user) { return 0; }
#endif

@implementation DSWaveformView {
    // The lowest and highest sample of each pixel, -1 to 1.
    NSMutableData *_peaks;
    NSUInteger _columns;
}

- (BOOL)isFlipped { return YES; }

- (BOOL)setSoundData:(NSData *)data {
    _peaks = nil;
    _columns = 0;
    _duration = 0;
    BOOL ok = NO;
#ifdef DS_SNDFILE
    if ([data length]) {
        DSMemoryFile file = { [data bytes], (sf_count_t)[data length], 0 };
        SF_VIRTUAL_IO io = { DSLength, DSSeek, DSRead, DSWrite, DSTell };
        SF_INFO info = { 0 };
        SNDFILE *sound = sf_open_virtual(&io, SFM_READ, &info, &file);
        if (sound && info.channels > 0) {
            _duration = info.samplerate > 0 ? (double)info.frames / info.samplerate : 0;
            _columns = (NSUInteger)((info.frames + kFramesPerPixel - 1) / kFramesPerPixel);
            _peaks = [NSMutableData dataWithLength:_columns * 2 * sizeof(float)];
            float *peaks = [_peaks mutableBytes];
            float *frames = malloc(kFramesPerPixel * info.channels * sizeof(float));
            for (NSUInteger x = 0; x < _columns; x++) {
                sf_count_t n = sf_readf_float(sound, frames, kFramesPerPixel);
                float low = 0, high = 0;
                // The channels mixed, as one line.
                for (sf_count_t i = 0; i < n; i++) {
                    float sum = 0;
                    for (int c = 0; c < info.channels; c++) sum += frames[i * info.channels + c];
                    sum /= info.channels;
                    low = MIN(low, sum);
                    high = MAX(high, sum);
                }
                peaks[2 * x] = low;
                peaks[2 * x + 1] = high;
            }
            free(frames);
            ok = YES;
        }
        if (sound) sf_close(sound);
    }
#endif
    NSSize visible = [[self enclosingScrollView] contentSize];
    [self setFrameSize:NSMakeSize(MAX(_columns, visible.width), visible.height)];
    [self setNeedsDisplay:YES];
    return ok;
}

- (void)drawRect:(NSRect)dirty {
    [[NSColor whiteColor] set];
    NSRectFill(dirty);
    if (!_peaks) return;
    const float *peaks = [_peaks bytes];
    CGFloat middle = floor(NSHeight([self bounds]) / 2), half = middle - 2;
    [[NSColor blackColor] set];
    NSUInteger from = (NSUInteger)MAX(0, floor(NSMinX(dirty)));
    NSUInteger to = MIN(_columns, (NSUInteger)ceil(NSMaxX(dirty)));
    for (NSUInteger x = from; x < to; x++) {
        CGFloat top = middle - peaks[2 * x + 1] * half;
        CGFloat bottom = middle - peaks[2 * x] * half;
        NSRectFill(NSMakeRect(x, floor(top), 1, MAX(1, ceil(bottom) - floor(top))));
    }
}

@end

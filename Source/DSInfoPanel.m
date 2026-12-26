/*
   Project: Designer
   Module:  DSInfoPanel

   Copyright (C) 2020-2026 Andres Morales

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import "DSInfoPanel.h"
#import "DSIcons.h"

// Measured on Interface Builder 4.2, from the top left corner of the contents.
static const CGFloat kWidth = 386.0, kHeight = 193.0;
static const CGFloat kTextX = 117.0;
static const CGFloat kIconX = 33.0, kIconY = 32.0, kIconSide = 48.0;
static const CGFloat kNameBaseline = 72.0;
static const CGFloat kNameBottom = 79.0;        // with its shadow
static const CGFloat kCreditsBottom = 99.0;     // the credits come out from here
static const CGFloat kLineY = 116.0;
static const NSTimeInterval kStep = 0.03;       // the time to roll one point

typedef NS_ENUM(NSInteger, DSRoll) {
    DSRollNone,
    DSRollCredits,    // the name goes up and the credits follow it
    DSRollName        // the name comes back down
};

@interface DSInfoView : NSView
- (void)stopRolling;
@end

@implementation DSInfoView {
    NSImage *_blocks, *_shadow, *_icon, *_name;
    NSAttributedString *_credits;
    NSString *_release, *_rights;
    BOOL _pressed;
    NSTimer *_timer;
    DSRoll _roll;
    CGFloat _nameUp, _creditsUp;    // how far they have moved
}

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
        _blocks = [DSIcons artworkNamed:@"BlocksFullSizeSMlght"];
        _shadow = [DSIcons artworkNamed:@"appShadow"];
        _icon = [NSImage imageNamed:@"NSApplicationIcon"];
        _release = [NSString stringWithFormat:@"Release %@", info[@"ApplicationRelease"] ?: @""];
        _rights = [NSString stringWithFormat:@"%@\n%@", info[@"Copyright"] ?: @"",
                                             info[@"CopyrightDescription"] ?: @""];
        _credits = [self _creditsFrom:info[@"DSCredits"]];
        _name = [self _imageOfName:@"DESIGNER"];
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

#pragma mark Texts

// Sections: an array with the heading and its lines.
- (NSAttributedString *)_creditsFrom:(NSArray *)sections {
    NSMutableAttributedString *credits = [[NSMutableAttributedString alloc] init];
    NSMutableParagraphStyle *indented = [[NSMutableParagraphStyle alloc] init];
    [indented setFirstLineHeadIndent:26];
    [indented setHeadIndent:26];
    NSDictionary *heading = @{ NSFontAttributeName : [NSFont boldSystemFontOfSize:12] };
    NSDictionary *line = @{ NSFontAttributeName : [NSFont systemFontOfSize:12],
                            NSParagraphStyleAttributeName : indented };
    for (NSArray *section in sections) {
        if ([credits length]) {
            [credits appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"
                                                                            attributes:heading]];
        }
        for (NSUInteger i = 0; i < [section count]; i++) {
            [credits appendAttributedString:
                [[NSAttributedString alloc] initWithString:[section[i] stringByAppendingString:@"\n"]
                                                attributes:i ? line : heading]];
        }
    }
    return credits;
}

// The name as a logotype: small capitals in a very heavy, condensed face, each
// letter with a white edge at the top left, over a soft shadow. There is no
// such face among the fonts: Helvetica Bold is made narrower and thicker.
- (NSImage *)_imageOfName:(NSString *)name {
    const CGFloat narrow = 0.66, thick = 3.0, gap = -0.6;
    const CGFloat baseline = 12;
    NSFont *capital = [NSFont fontWithName:@"Helvetica-Bold" size:40] ?: [NSFont boldSystemFontOfSize:40];
    NSFont *small = [NSFont fontWithName:@"Helvetica-Bold" size:36] ?: [NSFont boldSystemFontOfSize:36];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(kWidth - kTextX, 52)];

    void (^draw)(NSUInteger, CGFloat, CGFloat, NSColor *) =
        ^(NSUInteger i, CGFloat x, CGFloat y, NSColor *color) {
        NSFont *font = i ? small : capital;
        NSDictionary *attrs = @{ NSFontAttributeName : font, NSForegroundColorAttributeName : color };
        NSAffineTransform *transform = [NSAffineTransform transform];
        [transform translateXBy:x yBy:baseline + [font descender] + y];
        [transform scaleXBy:narrow yBy:1];
        [NSGraphicsContext saveGraphicsState];
        [transform concat];
        [[name substringWithRange:NSMakeRange(i, 1)] drawAtPoint:NSZeroPoint withAttributes:attrs];
        [NSGraphicsContext restoreGraphicsState];
    };
    // A letter as thick as the logotype's.
    void (^letter)(NSUInteger, CGFloat, CGFloat, NSColor *) =
        ^(NSUInteger i, CGFloat x, CGFloat y, NSColor *color) {
        for (CGFloat t = 0; t <= thick; t += 0.5) draw(i, x + t, y, color);
    };

    [image lockFocus];
    CGFloat positions[32];
    CGFloat x = 0;
    NSUInteger count = MIN([name length], 32);
    for (NSUInteger i = 0; i < count; i++) {
        positions[i] = x;
        NSDictionary *attrs = @{ NSFontAttributeName : i ? small : capital };
        x += [[name substringWithRange:NSMakeRange(i, 1)] sizeWithAttributes:attrs].width * narrow +
             thick + gap;
    }
    // The shadow, down and to the right, softer at its edge.
    for (NSUInteger i = 0; i < count; i++) {
        for (int dx = -2; dx <= 2; dx++) {
            for (int dy = -2; dy <= 2; dy++) {
                if (dx * dx + dy * dy > 5) continue;
                draw(i, positions[i] + 4 + dx, -3 + dy, [NSColor colorWithCalibratedWhite:0 alpha:0.035]);
            }
        }
    }
    for (NSUInteger i = 0; i < count; i++) {
        letter(i, positions[i] - 1, 1, [NSColor whiteColor]);
        letter(i, positions[i], 0, [NSColor blackColor]);
    }
    [image unlockFocus];
    return image;
}

// Dark letters with a white edge at the bottom right, as if engraved.
static void DSDrawEngraved(NSString *text, CGFloat size, CGFloat x, CGFloat baseline) {
    NSFont *font = [NSFont systemFontOfSize:size];
    CGFloat y = baseline - [font ascender];
    for (int d = 1; d >= 0; d--) {
        NSColor *color = d ? [NSColor whiteColor] : [NSColor darkGrayColor];
        [text drawAtPoint:NSMakePoint(x + d, y + d)
           withAttributes:@{ NSFontAttributeName : font, NSForegroundColorAttributeName : color }];
    }
}

// Condensed capitals, black with a white edge; returns where they end.
static CGFloat DSDrawTag(NSString *text, BOOL heavy, CGFloat x, CGFloat baseline) {
    const CGFloat narrow = heavy ? 0.78 : 0.72;
    NSFont *font = heavy ? [NSFont boldSystemFontOfSize:10] : [NSFont systemFontOfSize:10];
    CGFloat end = x;
    for (int pass = 0; pass < 2; pass++) {
        NSDictionary *attrs = @{ NSFontAttributeName : font,
                                 NSForegroundColorAttributeName : pass ? [NSColor blackColor]
                                                                       : [NSColor whiteColor] };
        end = x;
        for (NSUInteger i = 0; i < [text length]; i++) {
            NSString *c = [text substringWithRange:NSMakeRange(i, 1)];
            for (CGFloat t = 0; t <= (heavy ? 0.6 : 0.3); t += 0.3) {
                NSAffineTransform *transform = [NSAffineTransform transform];
                [transform translateXBy:end + t + !pass yBy:baseline - [font ascender] + !pass];
                [transform scaleXBy:narrow yBy:1];
                [NSGraphicsContext saveGraphicsState];
                [transform concat];
                [c drawAtPoint:NSZeroPoint withAttributes:attrs];
                [NSGraphicsContext restoreGraphicsState];
            }
            end += [c sizeWithAttributes:attrs].width * narrow + (heavy ? 0.6 : 1.8);
        }
    }
    return end;
}

#pragma mark Drawing

static void DSDrawImage(NSImage *image, NSRect r) {
    [image drawInRect:r fromRect:NSZeroRect operation:NSCompositeSourceOver
             fraction:1.0 respectFlipped:YES hints:nil];
}

- (void)drawRect:(NSRect)dirty {
    [[NSColor lightGrayColor] set];
    NSRectFill(dirty);
    DSDrawImage(_blocks, NSMakeRect(-88, -83, 255, 255));

    // The icon goes down towards its shadow when it is pressed.
    CGFloat down = _pressed ? 2 : 0;
    DSDrawImage(_shadow, NSMakeRect(kIconX - 4, kIconY - 4, 64, 64));
    DSDrawImage(_icon, NSMakeRect(kIconX + down, kIconY + down, kIconSide, kIconSide));

    NSSize size = [_name size];
    DSDrawImage(_name, NSMakeRect(kTextX, kNameBaseline + 12 - size.height - _nameUp,
                                  size.width, size.height));
    if (_creditsUp > 0) {
        [NSGraphicsContext saveGraphicsState];
        NSRectClip(NSMakeRect(kTextX, 0, kWidth - kTextX, kCreditsBottom));
        [_credits drawInRect:NSMakeRect(kTextX, kCreditsBottom - _creditsUp, kWidth - kTextX,
                                        [_credits size].height + 10)];
        [NSGraphicsContext restoreGraphicsState];
    }

    DSDrawEngraved(_release, 10, kTextX, 110);
    [[NSColor darkGrayColor] set];
    NSRectFill(NSMakeRect(kTextX - 1, kLineY, kWidth - kTextX + 1, 1));
    [[NSColor whiteColor] set];
    NSRectFill(NSMakeRect(kTextX - 1, kLineY + 1, kWidth - kTextX + 1, 1));
    CGFloat baseline = 134;
    for (NSString *line in [_rights componentsSeparatedByString:@"\n"]) {
        DSDrawEngraved(line, 10, kTextX, baseline);
        baseline += 13;
    }
    CGFloat x = DSDrawTag(@"DEVELOPED WITH", NO, kTextX, 174);
    DSDrawTag(@"NEXTSPACE", YES, x + 4, 174);
}

#pragma mark Credits

- (void)_startRolling {
    _roll = DSRollCredits;
    _nameUp = _creditsUp = 0;
    _timer = [NSTimer timerWithTimeInterval:kStep target:self selector:@selector(_rollOnce:)
                                   userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:_timer forMode:NSDefaultRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:_timer forMode:NSEventTrackingRunLoopMode];
}

- (void)stopRolling {
    [_timer invalidate];
    _timer = nil;
    _roll = DSRollNone;
    _nameUp = _creditsUp = 0;
    [self setNeedsDisplay:YES];
}

- (void)_rollOnce:(NSTimer *)timer {
    if (_roll == DSRollCredits) {
        if (_nameUp <= kNameBottom + 5) _nameUp += 1;
        _creditsUp += 1;
        if (_creditsUp > [_credits size].height + kCreditsBottom + 5) _roll = DSRollName;
    } else {
        _nameUp -= 1;
        if (_nameUp <= 0) {
            [self stopRolling];
            return;
        }
    }
    [self setNeedsDisplayInRect:NSMakeRect(kTextX - 2, 0, kWidth - kTextX + 2, kCreditsBottom)];
}

- (void)mouseDown:(NSEvent *)event {
    NSRect icon = NSMakeRect(kIconX, kIconY, kIconSide, kIconSide);
    if (!NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], icon)) return;
    BOOL inside = YES;
    while (YES) {
        if (inside != _pressed) {
            _pressed = inside;
            [self setNeedsDisplayInRect:NSInsetRect(icon, -4, -4)];
            [self displayIfNeeded];
            [[self window] flushWindow];
        }
        if ([event type] == NSLeftMouseUp) break;
        event = [NSApp nextEventMatchingMask:NSLeftMouseDraggedMask | NSLeftMouseUpMask
                                   untilDate:[NSDate distantFuture]
                                      inMode:NSEventTrackingRunLoopMode dequeue:YES];
        inside = NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], icon);
    }
    _pressed = NO;
    [self setNeedsDisplayInRect:NSInsetRect(icon, -4, -4)];
    if (!inside) return;
    if (_roll == DSRollNone) {
        [self _startRolling];
    } else {
        [self stopRolling];
    }
}

@end

@implementation DSInfoPanel {
    NSPanel *_panel;
    DSInfoView *_view;
}

+ (instancetype)sharedInfoPanel {
    static DSInfoPanel *shared;
    if (!shared) shared = [[self alloc] init];
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSRect r = NSMakeRect(0, 0, kWidth, kHeight);
        _view = [[DSInfoView alloc] initWithFrame:r];
        _panel = [[NSPanel alloc] initWithContentRect:r
                                            styleMask:NSTitledWindowMask | NSClosableWindowMask
                                              backing:NSBackingStoreBuffered
                                                defer:NO];
        [_panel setTitle:@""];
        [_panel setReleasedWhenClosed:NO];
        [_panel setLevel:NSFloatingWindowLevel];
        [_panel setExcludedFromWindowsMenu:YES];
        [_panel setContentView:_view];
        [_panel setDelegate:self];
        [_panel center];
    }
    return self;
}

- (void)show {
    [_panel makeKeyAndOrderFront:nil];
}

- (void)windowWillClose:(NSNotification *)note {
    [_view stopRolling];
}

@end

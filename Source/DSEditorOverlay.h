/*
   Project: Designer
   Module:  DSEditorOverlay

   Copyright (C) 2020-2026 Andres Morales

   A transparent view placed on top of the content view of every edited
   window. It receives all mouse and key events of the window, so the real
   controls underneath never react while editing, and it draws the
   selection handles.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSDocument;

NS_ASSUME_NONNULL_BEGIN

@interface DSEditorOverlay : NSView <NSTextFieldDelegate>

- (instancetype)initWithDocument:(DSDocument *)document window:(NSWindow *)window;

/// Puts the overlay on top of the window's content view.
- (void)attach;
/// Removes the overlay, so the window can be archived without it.
- (void)detach;

/// The deepest designable view under `point` (overlay coordinates),
/// or nil for the content view's background.
- (nullable NSView *)designViewAtPoint:(NSPoint)point;

// ── Parts ─────────────────────────────────────────────────────────────────────
// A double-click enters a matrix, a form or a table: then a click selects one
// of its cells or columns. A click outside leaves it.

/// The frame of a cell or a column's title (overlay coordinates).
- (NSRect)rectOfPart:(id)part;
/// The cell or column under `point` if its view is entered, or nil.
- (nullable id)selectedPartAtPoint:(NSPoint)point;

/// Applies and closes the text being edited in place, if any.
- (void)endTextEditing;

@end

NS_ASSUME_NONNULL_END


/*
   Project: Designer
   Module:  DSDocument

   Copyright (C) 2020-2026 Andres Morales

   An interface document (.gorm): its objects, their names, custom classes,
   connections and the current selection.

   This program is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2 of the License, or
   (at your option) any later version.
*/

#import <AppKit/AppKit.h>

@class DSPlaceholder;
@class DSEditorOverlay;
@class DSObjectsView;
@class DSMenuEditor;

NS_ASSUME_NONNULL_BEGIN

/// Posted (object: the document) when its selection changes.
extern NSString *const DSSelectionDidChangeNotification;
/// Posted (object: the document, userInfo DSChangedObjectKey) when an
/// object of the document was edited.
extern NSString *const DSObjectDidChangeNotification;
/// Posted (object: the document) when objects are added or removed.
extern NSString *const DSDocumentContentsDidChangeNotification;
/// Posted (object: the document) when connections or the pending
/// connection change.
extern NSString *const DSConnectionsDidChangeNotification;
/// Posted (object: the new active document or nil).
extern NSString *const DSActiveDocumentDidChangeNotification;
extern NSString *const DSChangedObjectKey;

/// A map table with strong keys compared by identity, not -isEqual:
/// (AppKit objects such as menu items compare equal by content).
static inline NSMapTable *DSIdentityMapTable(void) {
    return [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory |
                                              NSPointerFunctionsObjectPointerPersonality
                                 valueOptions:NSPointerFunctionsStrongMemory];
}

/// Archive names of the placeholders and the main menu.
extern NSString *const DSOwnerName;           // NSOwner
extern NSString *const DSFirstResponderName;  // NSFirst
extern NSString *const DSMainMenuName;        // NSMenu

/// An outlet or a target/action connection.
@interface DSConnection : NSObject
+ (instancetype)connectionWithSource:(id)source destination:(id)destination
                               label:(NSString *)label action:(BOOL)isAction;
@property (nonatomic, strong) id source;
@property (nonatomic, strong) id destination;
@property (nonatomic, copy) NSString *label;   ///< outlet name or action selector
@property (nonatomic) BOOL isAction;
@end

@interface DSDocument : NSDocument <NSWindowDelegate>

/// The document whose windows were used last; receives palette drops,
/// inspector edits and menu commands.
+ (nullable DSDocument *)activeDocument;
- (void)makeActive;

// ── Objects ───────────────────────────────────────────────────────────────────

@property (nonatomic, readonly) DSPlaceholder *owner;
@property (nonatomic, readonly) DSPlaceholder *firstResponder;

/// Objects shown in the Instances view: File's Owner, First Responder,
/// then windows, menus and custom objects in the order they were added.
@property (nonatomic, readonly) NSArray *topLevelObjects;
/// The windows (and panels) of the interface.
@property (nonatomic, readonly) NSArray<NSWindow *> *windows;
/// The connections, outlets and actions, in the order they were made.
@property (nonatomic, readonly) NSMutableArray<DSConnection *> *connections;
/// Custom class definitions, in data.classes format.
@property (nonatomic, readonly) NSMutableDictionary *classes;
/// Images and sounds kept in the .gorm directory: file name → contents.
@property (nonatomic, readonly) NSMutableDictionary<NSString *, NSData *> *resources;
/// Adds an image or sound file (NO if it is neither); removes one by file name.
- (BOOL)addResourceAtPath:(NSString *)path;
- (void)removeResource:(NSString *)fileName;
+ (BOOL)isImageFile:(NSString *)fileName;
// An empty image that stands for one that is not here yet. Adding a file with
// its name fills it, wherever it is used.
+ (NSImage *)missingImageNamed:(NSString *)name;
+ (NSArray<NSImage *> *)missingImages;
// The images that were missing and have a file now.
+ (NSArray<NSImage *> *)filledImages;
+ (BOOL)isSoundFile:(NSString *)fileName;

/// The .nib of OPENSTEP this interface was read from, until it is saved.
@property (nonatomic, copy, nullable) NSString *importedPath;

/// Saves the documents with changes each so many minutes, as the preferences say.
+ (void)setUpAutosave;

/// Adds a top-level object (window, menu, custom object), names it and,
/// for a window, prepares it for editing.
- (void)addTopLevelObject:(id)object;
/// Adds `view` to `superview` (below the editing overlay) and names it.
- (void)addView:(NSView *)view toSuperview:(NSView *)superview;
/// Removes objects (top-level objects or views) and their connections.
- (void)removeObjects:(NSArray *)objects;

// Parts: what a double-click reaches inside a view, as Interface Builder. The
// cells of a matrix or a form, the columns of a table and the items of a
// pop-up button are named the first time they are selected.
/// Whether `object` is of a kind that can be a part.
+ (BOOL)isPart:(nullable id)object;
/// The view that has a part (the scroll view of a table), or nil.
- (nullable NSView *)viewOfPart:(nullable id)part;
/// Forgets the parts that are no longer in their view.
- (void)forgetRemovedParts;
/// The pop-up button a menu belongs to, or nil.
- (nullable NSPopUpButton *)popUpButtonOfMenu:(nullable NSMenu *)menu;
/// Opens the items of a pop-up button over it.
- (void)showItemsOfPopUpButton:(NSPopUpButton *)popUp;

/// Whether `object` is a placeholder, a top-level object or a view of the
/// interface.
- (BOOL)containsObject:(id)object;
/// The top-level object that contains `object` (its window for a view).
- (nullable id)topLevelObjectForObject:(id)object;
/// Designable subviews of `view` (excluding the editing overlay).
- (NSArray<NSView *> *)designSubviewsOfView:(NSView *)view;

// ── Names and classes ─────────────────────────────────────────────────────────

/// Every named object, placeholders included (NSOwner, NSFirst).
- (NSDictionary<NSString *, id> *)namedObjects;
- (nullable NSString *)nameForObject:(id)object;
- (nullable id)objectForName:(NSString *)name;
/// Renames; returns NO if the name is empty or used by another object.
- (BOOL)setName:(NSString *)name forObject:(id)object;
/// The class name shown and archived: the custom class if set.
- (NSString *)classNameForObject:(id)object;
- (nullable NSString *)customClassForObject:(id)object;
- (void)setCustomClass:(nullable NSString *)className forObject:(id)object;
/// The help file (an .rtf of the Help folder) connected to `object`, as
/// Interface Builder's Help inspector; nil when there is none.
- (nullable NSString *)helpTopicForObject:(id)object;
- (void)setHelpTopic:(nullable NSString *)topic forObject:(id)object;
/// Label for an icon: the name for top-level objects, or a short class name.
- (NSString *)displayNameForObject:(id)object;

// ── Windows ───────────────────────────────────────────────────────────────────

- (BOOL)isVisibleAtLaunch:(NSWindow *)window;
- (void)setVisibleAtLaunch:(BOOL)flag forWindow:(NSWindow *)window;
/// Window properties that differ while editing (an edited window is never
/// released when closed and never hides on deactivate): keys
/// "releasedWhenClosed", "hidesOnDeactivate", "deferred", "oneShot".
- (id)designValueForKey:(NSString *)key ofWindow:(NSWindow *)window;
- (void)setDesignValue:(id)value forKey:(NSString *)key ofWindow:(NSWindow *)window;
- (nullable DSEditorOverlay *)overlayForWindow:(NSWindow *)window;
/// GNUstep cannot change the style of an existing window: this creates a
/// new window with `styleMask`, moves the content view and every reference
/// (name, connections, selection) to it, and returns it.
- (NSWindow *)replaceWindow:(NSWindow *)window withStyleMask:(NSUInteger)styleMask;
/// Brings up the editing window for a window or panel.
- (void)showWindow:(NSWindow *)window;

// ── Classes ───────────────────────────────────────────────────────────────────

/// Renames a custom class everywhere it is used. NO if the name is taken.
- (BOOL)renameClass:(NSString *)oldName to:(NSString *)newName;
/// Removes a custom class nobody uses and nobody inherits from.
- (BOOL)removeClass:(NSString *)className;
/// Tells the views of the document that `classes` changed.
- (void)classesDidChange;

// ── Menus ─────────────────────────────────────────────────────────────────────

/// The application menu (named NSMenu), or nil.
- (nullable NSMenu *)mainMenu;
/// Inserts an item (and its submenu tree) and names its objects.
- (void)insertItem:(NSMenuItem *)item inMenu:(NSMenu *)menu atIndex:(NSInteger)index;
/// Moves an item within its menu.
- (void)moveItem:(NSMenuItem *)item toIndex:(NSInteger)index;
/// Opens the editor of a top-level menu.
- (void)showMenu:(NSMenu *)menu;
/// The editors of the document's menus, which are open.
- (NSArray<DSMenuEditor *> *)menuEditors;
/// The top-level menu an item or submenu belongs to.
- (nullable NSMenu *)rootMenuOf:(id)menuOrItem;

// ── Connections ───────────────────────────────────────────────────────────────

/// The source and destination of the last control-drag, waiting for the
/// Connections inspector to choose an outlet or action.
@property (nonatomic, readonly, nullable) id pendingSource;
@property (nonatomic, readonly, nullable) id pendingDestination;
- (void)setPendingConnectionFrom:(nullable id)source to:(nullable id)destination;

- (NSArray<DSConnection *> *)connectionsFromObject:(id)source;
- (NSArray<DSConnection *> *)connectionsToObject:(id)destination;
- (nullable DSConnection *)outletConnectionFrom:(id)source outlet:(NSString *)outlet;
- (nullable DSConnection *)actionConnectionFrom:(id)source;
/// Connects an outlet, replacing the previous connection of that outlet.
- (void)connectOutlet:(NSString *)outlet from:(id)source to:(id)destination;
/// Sets the target and action of a control, replacing its previous action.
- (void)connectAction:(NSString *)action from:(id)source to:(id)destination;
- (void)removeConnection:(DSConnection *)connection;

/// The view that holds the subviews of `view` (a box's content view, the
/// selected tab's view, a plain view), or nil if it holds none.
- (nullable NSView *)contentContainerOfView:(NSView *)view;
/// The object a connection to `object` is made with: the table or text
/// view of a scroll view, the object itself otherwise.
- (id)connectableObjectFor:(id)object;

/// The icon view of the document window.
- (nullable DSObjectsView *)objectsView;

/// The object of this document under a screen point: an icon of the
/// document window, a view or a window. `rect` receives its screen frame.
- (nullable id)objectAtScreenPoint:(NSPoint)point rect:(nullable NSRect *)rect;
/// The screen frame of an object (icon, view or window), or NSZeroRect.
- (NSRect)screenRectForObject:(id)object;
/// YES when screenRectForObject: gives the object's icon in the document
/// window (File's Owner, a window's icon...), not a view or a menu item.
- (BOOL)isObjectShownAsIcon:(id)object;

// ── Selection and changes ─────────────────────────────────────────────────────

@property (nonatomic, readonly) NSArray *selection;
- (void)setSelection:(NSArray *)objects;
/// Records now the undo step of a change just made. Recording archives the
/// windows, which ends the editing of a text in them: call it before one.
- (void)recordPendingUndoStep;
/// Call after editing an object: redraws it, marks the document edited and
/// notifies the inspector.
- (void)objectDidChange:(id)object;

@end

NS_ASSUME_NONNULL_END

# Designer 0.1.0

User interface builder for GNUstep and NEXTSPACE on FreeBSD and GNU/Linux (X11).
You draw windows, panels and menus, put controls in them, and connect them to the objects of your program. The result is a `.gorm` file, that any GNUstep application loads and Gorm can open.

This application is intended to be a recreation of **Interface Builder** 4.2, created by NeXT Software for [OPENSTEP](https://en.wikipedia.org/wiki/OpenStep). It goes together with **Builder**, which edits and builds the program, as Project Builder did.

---

## Features

* **Palettes:** Menus, Views, Windows, DataViews and TabulationViews, and your own ones.
* **Editing in place:** move, resize, align, guide lines, group, grid, texts, cells, columns and menu items; undo of every change.
* **Connections:** Control-drag from an object to another one to set outlets and actions.
* **Inspector:** attributes, connections, size, help and class of each object.
* **Classes:** make subclasses, add outlets and actions, read headers and create the `.h` and `.m` files.
* **Formatters** for numbers and dates.
* **Images and sounds** kept in the interface.
* **Saving by time**, for who wants it.
* **Test Interface:** try the windows and menus without building the program.
* **Interfaces of OPENSTEP:** opens `.nib` files and saves them as `.gorm`.

---

## Platform

* FreeBSD (X11) with NEXTSPACE: developed and tested on it.
* GNU/Linux (X11) with NEXTSPACE: tested on Debian 13 and Fedora 44.

The `.gorm` files it writes use only AppKit classes: they load in any GNUstep application.

---

## Requirements

| Dependency | Version | Notes |
|---|---|---|
| GNUstep | — | The one of NEXTSPACE: make, base, gui and back |
| DesktopKit | 0.6 | NEXTSPACE — tabs, panels, alerts and help |
| SystemKit | 0.3 | NEXTSPACE — required by DesktopKit |
| libobjc2 | ≥ 2.0 | ARC runtime |
| clang | — | The compiler of all the NEXTSPACE applications |
| GNU make | — | `gmake` in FreeBSD, `make` in GNU/Linux |
| libX11, libXext | — | Lines of the connections |
| libsndfile | 1.2 | Drawing of the sounds |

---

## Building

```sh
# Build (the environment of GNUstep is loaded if it is not)
gmake

# Install to /Applications
sudo gmake install
```

On GNU/Linux type `make` where it says `gmake`.

### Launching

```sh
# From terminal
openapp Designer.app

# From NEXTSPACE Workspace — double-click the application or a .gorm
```

---

## Interfaces of OPENSTEP

*Document > Open* reads the `.nib` files of Interface Builder for OPENSTEP 4: windows, controls, menus, objects, classes, connections, tool tips, images and sounds. A `.nib` is never written: *Save* proposes a `.gorm` with the same name beside it. A panel tells what could not be kept.

Not read: the sounds of buttons, the connections of formatters, images without a name, and the interfaces of NEXTSTEP 3 and Mac OS X.

---

## Architecture

```
Designer/
├── Source/
│   ├── DSAppDelegate        Application delegate and Test Interface.
│   ├── DSCommands           Commands of the menus.
│   ├── DSPanels             Preferences and help.
│   ├── DSScroller           Groove of the scrollers with any backend.
│   ├── DSDocument           An interface: objects, names, classes,
│   │                        connections, images and sounds.
│   ├── DSDocumentWindowController
│   │                        Window of the document, with DSObjectsView,
│   │                        DSClassesView and DSResourcesView.
│   ├── DSEditorOverlay      Selecting and editing over a window.
│   ├── DSMenuEditor         Editing of menus and pop-up lists.
│   ├── DSConnectionTracker  The line of a Control-drag.
│   ├── DSPaletteController  The Palettes window.
│   ├── DSPaletteItems       What is in the palettes, and DSPaletteProvider.
│   ├── DSInspectorController, DSInspectorSpecs
│   │                        The Inspector.
│   ├── DSFormatters, DSGrid, DSGuides
│   │                        Formatters; grid, guide lines and alignment.
│   ├── DSGormArchive        Reads and writes .gorm.
│   ├── DSTypedStream        Decodes the archives of NeXT.
│   ├── DSNibImport          Makes an interface from a .nib.
│   ├── DSPlaceholders       File's Owner, First Responder, custom objects.
│   └── DSInfoPanel          Info panel.
├── Screenshots/             Images of this file.
├── Resources/               Icon and art of the info panel.
├── HelpSource/              Text of the help.
└── Help/                    The help, made with `gmake help`.
```

---

## Palettes of your own

*Tools > Load Palette* loads a palette bundle. Its principal class implements the methods of `DSPaletteProvider` (see `Source/DSPaletteItems.h`): the name, the icon and the items of the palette, and how to make each one. Builder has a type of project for them.

---

## Technical notes

**Memory management — ARC**
Automatic Reference Counting (`-fobjc-arc`) with libobjc2.

**Images and sounds**
Those kept in a `.gorm` must also be in the Resources of the application to be found when it runs, as with Gorm.

**Number formats**
GNUstep applies them only if the application asks for it before it loads the interface:

```objc
[NSNumberFormatter setDefaultFormatterBehavior: NSNumberFormatterBehavior10_0];
```

**Artwork**
The images are in `Resources/`. A TIFF with the same name in `NeXTImages/`, that git ignores, is used in place of the one of `Resources/`. The icon of the application (`nib.tiff`) must hold one RGBA image: Workspace fails with another kind.

**Help**
Edit `HelpSource/help.txt` and run `gmake help`.

---

## Not done yet

* Underline, Kern, Ligature, Baseline and the rulers of the Format menu, and Resize Window.

---

## Acknowledgments

* **NeXT Software, Inc.**, for Interface Builder and for the icon and drawings of its look, which belong to their owners.
* [GNUstep](https://github.com/gnustep): to all the [developers](https://github.com/orgs/gnustep/people) who have contributed to the project and to others who do not appear in the list of members but have still contributed.
* [NEXTSPACE](https://github.com/trunkmaster/nextspace): to [Sergii Stoian](https://github.com/trunkmaster) for his project and recreating the desktop again.

### Examples

![A connection between a button and an object](Screenshots/Connections.png)

![The classes and the inspector of a button](Screenshots/Classes.png)

---

## License

GNU General Public License v2 or later. See `LICENSE`.

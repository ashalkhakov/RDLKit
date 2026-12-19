/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Context menus are XIB templates, copied and trimmed per use; run-time items copy a template item.
#import <AppKit/AppKit.h>

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Empties `into` first; copies submenus too.
RDLKITUI_EXPORT void RDLMenuCopyItems(NSMenu *template, NSMenu *into);
RDLKITUI_EXPORT NSMenu *RDLMenuCopy(NSMenu *template);
RDLKITUI_EXPORT void RDLMenuRemoveItemWithTag(NSMenu *menu, NSInteger tag);
// No separator first, last, or doubled.
RDLKITUI_EXPORT void RDLMenuTidySeparators(NSMenu *menu);
// A copy of `model` per title, inserted before it.
RDLKITUI_EXPORT NSArray<NSMenuItem *> *RDLMenuInsertCopies(NSMenuItem *model, NSArray<NSString *> *titles);

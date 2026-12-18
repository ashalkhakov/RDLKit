/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// A context menu is drawn in a XIB, whole, as a template: every item it can
// offer, with its title, action and a tag naming what it is. A menu shown is a
// copy, trimmed to what applies where it was asked for, with what is only
// known at run time -- a dataset's fields -- copied from an item the template
// has for the purpose.
#import <AppKit/AppKit.h>

/* RDLKitUI's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// `into` emptied and given copies of the template's items, submenus and all.
RDLKITUI_EXPORT void RDLMenuCopyItems(NSMenu *template, NSMenu *into);
// A fresh copy of the template.
RDLKITUI_EXPORT NSMenu *RDLMenuCopy(NSMenu *template);
// Taking out the item with that tag, when the menu has one.
RDLKITUI_EXPORT void RDLMenuRemoveItemWithTag(NSMenu *menu, NSInteger tag);
// No separator first, last, or after another: what is left once items that do
// not apply are taken out.
RDLKITUI_EXPORT void RDLMenuTidySeparators(NSMenu *menu);
// One copy of `model` for each title, put in before it: a field per item, each
// doing what the model does.
RDLKITUI_EXPORT NSArray<NSMenuItem *> *RDLMenuInsertCopies(NSMenuItem *model, NSArray<NSString *> *titles);

/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLMenuTemplates.h"

void RDLMenuCopyItems(NSMenu *template, NSMenu *into) {
  [into removeAllItems];
  for (NSMenuItem *item in [template itemArray])
    [into addItem:[item copy]];
}

NSMenu *RDLMenuCopy(NSMenu *template) {
  NSMenu *menu = [[NSMenu alloc] initWithTitle:[template title] ?: @""];
  RDLMenuCopyItems(template, menu);
  return menu;
}

void RDLMenuRemoveItemWithTag(NSMenu *menu, NSInteger tag) {
  NSInteger index = [menu indexOfItemWithTag:tag];
  if (index >= 0)
    [menu removeItemAtIndex:index];
}

void RDLMenuTidySeparators(NSMenu *menu) {
  BOOL lastWasSeparator = YES;  // none first
  for (NSInteger i = 0; i < [menu numberOfItems];) {
    BOOL separator = [[menu itemAtIndex:i] isSeparatorItem];
    if (separator && lastWasSeparator) {
      [menu removeItemAtIndex:i];
      continue;
    }
    lastWasSeparator = separator;
    i++;
  }
  while ([menu numberOfItems] && [[menu itemAtIndex:[menu numberOfItems] - 1] isSeparatorItem])
    [menu removeItemAtIndex:[menu numberOfItems] - 1];
}

NSArray<NSMenuItem *> *RDLMenuInsertCopies(NSMenuItem *model, NSArray<NSString *> *titles) {
  NSMenu *menu = [model menu];
  NSMutableArray<NSMenuItem *> *made = [NSMutableArray array];
  for (NSString *title in titles) {
    NSMenuItem *item = [model copy];
    [item setTitle:title];
    [menu insertItem:item atIndex:[menu indexOfItem:model]];
    [made addObject:item];
  }
  return made;
}

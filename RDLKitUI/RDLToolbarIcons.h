/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Images, not titles: on GNUstep a button whose title doesn't arrive reads "Butt".
typedef NS_ENUM(NSInteger, RDLToolbarGlyph) {
  RDLToolbarGlyphUnspecified = 0,
  RDLToolbarGlyphBold,
  RDLToolbarGlyphItalic,
  RDLToolbarGlyphUnderline,
  RDLToolbarGlyphStrikethrough,
  RDLToolbarGlyphAlignLeft,
  RDLToolbarGlyphAlignCenter,
  RDLToolbarGlyphAlignRight,
  RDLToolbarGlyphAlignJustify,
  RDLToolbarGlyphExpression,
  RDLToolbarGlyphAdd,
  RDLToolbarGlyphAddCalculated,
  RDLToolbarGlyphRemove,
  RDLToolbarGlyphMoveLeft,
  RDLToolbarGlyphMoveRight,
  RDLToolbarGlyphMoveUp,
  RDLToolbarGlyphMoveDown,
};

// Cached.
RDLKITUI_EXPORT NSImage *RDLToolbarIcon(RDLToolbarGlyph glyph);

// Hides the title; the tooltip keeps the button's name.
RDLKITUI_EXPORT void RDLSetToolbarIcon(NSButton *button, RDLToolbarGlyph glyph);

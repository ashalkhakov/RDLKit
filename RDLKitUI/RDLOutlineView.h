/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// NSOutlineView maps no key to -delete:; both Delete and Backspace send it up the responder chain.
@interface RDLOutlineView : NSOutlineView
@end

// Shared so the canvas and the outline agree.
RDLKITUI_EXPORT BOOL RDLIsDeleteKeyEvent(NSEvent *event);

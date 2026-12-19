/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Panes are XIBs whose File's Owner is the view class. Fills `host` and tracks its size with springs and struts.
RDLKITUI_EXPORT void RDLFillHost(NSView *host, NSView *view);

// NO means the XIB wasn't copied into the bundle: a build error.
RDLKITUI_EXPORT BOOL RDLLoadPaneNib(NSView *pane, NSString *name);

// For panes that may be taller than their host.
RDLKITUI_EXPORT void RDLFillHostScrolling(NSView *host, NSView *view);

// Run-time controls copy a hidden XIB prototype, keeping its look, action and target.
RDLKITUI_EXPORT id RDLCopyOfPrototype(NSView *prototype);

// Sets releasedWhenClosed NO again after loading: not every XIB reader honours it, and a double release corrupts the heap.
RDLKITUI_EXPORT void RDLOwnWindow(NSWindow *window);

#if !defined(__APPLE__)
// GNUstep's NSTextView lacks the smart-substitution switches.
@interface NSTextView (RDLSmartSubstitution)
// Sent behind respondsToSelector: at each call site.
- (void)setAutomaticQuoteSubstitutionEnabled:(BOOL)flag;
- (void)setAutomaticDashSubstitutionEnabled:(BOOL)flag;
- (void)setAutomaticTextReplacementEnabled:(BOOL)flag;
- (void)setAutomaticSpellingCorrectionEnabled:(BOOL)flag;
@end
#endif

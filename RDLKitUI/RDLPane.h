/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

/* RDLKitUI's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Loading the panes this designer is made of. Every one of them is a XIB whose
// File's Owner is the view class itself and whose one top-level view holds the
// controls; the view loads it and puts it on, so what a pane looks like is in
// the XIB and what it does is in the class.
//
// Adds `view` to `host` so that it fills it and goes on filling it as the host
// resizes. Springs and struts: nothing here needs a constraint.
RDLKITUI_EXPORT void RDLFillHost(NSView *host, NSView *view);

// Loads `name`.xib with `pane` as File's Owner, which is what connects the
// pane's outlets. Returns NO if the XIB will not load -- in this app that
// means one that was not copied into the bundle, which is a build error and
// not something to carry on from. The caller installs the content view it was
// handed with RDLFillHost.
RDLKITUI_EXPORT BOOL RDLLoadPaneNib(NSView *pane, NSString *name);

// The same, with somewhere to scroll: a pane taller than the space it is given
// -- an inspector whose sections stack past the bottom of the window -- is
// otherwise a pane whose last fields cannot be reached at all. The scroll view
// fills the host and the pane is its document, so the pane goes on sizing
// itself as it always did.
RDLKITUI_EXPORT void RDLFillHostScrolling(NSView *host, NSView *view);

// A control made at run time, one an entry of something only then known -- a
// kind of item, a backend -- is a copy of a prototype the XIB draws, hidden:
// its look, its action and its target are the XIB's, and the copy is shown.
RDLKITUI_EXPORT id RDLCopyOfPrototype(NSView *prototype);

// A window a controller owns must not release itself when it closes: the
// controller's reference is what decides its lifetime, and a window that
// releases itself as well is one release too many -- which is not an exception
// but a damaged heap, reported later and somewhere else. The XIBs say
// releasedWhenClosed="NO"; this says it again after loading, because the
// attribute is only as good as the reader's support for it and the cost of
// being wrong is not something a stack trace will explain.
RDLKITUI_EXPORT void RDLOwnWindow(NSWindow *window);

#if !defined(__APPLE__)
// GNUstep's NSTextView has no smart-substitution switches, so declare them for
// it; the panes that turn them off want straight quotes and dashes.
@interface NSTextView (RDLSmartSubstitution)
// Sent behind a respondsToSelector check at each call site; declared for GNUstep.
- (void)setAutomaticQuoteSubstitutionEnabled:(BOOL)flag;
- (void)setAutomaticDashSubstitutionEnabled:(BOOL)flag;
- (void)setAutomaticTextReplacementEnabled:(BOOL)flag;
- (void)setAutomaticSpellingCorrectionEnabled:(BOOL)flag;
@end
#endif

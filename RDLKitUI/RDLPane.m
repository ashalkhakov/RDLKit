/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLPane.h"
#import "RDLKitUIBundle.h"

void RDLFillHost(NSView *host, NSView *view) {
  [view setFrame:[host bounds]];
  [view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  [host addSubview:view];
}

void RDLFillHostScrolling(NSView *host, NSView *view) {
  if (host == nil || view == nil)
    return;
  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:[host bounds]];
  [scroll setHasVerticalScroller:YES];
  [scroll setHasHorizontalScroller:NO];
  [scroll setAutohidesScrollers:YES];
  [scroll setBorderType:NSNoBorder];
  [scroll setDrawsBackground:NO];
  [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  [view setFrame:NSMakeRect(0, 0, NSWidth([host bounds]), NSHeight([host bounds]))];
  [view setAutoresizingMask:NSViewWidthSizable];
  [scroll setDocumentView:view];
  [host addSubview:scroll];
}

BOOL RDLLoadPaneNib(NSView *pane, NSString *name) {
  NSNib *nib = [[NSNib alloc] initWithNibNamed:name
                                        bundle:RDLKitUIBundle()];
  return nib != nil && [nib instantiateWithOwner:pane topLevelObjects:NULL];
}

void RDLOwnWindow(NSWindow *window) {
  [window setReleasedWhenClosed:NO];
}

id RDLCopyOfPrototype(NSView *prototype) {
  if (prototype == nil)
    return nil;
  // A keyed archive is how AppKit copies a view; the target is not part of
  // one, as it is an object outside the view.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  NSView *copy = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:prototype]];
#pragma clang diagnostic pop
  if ([prototype isKindOfClass:[NSControl class]] && [copy isKindOfClass:[NSControl class]]) {
    [(NSControl *)copy setTarget:[(NSControl *)prototype target]];
    [(NSControl *)copy setAction:[(NSControl *)prototype action]];
  }
  [copy setHidden:NO];
  return copy;
}

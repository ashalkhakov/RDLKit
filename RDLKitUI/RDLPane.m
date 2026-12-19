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
  // GNUstep archives superview, target and delegate outright (Cocoa conditionally), so they're reattached after copying.
  NSView *superview = [prototype superview];
  NSControl *control = [prototype isKindOfClass:[NSControl class]] ? (NSControl *)prototype : nil;
  NSTextField *field = [prototype isKindOfClass:[NSTextField class]] ? (NSTextField *)prototype : nil;
  id target = [control target];
  SEL action = [control action];
  id<NSTextFieldDelegate> delegate = [field delegate];
  [control setTarget:nil];
  [field setDelegate:nil];
  [prototype removeFromSuperview];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  NSView *copy = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:prototype]];
#pragma clang diagnostic pop
  [superview addSubview:prototype];
  [control setTarget:target];
  [field setDelegate:delegate];
  if ([copy isKindOfClass:[NSControl class]]) {
    [(NSControl *)copy setTarget:target];
    [(NSControl *)copy setAction:action];
  }
  if ([copy isKindOfClass:[NSTextField class]])
    [(NSTextField *)copy setDelegate:delegate];
  [copy setHidden:NO];
  return copy;
}

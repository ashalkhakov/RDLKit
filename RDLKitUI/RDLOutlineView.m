/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLOutlineView.h"

BOOL RDLIsDeleteKeyEvent(NSEvent *event) {
  NSString *ch = [event charactersIgnoringModifiers];
  if ([ch length] == 0)
    return NO;
  unichar c = [ch characterAtIndex:0];
  // Backspace (Mac "delete"), the delete character other keyboards send, and forward-delete.
  return c == NSBackspaceCharacter || c == NSDeleteCharacter || c == NSDeleteFunctionKey;
}

@implementation RDLOutlineView

- (void)keyDown:(NSEvent *)event {
  if (RDLIsDeleteKeyEvent(event) &&
      [NSApp sendAction:@selector(delete:) to:nil from:self])
    return;
  [super keyDown:event];
}

@end

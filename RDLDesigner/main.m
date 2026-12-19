#import <AppKit/AppKit.h>
#import "RDLAppDelegate.h"

int main(int argc, const char *argv[]) {
  (void)argc;
  (void)argv;
  @autoreleasepool {
    [NSApplication sharedApplication];
    // Created first so it sits ahead of the app delegate in the responder chain.
    (void)[NSDocumentController sharedDocumentController];
    RDLAppDelegate *delegate = [[RDLAppDelegate alloc] init];
    [NSApp setDelegate:delegate];
#if !defined(GNUSTEP)
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [NSApp activateIgnoringOtherApps:YES];
#endif
    [NSApp run];
  }
  return 0;
}

/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLKitUIBundle.h"

// Its own class, so -bundleForClass: finds this library whatever is linked beside it.
@interface RDLKitUIBundleAnchor : NSObject
@end
@implementation RDLKitUIBundleAnchor
@end

static BOOL RDLHoldsKitUIResources(NSBundle *bundle) {
  return bundle != nil && ([bundle pathForResource:@"RDLReportViewController" ofType:@"nib"] != nil ||
                           [bundle pathForResource:@"RDLReportViewController" ofType:@"xib"] != nil);
}

NSBundle *RDLKitUIBundle(void) {
  static NSBundle *found = nil;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSBundle *own = [NSBundle bundleForClass:[RDLKitUIBundleAnchor class]];
    NSMutableArray<NSBundle *> *candidates = [NSMutableArray array];
    if (own)
      [candidates addObject:own];
#if defined(GNUSTEP)
    // -bundleForClass: doesn't always reach the library; gnustep-gui finds its own resources this way too.
    NSBundle *library = [NSBundle bundleForLibrary:@"RDLKitUI"];
    if (library)
      [candidates addObject:library];
#endif
    NSString *env = [[[NSProcessInfo processInfo] environment] objectForKey:@"RDLKITUI_RESOURCES"];
    if ([env length]) {
      NSBundle *b = [NSBundle bundleWithPath:env];
      if (b)
        [candidates addObject:b];
    }
    [candidates addObject:[NSBundle mainBundle]];
    for (NSBundle *b in candidates)
      if (found == nil && RDLHoldsKitUIResources(b))
        found = b;
    if (found == nil)
      found = own ?: [NSBundle mainBundle];
  });
  return found;
}

NSString *RDLKitUINibPath(NSString *name) {
  NSBundle *bundle = RDLKitUIBundle();
  return [bundle pathForResource:name ofType:@"nib"] ?: [bundle pathForResource:name ofType:@"xib"];
}

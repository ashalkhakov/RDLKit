// RDLUpdater for the test bundles: does nothing, so tests reach no network.
#import "RDLUpdater.h"

@implementation RDLUpdater

- (instancetype)initStarting:(BOOL)start {
  (void)start;
  return [super init];
}

- (BOOL)available {
  return NO;
}

- (BOOL)canCheckForUpdates {
  return NO;
}

- (IBAction)checkForUpdates:(id)sender {
  (void)sender;
}

@end

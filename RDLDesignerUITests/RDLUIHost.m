/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// GNUstep host for the UI tests: loaded via -GSAppKitUserBundles, runs the tests in the app once it has launched and exits with their verdict (RDL_UI_TESTS picks some).
#import <AppKit/AppKit.h>

#if defined(GNUSTEP)
#import <XCTest/GSXCTestRunner.h>

@interface RDLUIHost : NSObject
@end

// gnustep-gui makes this and lets go of it.
static RDLUIHost *gHost;

@implementation RDLUIHost

- (instancetype)init {
  if ((self = [super init])) {
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(launched:)
                                                 name:NSApplicationDidFinishLaunchingNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(terminating:)
                                                 name:NSApplicationWillTerminateNotification
                                               object:nil];
  }
  gHost = self;
  return self;
}

- (void)launched:(NSNotification *)note {
  (void)note;
  // After the app's own -applicationDidFinishLaunching:, from the run loop.
  [self performSelector:@selector(run) withObject:nil afterDelay:0.5];
}

// -terminate: would otherwise exit with 0.
- (void)terminating:(NSNotification *)note {
  (void)note;
  NSLog(@"RDLDesignerUITests: the application quit before the tests had finished");
  fflush(stderr);
  _exit(3);
}

- (void)run {
  NSString *named = [[[NSProcessInfo processInfo] environment] objectForKey:@"RDL_UI_TESTS"];
  NSArray *only = [named length] ? [named componentsSeparatedByString:@","] : nil;
  BOOL passed = [[GSXCTestRunner sharedRunner] runTestsNamed:only];
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  fflush(stdout);
  fflush(stderr);
  exit(passed ? 0 : 1);
}

@end
#endif

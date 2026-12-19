// The designer's updates: Sparkle on macOS, GSUpdater (WinSparkle) on Windows,
// none on Linux (the AppImage updates itself) or in the test bundles.
#import <Foundation/Foundation.h>

@interface RDLUpdater : NSObject

// Not started under tests, which have no network.
- (instancetype)initStarting:(BOOL)start;
@property (nonatomic, readonly) BOOL available;
@property (nonatomic, readonly) BOOL canCheckForUpdates;
- (IBAction)checkForUpdates:(id)sender;

@end

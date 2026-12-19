#import <AppKit/AppKit.h>
#import "RDLNewReport.h"

// The new-report panel: blank or from a Word document; decisions are RDLNewReport's.
@interface RDLNewReportPanel : NSObject
// Returns nil if cancelled, never an outcome carrying an error.
+ (RDLNewReportOutcome *)run;
@end
